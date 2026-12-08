import Analysis
import AppKit
import MetalKit
import QuartzCore

/// The flock's view: an `MTKView` at the screen's top frame rate whose drawable is half float
/// in extended linear Display P3, so light past SDR white reaches an EDR screen (ADR 0244).
/// It draws only while the model says so, with the tuning panel's values (ADR 0245). Keys: I
/// shows and hides the stats line, T the tuning panel; P pauses, period steps one frame while
/// paused, and holding D shows the defaults.
@MainActor
final class VisualizerView: MTKView, MTKViewDelegate {
    /// The keys it takes, unmodified.
    enum Key: String {
        case stats = "i"
        case panel = "t"
        case pause = "p"
        case step = "."
        case defaults = "d"
    }

    private let renderer: FlockRenderer
    private let audio: FlockAudio
    private let tuning: TuningPanelModel
    /// The device's particle tier, which the Particles parameter's default stands for.
    private let tier: Int
    /// The particle count the renderer was last built for.
    private var builtParticles: Int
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

    init(renderer: FlockRenderer, audio: FlockAudio, tuning: TuningPanelModel, tier: Int) {
        self.renderer = renderer
        self.audio = audio
        self.tuning = tuning
        self.tier = tier
        builtParticles = renderer.capacity
        model = VisualizerModel(particles: renderer.capacity)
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
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError("built in code, not from a nib") }

    override var acceptsFirstResponder: Bool { true }

    private func key(_ event: NSEvent) -> Key? {
        guard event.modifierFlags.intersection(.deviceIndependentFlagsMask).isEmpty,
            let text = event.charactersIgnoringModifiers?.lowercased()
        else { return nil }
        return Key(rawValue: text)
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
        }
    }

    override func keyUp(with event: NSEvent) {
        guard key(event) == .defaults else { return super.keyUp(with: event) }
        tuning.showsDefaults = false
        tuning.changed()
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
        isPaused = !model.isDrawing
    }

    /// Reads the screen's frame rate and headroom again, after the window moved to another
    /// screen or a screen's settings changed.
    func screenChanged() {
        guard let screen = window?.screen else { return }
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
        guard
            let dt = model.step(
                now: now, nominal: nominal,
                timestep: values.choice(.timestep, as: TimestepMode.self),
                halving: values.isOn(.halving))
        else { return showStats(now: now) }
        if model.particles != renderer.particleCount { renderer.reduce(to: model.particles) }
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
            times.record(done.gpuEndTime - done.gpuStartTime)
        }
        commands.commit()
        showStats(now: now)
    }

    private var nominalSeconds: Double { 1 / Double(max(preferredFramesPerSecond, 1)) }

    /// Builds the particles again when the Particles parameter asks for another count.
    private func applyParticles(_ values: TuningValues) {
        let wanted = values.particles(tier: tier)
        guard wanted != builtParticles else { return }
        builtParticles = wanted
        do {
            try renderer.rebuild(capacity: wanted)
            model.restartParticles(at: wanted)
        } catch {
            tuning.reportProblem("Couldn't make \(wanted.formatted()) particles: \(error)")
        }
    }

    /// What the tuning panel's top shows now.
    func readouts() -> TuningReadouts {
        let drawable = drawableSize
        return TuningReadouts(
            frames: model.frames.summary(now: CACurrentMediaTime()),
            nominalSeconds: nominalSeconds, gpuSeconds: gpuTimes.seconds,
            particles: renderer.particleCount,
            sceneSize: renderer.sceneSize.map {
                TuningReadouts.Size(width: $0.width, height: $0.height)
            },
            drawableSize: TuningReadouts.Size(
                width: Int(drawable.width), height: Int(drawable.height)),
            headroom: Double(headroom),
            timestep: tuning.effective.choice(.timestep, as: TimestepMode.self),
            stepSeconds: Double(model.lastStep), features: features, gpuName: renderer.device.name,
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
