import Analysis
import AppKit
import Choreography
import MetalKit
import QuartzCore

/// The flock's view: an `MTKView` at the screen's top frame rate whose drawable is half float
/// in extended linear Display P3, so light past SDR white reaches an EDR screen (ADR 0244).
/// It draws only while the model says so, with the tuning panel's values (ADR 0245). Keys: I
/// shows and hides the stats line, T the tuning panel; P pauses, period steps one frame while
/// paused, and holding D shows the defaults; S, B and C fire a shock from the low orb, a burst
/// and a comet (ADR 0246); N goes to the director's next look (ADR 0248); M marks where the
/// owner heard the music change and U takes the last mark back (ADR 0274). A paused view still
/// draws, with no step, so the panel's changes and
/// a resize show.
@MainActor
final class VisualizerView: MTKView, MTKViewDelegate {
    /// The keys it takes, without Command, Control or Option; Shift and Caps Lock don't matter.
    enum Key: String {
        case stats = "i"
        case panel = "t"
        case pause = "p"
        case step = "."
        case defaults = "d"
        case shock = "s"
        case burst = "b"
        case comet = "c"
        case look = "n"
        case mark = "m"
        case unmark = "u"
    }

    private let renderer: FlockRenderer
    private let audio: FlockAudio
    /// The track playing, read each frame so the director hears of a new one.
    private let track: () -> VisualizedTrack?
    /// The song's map and the played position, from the app, when it gives them.
    private let song: SongFollower?
    private let tuning: TuningPanelModel
    /// Where M appends the owner's marks; nil outside a development build or under `--home`,
    /// where M and U only say so (ADR 0274).
    private let marks: ListeningMarks?
    /// The device's particle tier, which the Particles parameter's default stands for.
    private let tier: Int
    /// The particle count the renderer was last built for.
    private var builtParticles: Int
    /// A count the renderer couldn't be built for, so it isn't tried again each frame.
    private var refusedParticles: Int?
    private var shaping = AudioShaping()
    /// The features the last frame followed, for the panel's meters.
    private(set) var features = LiveFeatures.untapped
    private let gpuTimes = GPUTimes()
    /// Called after each draw callback, for the panel's readouts.
    var frameDrawn: (Double) -> Void = { _ in }
    /// The T key.
    var togglePanel: () -> Void = {}
    private(set) var model: VisualizerModel
    private let stats = NSTextField(labelWithString: "")
    /// The brightest value the screen shows now, 1 on SDR.
    private(set) var headroom: CGFloat = 1
    /// The frame the snapshot shows, over the Metal layer a window snapshot can't read.
    private var still: NSImageView?
    /// What asks for frames, in place of `MTKView`'s display link, which stays paused.
    private let ticks: DisplayTicks
    private let loop: RenderLoop<ViewFrames>

    init(
        renderer: FlockRenderer, audio: FlockAudio, track: @escaping () -> VisualizedTrack?,
        song: SongSource? = nil, marks: ListeningMarks? = nil, tuning: TuningPanelModel,
        tier: Int, ticks: DisplayTicks
    ) {
        self.ticks = ticks
        self.marks = marks
        self.renderer = renderer
        self.audio = audio
        self.track = track
        let follower = song.map { SongFollower(source: $0, clock: CACurrentMediaTime) }
        follower?.mapped = { [weak renderer] map in renderer?.useMap(map) }
        follower?.failed = { [weak renderer] problem in renderer?.note(problem) }
        follower?.restarted = { [weak renderer] in renderer?.restartTrack() }
        self.song = follower
        self.tuning = tuning
        self.tier = tier
        builtParticles = renderer.capacity
        model = VisualizerModel(particles: renderer.capacity)
        let frames = ViewFrames()
        loop = RenderLoop(body: frames) { _ in }
        super.init(frame: NSRect(x: 0, y: 0, width: 800, height: 500), device: renderer.device)
        delegate = self
        colorPixelFormat = FlockRenderer.pixelFormat
        colorspace = CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3)
        (layer as? CAMetalLayer)?.wantsExtendedDynamicRangeContent = true
        clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        isPaused = true
        enableSetNeedsDisplay = false
        stats.font = .monospacedDigitSystemFont(
            ofSize: NSFont.smallSystemFontSize, weight: .regular)
        stats.textColor = .white
        stats.isHidden = true
        stats.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stats)
        NSLayoutConstraint.activate([
            stats.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            stats.topAnchor.constraint(equalTo: topAnchor, constant: 8),
        ])
        frames.view = self
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError("built in code, not from a nib") }

    override var acceptsFirstResponder: Bool { true }

    /// The modifiers that make a key something else: a menu or text-editing chord.
    private static let chordFlags: NSEvent.ModifierFlags = [
        .command, .control, .option, .function,
    ]

    /// The key typed as `characters` with `flags`, if it's one of ours.
    static func key(characters: String?, flags: NSEvent.ModifierFlags) -> Key? {
        guard flags.intersection(chordFlags).isEmpty,
            let text = characters?.lowercased()
        else { return nil }
        return Key(rawValue: text)
    }

    private func key(_ event: NSEvent) -> Key? {
        Self.key(characters: event.charactersIgnoringModifiers, flags: event.modifierFlags)
    }

    override func keyDown(with event: NSEvent) {
        guard let key = key(event) else { return super.keyDown(with: event) }
        if event.isARepeat { return }
        switch key {
        case .stats: toggleStats()
        case .panel: togglePanel()
        case .pause:
            tuning.isPaused.toggle()
            tuning.changed()
        case .step: tuning.stepOnce()
        case .defaults:
            tuning.showsDefaults = true
            tuning.changed()
        case .shock: renderer.fire(.shock)
        case .burst: renderer.fire(.burst)
        case .comet: renderer.fire(.comet)
        case .look: renderer.nextLook()
        case .mark: mark()
        case .unmark: unmark()
        }
    }

    /// Appends the track playing and how far into it playback is to the marks, after every
    /// mark and unmark pressed before it; the director's log says what was marked, or why
    /// nothing was.
    private func mark() {
        guard let marks else { return renderer.note(Self.noMarks) }
        guard let playing = track(), let seconds = song?.position(at: CACurrentMediaTime())?.seconds
        else {
            renderer.note("no mark: nothing is playing at a known position")
            return
        }
        marks.mark(
            seconds: seconds, path: playing.path, artist: playing.artist, title: playing.title
        ) { [weak self] result in
            let note =
                switch result {
                case .success: String(format: "marked %.1f s into %@", seconds, playing.title)
                case .failure(let error): "couldn't mark: \(error)"
                }
            Task { @MainActor [self] in self?.renderer.note(note) }
        }
    }

    /// Takes back the last mark, after every mark and unmark pressed before it.
    private func unmark() {
        guard let marks else { return renderer.note(Self.noMarks) }
        marks.undo { [weak self] result in
            let note =
                switch result {
                case .success(let mark):
                    String(
                        format: "took back the mark %.1f s into %@", mark.seconds, mark.title)
                case .failure(let error): "couldn't take back a mark: \(error)"
                }
            Task { @MainActor [self] in self?.renderer.note(note) }
        }
    }

    static let noMarks = "no mark: marks are kept only in a development build, not under --home"

    /// Letting go of D ends the hold whatever modifiers are down by then, or a Shift pressed
    /// in between would leave the defaults showing.
    override func keyUp(with event: NSEvent) {
        guard event.charactersIgnoringModifiers?.lowercased() == Key.defaults.rawValue else {
            return super.keyUp(with: event)
        }
        stopShowingDefaults()
    }

    /// Ends the hold of the defaults, for a key-up the view won't get: it lost focus, or its
    /// window or the app did.
    @objc func stopShowingDefaults() {
        guard tuning.showsDefaults else { return }
        tuning.showsDefaults = false
        tuning.changed()
    }

    override func resignFirstResponder() -> Bool {
        stopShowingDefaults()
        return super.resignFirstResponder()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        let center = NotificationCenter.default
        center.removeObserver(self, name: NSWindow.didResignKeyNotification, object: nil)
        center.removeObserver(self, name: NSApplication.didResignActiveNotification, object: nil)
        guard let window else { return }
        center.addObserver(
            self, selector: #selector(stopShowingDefaults),
            name: NSWindow.didResignKeyNotification, object: window)
        center.addObserver(
            self, selector: #selector(stopShowingDefaults),
            name: NSApplication.didResignActiveNotification, object: nil)
    }

    func toggleStats() {
        model.toggleStats()
        stats.isHidden = !model.showsStats
        showStats(now: CACurrentMediaTime())
    }

    /// Tells the model what the window shows, and starts or stops drawing and tapping to match.
    func update(open: Bool, visible: Bool, miniaturized: Bool) {
        model.isOpen = open
        model.isVisible = visible
        model.isMiniaturized = miniaturized
        audio.isTapping = model.isTapping
        if model.isDrawing {
            loop.open()
            let loop = loop
            ticks.start { loop.tick() }
        } else {
            loop.close()
            ticks.stop()
        }
    }

    /// Reads the screen's frame rate and headroom again, after the window moved to another
    /// screen or a screen's settings changed.
    func screenChanged() {
        guard let screen = window?.screen else { return }
        if let display = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")]
            as? CGDirectDisplayID
        {
            ticks.follow(display: display)
        }
        preferredFramesPerSecond = screen.maximumFramesPerSecond
        headroom = screen.maximumExtendedDynamicRangeColorComponentValue
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        let now = CACurrentMediaTime()
        // The headroom follows the screen's brightness, so it's read each frame; it's a
        // property read.
        if let screen = window?.screen {
            headroom = screen.maximumExtendedDynamicRangeColorComponentValue
        }
        defer { frameDrawn(now) }
        let values = tuning.effective
        applyParticles(values)
        renderer.tuning = values
        model.isPaused = tuning.isPaused
        if tuning.takeStep() { model.stepOnce() }
        let nominal = nominalSeconds
        // The analysis reads what has played each frame, paused or not, so it doesn't fall
        // behind.
        let live = audio.features(now: now)
        let playing = track()
        renderer.follow(track: playing, seed: Director.seed(playing, at: Date()))
        song?.follow(path: playing?.path)
        renderer.songPosition = song?.position(at: now)
        // Paused with no step asked for, the frame is drawn again with a step of zero, so the
        // panel's changes and a resize still show.
        let dt =
            model.step(
                now: now, nominal: nominal,
                timestep: values.choice(.timestep, as: TimestepMode.self),
                halving: values.isOn(.halving)) ?? 0
        if model.particles != renderer.particleCount { renderer.draw(count: model.particles) }
        model.observe(sample: gpuTimes.sample, nominal: nominal, now: now)
        renderer.splatThinning = model.scale.splatThinning
        model.drawNote = renderer.tileNote
        features = shaping.features(
            live: live, mode: values.choice(.audio, as: AudioMode.self),
            smoothingSeconds: values[.audioSmoothing], dt: Double(dt))
        guard let drawable = currentDrawable, let commands = renderer.makeCommandBuffer() else {
            return
        }
        renderer.encodeFrame(
            into: drawable.texture, features: features, dt: dt, headroom: Float(headroom),
            on: commands)
        commands.present(drawable)
        let times = gpuTimes
        commands.addCompletedHandler { done in
            times.record(done.gpuEndTime - done.gpuStartTime, at: CACurrentMediaTime())
        }
        commands.commit()
        showStats(now: now)
    }

    private var nominalSeconds: Double { 1 / Double(max(preferredFramesPerSecond, 1)) }

    /// Builds the particles again when the Particles parameter asks for another count.
    private func applyParticles(_ values: TuningValues) {
        let wanted = values.particles(tier: tier)
        guard wanted != builtParticles else {
            refusedParticles = nil
            model.refused = nil
            return
        }
        guard wanted != refusedParticles else { return }
        do {
            try renderer.rebuild(capacity: wanted)
            builtParticles = wanted
            refusedParticles = nil
            model.restartParticles(at: wanted)
            model.refused = nil
        } catch {
            refusedParticles = wanted
            model.refused = wanted
            tuning.reportProblem("Couldn't make \(wanted.formatted()) particles: \(error)")
        }
    }

    /// What the director has done, for the panel's log.
    var directorLog: DirectorLog { renderer.director.log }

    /// What the director gave the last frame, nil with it off, for the panel's live values.
    var direction: Direction? { renderer.direction }

    /// What the tuning panel's top shows now.
    func readouts() -> TuningReadouts {
        let drawable = drawableSize
        return TuningReadouts(
            frames: model.frames.summary(now: CACurrentMediaTime()),
            nominalSeconds: nominalSeconds, gpuSeconds: gpuTimes.seconds,
            particles: renderer.particleCount, particleNote: model.particleNote,
            sceneSize: renderer.sceneSize.map {
                TuningReadouts.Size(width: $0.width, height: $0.height)
            },
            drawableSize: TuningReadouts.Size(
                width: Int(drawable.width), height: Int(drawable.height)),
            headroom: Double(headroom),
            timestep: tuning.effective.choice(.timestep, as: TimestepMode.self),
            stepSeconds: Double(model.lastStep), features: features,
            occupancy: renderer.occupancy.map(Double.init),
            director: tuning.effective.isOn(.director) ? renderer.director.readout : nil,
            gpuName: renderer.device.name,
            system: "macOS " + ProcessInfo.processInfo.operatingSystemVersionString)
    }

    private func showStats(now: Double) {
        guard
            let line = model.statsLine(now: now, headroom: Double(headroom))
        else { return }
        stats.stringValue = line
    }

    /// Steps the flock `steps` frames at 60 a second without drawing, then shows one frame,
    /// mapped for SDR, as a still over the view, for `--snapshot-of visualizer`.
    func showStill(afterSteps steps: Int) throws {
        let values = tuning.effective
        applyParticles(values)
        renderer.tuning = values
        guard let commands = renderer.makeCommandBuffer() else {
            throw VisualizerError(description: "The GPU couldn't step the flock.")
        }
        for _ in 0..<steps {
            renderer.encodeStep(
                features: audio.features(now: CACurrentMediaTime()), dt: 1.0 / 60, on: commands)
        }
        let size = convertToBacking(bounds).size
        let width = max(Int(size.width), 1)
        let height = max(Int(size.height), 1)
        let target = try renderer.makeTarget(width: width, height: height)
        renderer.encodeFrame(
            into: target, features: audio.features(now: CACurrentMediaTime()), dt: 1.0 / 60,
            headroom: 1, on: commands)
        commands.commit()
        var pixels = try renderer.pixels(of: target)
        let image = try pixels.withUnsafeMutableBytes { bytes -> CGImage in
            guard
                let space = CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3),
                let context = CGContext(
                    data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 32,
                    bytesPerRow: width * 16, space: space,
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
                        | CGBitmapInfo.floatComponents.rawValue
                        | CGBitmapInfo.byteOrder32Little.rawValue),
                let made = context.makeImage()
            else { throw VisualizerError(description: "Couldn't make the still.") }
            return made
        }
        let view = still ?? NSImageView()
        view.image = NSImage(cgImage: image, size: bounds.size)
        view.imageScaling = .scaleAxesIndependently
        view.frame = bounds
        view.autoresizingMask = [.width, .height]
        if still == nil { addSubview(view, positioned: .below, relativeTo: stats) }
        still = view
    }
}

/// Draws the view's frame on the main thread, for its ticks.
private final class ViewFrames: RenderBody {
    weak var view: VisualizerView?

    func frame() -> Void? {
        let view = view
        MainActor.assumeIsolated { view?.draw() }
        return nil
    }
}
