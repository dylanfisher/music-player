import Analysis
import AppKit
import Choreography
import Log
import MetalKit
import Playback
import QuartzCore

/// The flock's view: an `MTKView` at the screen's top frame rate whose drawable is half float in
/// extended linear Display P3, so light past SDR white reaches an EDR screen (ADR 0244). It draws
/// only while the model says so, with the tuning panel's values (ADR 0245). Keys: slash, or
/// question mark, shows and hides the menu of them all, V the song playing, I the stats line and T
/// the tuning panel; P pauses, period steps one frame while paused, and holding D
/// shows the defaults; S, B and C fire a shock from the low orb, a burst and a comet (ADR 0246),
/// E a chain of detonations (ADR 0540), L a slam (ADR 0562), O a collision and Z a snap (ADR 0566), F a flyby (ADR 0577);
/// N goes to the director's next look
/// (ADR 0248); M marks where the owner heard the music change and U takes the last mark back (ADR 0274); K takes a
/// snapshot (ADR 0377); A turns the audition of looks on, holding the look on screen, and off, back
/// to the director's (ADR 0449); R and G roll a look to audition, Left and Right step through the
/// looks rolled, Y keeps the one on screen and X rejects it (ADR 0447); 1 to 9 recall a kept look
/// into slot A or B, scrolling moves the share between them and W switches the middle between a
/// blend and a mingle (ADR 0448); H breeds a child of A and B; each of those keys shows a label at
/// the top left for a few seconds (ADR 0449), and while the mode is on a dim mark says so there. A
/// paused view still draws, with no step, so the panel's changes and a resize show. The frames are
/// drawn off the main thread, paced by the display (ADR 0278); `MTKView` sets up the layer and
/// sizes its drawables.
@MainActor
final class VisualizerView: MTKView {
    /// The keys it takes, without Command, Control or Option; Shift and Caps Lock don't matter.
    enum Key: String, CaseIterable {
        case menu = "/"
        case song = "v"
        case stats = "i"
        case panel = "t"
        case look = "n"
        case pause = "p"
        case step = "."
        case defaults = "d"
        case shock = "s"
        case burst = "b"
        case comet = "c"
        case detonation = "e"
        case slam = "l"
        case collision = "o"
        case snap = "z"
        case flyby = "f"
        case mark = "m"
        case unmark = "u"
        case snapshot = "k"
        case audition = "a"
        case roll = "r"
        case rollMajor = "g"
        case back = "\u{F702}"
        case forward = "\u{F703}"
        case keep = "y"
        case reject = "x"
        case middleKind = "w"
        case breed = "h"
        case recall1 = "1"
        case recall2 = "2"
        case recall3 = "3"
        case recall4 = "4"
        case recall5 = "5"
        case recall6 = "6"
        case recall7 = "7"
        case recall8 = "8"
        case recall9 = "9"

        /// The arrow keys, which come with Function set.
        static let arrows: Set<Key> = [.back, .forward]

        /// The kept look a number key recalls, 1 the newest.
        var recall: Int? { Int(rawValue) }
    }

    /// The flock's frames, drawn on the render loop's queue (ADR 0278).
    private let loop: RenderLoop<FlockFrames>
    /// What asks for frames, in place of `MTKView`'s display link, which stays paused.
    private let ticks: DisplayTicks
    /// The played audio of the output in use now, read after each frame.
    private let playedAudio: () -> (any PlayedAudio)?
    /// The track playing, read after each frame so the director hears of a new one.
    private let track: () -> VisualizedTrack?
    /// The song's map and the played position, from the app, when it gives them.
    private let song: SongFollower?
    private let tuning: TuningPanelModel
    /// Where M appends the owner's marks; nil outside a development build or under `--home`,
    /// where M and U only say so (ADR 0274).
    private let marks: ListeningMarks?
    private let gpuTimes = GPUTimes()
    /// Held while main resizes the layer's drawables and while the frames take one: a
    /// `CAMetalLayer` doesn't guard its size against `nextDrawable` on another thread.
    private let drawableLock = NSLock()
    private let gpuName: String
    /// What the last frame reported.
    private var report: FrameReport
    /// What the last frame reported for the tuning panel, while it was open.
    private var panelReport: FrameReport.Panel
    /// What main last posted the frames, so it posts only changes.
    private var sentTuning: TuningValues?
    private var sentPaused: Bool?
    private var sentTrack: VisualizedTrack??
    private var sentOutput: (any PlayedAudio)??
    private var sentHeadroom: CGFloat?
    private var sentFramesPerSecond: Int?
    private var sentPanelShown: Bool?
    private var sentFullScreen: Bool?
    private var sentOthers: [OtherDisplay.State] = []
    /// Called after each frame main hears of, for the panel's readouts.
    var frameDrawn: (Double) -> Void = { _ in }
    /// The color on screen at the last frame main heard of; nil unless `samplesScreen`.
    var screenColor: LightColor? { report.screenColor }
    /// The most frames a second, nil for the display's own rate.
    var frameRateLimit: Int? {
        didSet { if frameRateLimit != oldValue { post(.frameRateLimit(frameRateLimit)) } }
    }
    /// Whether the frames sample the color on screen, for the room's lights.
    var samplesScreen = false {
        didSet { if samplesScreen != oldValue { post(.lights(samplesScreen)) } }
    }
    /// The T key.
    var togglePanel: () -> Void = {}
    /// The K key.
    var takeSnapshot: () -> Void = {}
    /// Y and X, with their verdict.
    var keepLook: (LookKeep.Verdict) -> Void = { _ in }
    /// 1 to 9, with their number.
    var recallLook: (Int) -> Void = { _ in }
    /// Whether looks may be auditioned: in a development build, not under `--home`, as
    /// snapshots are taken (ADR 0447).
    var auditions = false
    /// Whether the tuning panel is open, so the frames report what it shows.
    var panelShown: () -> Bool = { false }
    /// What the other displays that show the flock are like now (ADR 0533).
    var otherDisplays: () -> [OtherDisplay.State] = { [] }
    /// What the window shows and whether the stats line does; the frames keep their own.
    private(set) var model: VisualizerModel
    private let stats = NSTextField(labelWithString: "")
    /// The song playing, under the stats line, and the track it was last written for.
    private let songInfo = NSTextField(labelWithString: "")
    private var songShown: VisualizedTrack??
    /// The menu of the keys, while it's up.
    private(set) var menuShown: KeyMenu?
    /// The audition's label under the stats line, and its fade (ADR 0449); and how many labels
    /// the frames had made at the last shown.
    private let caption = NSTextField(labelWithString: "")
    private var fade = CaptionFade()
    private var captions = 0
    /// The dim mark under the stats line while the audition's mode is on.
    private let auditionMark = NSTextField(labelWithString: "audition")
    /// The stats line and the label, at the top left.
    private let corner = NSStackView()
    /// The brightest value the screen shows now, 1 on SDR.
    private(set) var headroom: CGFloat = 1
    /// The frame the snapshot shows, over the Metal layer a window snapshot can't read.
    private var still: NSImageView?
    /// When the view, made for each window opened, was made, and when the screen changed, for
    /// a snapshot (ADR 0410).
    private let opened = CACurrentMediaTime()
    private var screenChanges = RecentTimes()

    init(
        renderer: FlockRenderer, playedAudio: @escaping () -> (any PlayedAudio)?,
        track: @escaping () -> VisualizedTrack?, song: SongSource? = nil,
        marks: ListeningMarks? = nil, tuning: TuningPanelModel, tier: Int, ticks: DisplayTicks
    ) {
        self.ticks = ticks
        self.marks = marks
        self.playedAudio = playedAudio
        self.track = track
        self.tuning = tuning
        gpuName = renderer.device.name
        model = VisualizerModel(particles: renderer.capacity)
        let frames = FlockFrames(
            renderer: renderer, tier: tier, tuning: tuning.effective, gpuTimes: gpuTimes
        ) { problem in Task { @MainActor in tuning.reportProblem(problem) } }
        report = frames.report
        panelReport = frames.panel
        let device = renderer.device
        let relay = ReportRelay()
        loop = RenderLoop(body: frames) { relay.view?.took($0) }
        let loop = loop
        let follower = song.map { SongFollower(source: $0, clock: CACurrentMediaTime) }
        if let follower { loop.follow(follower) }
        self.song = follower
        super.init(frame: NSRect(x: 0, y: 0, width: 800, height: 500), device: device)
        relay.view = self
        colorPixelFormat = FlockRenderer.pixelFormat
        colorspace = CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3)
        (layer as? CAMetalLayer)?.wantsExtendedDynamicRangeContent = true
        clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        isPaused = true
        enableSetNeedsDisplay = false
        autoResizeDrawable = false
        resizeDrawable()
        let drawableLock = drawableLock
        if let layer = layer as? CAMetalLayer {
            loop.sync { $0.attach(layer, sizedUnder: drawableLock) }
        } else {
            logger.error("the view's layer isn't a CAMetalLayer, so nothing draws")
        }
        stats.font = .monospacedDigitSystemFont(
            ofSize: NSFont.smallSystemFontSize, weight: .regular)
        stats.textColor = .white
        stats.isHidden = true
        songInfo.font = stats.font
        songInfo.textColor = .white
        songInfo.maximumNumberOfLines = 0
        songInfo.isHidden = true
        songInfo.isSelectable = false
        songInfo.refusesFirstResponder = true
        caption.font = .monospacedSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
        caption.textColor = .white
        caption.isHidden = true
        // A label the owner can't select or tab to, so the view keeps the keys.
        caption.isSelectable = false
        caption.refusesFirstResponder = true
        auditionMark.font = caption.font
        auditionMark.textColor = NSColor.white.withAlphaComponent(0.45)
        auditionMark.isHidden = true
        auditionMark.isSelectable = false
        auditionMark.refusesFirstResponder = true
        corner.orientation = .vertical
        corner.alignment = .leading
        corner.spacing = 4
        corner.addArrangedSubview(stats)
        corner.addArrangedSubview(songInfo)
        corner.addArrangedSubview(auditionMark)
        corner.addArrangedSubview(caption)
        corner.translatesAutoresizingMaskIntoConstraints = false
        addSubview(corner)
        NSLayoutConstraint.activate([
            corner.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            corner.topAnchor.constraint(equalTo: topAnchor, constant: 8),
        ])
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError("built in code, not from a nib") }

    override var acceptsFirstResponder: Bool { true }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        resizeDrawable()
        menuShown?.fit(in: bounds)
    }

    override func setBoundsSize(_ newSize: NSSize) {
        super.setBoundsSize(newSize)
        resizeDrawable()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        resizeDrawable()
    }

    /// Sizes the drawables to the view's pixels, in place of `MTKView`'s own resizing, under
    /// the lock the frames take a drawable under. `MTKView` gives its layer the size only when it
    /// draws by itself, which it never does here, so the layer gets it too: left out, the layer
    /// had a pixel a point, a quarter of a Retina display's.
    private func resizeDrawable() {
        let size = convertToBacking(bounds).size
        guard size.width > 0, size.height > 0, let layer = layer as? CAMetalLayer,
            size != layer.drawableSize || size != drawableSize
        else { return }
        drawableLock.withLock {
            drawableSize = size
            layer.contentsScale = size.width / bounds.width
            layer.drawableSize = size
        }
    }

    /// The modifiers that make a key something else: a menu or text-editing chord.
    private static let chordFlags: NSEvent.ModifierFlags = [
        .command, .control, .option, .function,
    ]

    /// The key typed as `characters` with `flags`, if it's one of ours.
    static func key(characters: String?, flags: NSEvent.ModifierFlags) -> Key? {
        guard let typed = characters?.lowercased(),
            let key = Key(rawValue: typed == "?" ? Key.menu.rawValue : typed)
        else { return nil }
        let chord = Key.arrows.contains(key) ? chordFlags.subtracting(.function) : chordFlags
        return flags.intersection(chord).isEmpty ? key : nil
    }

    private func key(_ event: NSEvent) -> Key? {
        Self.key(characters: event.charactersIgnoringModifiers, flags: event.modifierFlags)
    }

    override func keyDown(with event: NSEvent) {
        if menuShown != nil, event.keyCode == DisplayWindow.escape { return toggleMenu() }
        guard let key = key(event) else { return super.keyDown(with: event) }
        if event.isARepeat { return }
        press(key)
    }

    /// Does what `key` does, typed or clicked in the menu.
    func press(_ key: Key) {
        defer { lightMenu() }
        switch key {
        case .menu: toggleMenu()
        case .song: toggleSong()
        case .stats: toggleStats()
        case .panel: togglePanel()
        case .pause:
            tuning.isPaused.toggle()
            tuning.changed()
        case .step: tuning.stepOnce()
        case .defaults:
            tuning.showsDefaults = true
            tuning.changed()
        case .shock: post(.fire(.shock))
        case .burst: post(.fire(.burst))
        case .comet: post(.fire(.comet))
        case .detonation: post(.fire(.detonation))
        case .slam: post(.fire(.slam))
        case .collision: post(.fire(.collision))
        case .snap: post(.fire(.snap))
        case .flyby: post(.fire(.flyby))
        case .look: post(.nextLook)
        case .mark: mark()
        case .unmark: unmark()
        case .snapshot: takeSnapshot()
        case .roll: audition(.roll)
        case .rollMajor: audition(.rollMajor)
        case .back: audition(.back)
        case .forward: audition(.forward)
        case .audition: audition(.toggle)
        case .keep: keepLook(.kept)
        case .reject: keepLook(.rejected)
        case .middleKind: audition(.middleKind)
        case .breed: audition(.breed)
        case .recall1, .recall2, .recall3, .recall4, .recall5, .recall6, .recall7, .recall8,
            .recall9:
            guard auditions else { return note(Self.noAudition) }
            recallLook(key.recall!)
        }
    }

    /// Shows the menu of the keys, or takes it down.
    private func toggleMenu() {
        if let menuShown {
            menuShown.removeFromSuperview()
            self.menuShown = nil
            return
        }
        let menu = KeyMenu(development: auditions) { [weak self] key in
            guard let self else { return }
            // A click can't be held as D is, so the next one ends it.
            if key == .defaults, tuning.showsDefaults {
                stopShowingDefaults()
                lightMenu()
            } else {
                press(key)
            }
        }
        menuShown = menu
        addSubview(menu)
        menu.fit(in: bounds)
        lightMenu()
    }

    /// Lights the menu's keys whose switches are on.
    private func lightMenu() {
        guard let menuShown else { return }
        let switches: [(Key, Bool)] = [
            (.menu, true), (.song, !songInfo.isHidden), (.stats, model.showsStats),
            (.panel, panelShown()), (.pause, tuning.isPaused),
            (.defaults, tuning.showsDefaults), (.audition, auditions && report.auditioning),
        ]
        menuShown.light(Set(switches.filter(\.1).map(\.0)))
    }

    /// A click beside the menu takes it down.
    override func mouseDown(with event: NSEvent) {
        if menuShown != nil { toggleMenu() } else { super.mouseDown(with: event) }
    }

    private func toggleSong() {
        songInfo.isHidden.toggle()
        showSong()
    }

    /// Writes the song playing, if it shows and has changed.
    private func showSong() {
        guard !songInfo.isHidden else { return }
        let playing = track()
        guard songShown != .some(playing) else { return }
        songShown = .some(playing)
        songInfo.stringValue = playing?.lines.joined(separator: "\n") ?? "Nothing is playing"
    }

    /// The song's lines while they show, nil while they don't.
    var songText: String? { songInfo.isHidden ? nil : songInfo.stringValue }

    /// Scrolling moves the audition's share between A and B (ADR 0448); where looks aren't
    /// auditioned it's the view's as before.
    override func scrollWheel(with event: NSEvent) {
        guard auditions else { return super.scrollWheel(with: event) }
        let change = LookAudition.shareChange(
            scrolled: Double(event.scrollingDeltaY), precise: event.hasPreciseScrollingDeltas)
        if change != 0 { post(.audition(.scroll(change))) }
    }

    /// Hands a key of the audition to the frames, or says why there's none.
    func audition(_ press: LookAudition.Press) {
        guard auditions else { return note(Self.noAudition) }
        post(.audition(press))
    }

    static let noAudition =
        "no audition: looks are auditioned only in a development build, not under --home"

    /// Shows `shown` at the top left for a few seconds, where looks are auditioned
    /// (ADR 0449).
    func show(_ shown: LookCaption) {
        show(shown, at: CACurrentMediaTime())
    }

    private func show(_ shown: LookCaption, at now: Double) {
        guard auditions else { return }
        fade.show(shown, at: now)
        caption.stringValue = shown.text
        showCaption(now: now)
    }

    /// The label as it is at `now`: its opacity, hidden once faded.
    private func showCaption(now: Double) {
        let opacity = fade.opacity(at: now)
        caption.alphaValue = opacity
        caption.isHidden = opacity == 0
    }

    /// The label's text while it shows, nil while it doesn't.
    var captionShown: String? { caption.isHidden ? nil : caption.stringValue }

    /// Whether the mark of the audition's mode shows.
    var auditionMarkShown: Bool { !auditionMark.isHidden }

    /// Appends the track playing and how far into it playback is to the marks, after every
    /// mark and unmark pressed before it; the director's log says what was marked, or why
    /// nothing was.
    private func mark() {
        guard let marks else { return note(Self.noMarks) }
        guard let playing = track(), let seconds = song?.position(at: CACurrentMediaTime())?.seconds
        else {
            note("no mark: nothing is playing at a known position")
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
            Task { @MainActor [self] in self?.note(note) }
        }
    }

    /// Takes back the last mark, after every mark and unmark pressed before it.
    private func unmark() {
        guard let marks else { return note(Self.noMarks) }
        marks.undo { [weak self] result in
            let note =
                switch result {
                case .success(let mark):
                    String(
                        format: "took back the mark %.1f s into %@", mark.seconds, mark.title)
                case .failure(let error): "couldn't take back a mark: \(error)"
                }
            Task { @MainActor [self] in self?.note(note) }
        }
    }

    /// Has the frames write their journal's dumps to `log` (ADR 0423).
    func logFrames(to log: FrameLog) {
        post(.frameLog(log))
    }

    /// Writes `text` to the director's log.
    func note(_ text: String) {
        post(.note(text))
    }

    /// Posts `input` to the frames at once, after what changed of what they read from main, so
    /// a key pressed just after a track change acts on the new track.
    private func post(_ input: FrameInput) {
        collect()
        loop.post(input)
        loop.flush()
    }

    /// Keeps the next frame drawn, and the track playing and how far into it playback is now,
    /// for a snapshot (ADR 0377); `done` hears them, or why there's none, on main. Fails at
    /// once while the view isn't drawing, when no frame would come.
    func capture(
        then done:
            @escaping @MainActor (Result<FrameCapture, any Error>, VisualizedTrack?, Double?)
            -> Void
    ) {
        let playing = track()
        let seconds = song?.position(at: CACurrentMediaTime())?.seconds
        guard model.isDrawing else {
            let problem = VisualizerError(
                description: "The visualizer isn't drawing: show its window to take a snapshot.")
            return done(.failure(problem), playing, seconds)
        }
        post(.capture { result in Task { @MainActor in done(result, playing, seconds) } })
    }

    /// Whether playback played at its last report, nil without a song to follow.
    var isPlaying: Bool? { song?.isPlaying }

    /// `frame` with what main knows of a snapshot's conditions (ADR 0410): whether playback
    /// was paused when it was asked for, from `playing` then, how often the screen changed in
    /// the last minute, and how long the window has been open.
    func noting(_ frame: VisualizerSnapshot.Frame, playing: Bool?) -> VisualizerSnapshot.Frame {
        var noted = frame
        let now = CACurrentMediaTime()
        noted.conditions?.paused = playing.map { !$0 }
        noted.conditions?.screenChanges = screenChanges.count(now: now)
        noted.conditions?.windowSeconds = now - opened
        return noted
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

    /// Tells the frames what the window shows, and starts or stops drawing and tapping to
    /// match. Opening and closing wait for the frames' queue, so the tap is on or off on
    /// return and, once closed, no frame touches the renderer or the layer again.
    func update(open: Bool, visible: Bool, miniaturized: Bool) {
        let wasTapping = model.isTapping
        model.isOpen = open
        model.isVisible = visible
        model.isMiniaturized = miniaturized
        if !model.isDrawing {
            loop.close()
            ticks.stop()
        }
        feed()
        if model.isTapping != wasTapping {
            loop.sync { $0.window(open: open, visible: visible, miniaturized: miniaturized) }
        } else {
            loop.send { $0.window(open: open, visible: visible, miniaturized: miniaturized) }
        }
        if model.isDrawing {
            loop.open()
            let loop = loop
            ticks.start { loop.tick() }
        }
    }

    /// Draws `part` of the picture here, or all of it for nil, and the flock on `displays`
    /// besides (ADR 0533). Waits for the frames' queue, so no frame draws to a display dropped
    /// here once it returns.
    func show(part: ViewPart?, on displays: [OtherDisplay]) {
        // What the new ones were made with is what they hold.
        sentOthers = []
        loop.sync { $0.show(part: part, on: displays) }
    }

    /// Reads the screen's frame rate and headroom again, after the window moved to another
    /// screen, a screen's settings changed or a display, having slept, `woke`, and ticks at its
    /// refresh, making the display link if no display was active before. The link restarts
    /// only where the display, its refresh or a wake asks for it (ADR 0422).
    func screenChanged(woke: Bool = false) {
        screenChanges.record(CACurrentMediaTime())
        var refreshed = false
        if let screen = window?.screen {
            if let display = screen.displayID {
                ticks.follow(display: display)
            } else {
                // The frames keep the pace of the display the link last followed.
                logger.error(
                    "the screen \(screen.localizedName, privacy: .public) has no display number")
            }
            if screen.maximumFramesPerSecond != preferredFramesPerSecond {
                preferredFramesPerSecond = screen.maximumFramesPerSecond
                refreshed = true
            }
            headroom = screen.maximumExtendedDynamicRangeColorComponentValue
        }
        // The next frame's report sends the display again.
        sentFullScreen = nil
        let restarted = ticks.displaysChanged(woke: woke, refreshed: refreshed)
        loop.post(.screen(restarted: restarted))
        loop.flush()
    }

    /// After each frame main hears of: shows the stats line and the panel's readouts, and sends
    /// the next frames what changed.
    fileprivate func took(_ report: FrameReport) {
        self.report = report
        if let panel = report.panel { panelReport = panel }
        if report.captions != captions, let made = report.caption {
            captions = report.captions
            show(made, at: report.now)
        }
        showCaption(now: report.now)
        auditionMark.isHidden = !(auditions && report.auditioning)
        showStats(now: report.now)
        showSong()
        lightMenu()
        frameDrawn(report.now)
        feed()
    }

    /// Sends the frames what changed of what they read from main.
    private func feed() {
        collect()
        loop.flush()
    }

    /// Posts the frames what changed of what they read from main. A new track's change goes
    /// before its position's restart, in the same block.
    private func collect() {
        // The headroom follows the screen's brightness, so it's read after each frame; it's a
        // property read.
        if let screen = window?.screen {
            headroom = screen.maximumExtendedDynamicRangeColorComponentValue
        }
        if headroom != sentHeadroom {
            sentHeadroom = headroom
            loop.post(.headroom(Float(headroom)))
        }
        let others = otherDisplays()
        if others != sentOthers {
            sentOthers = others
            loop.post(.others(others))
        }
        if preferredFramesPerSecond != sentFramesPerSecond {
            sentFramesPerSecond = preferredFramesPerSecond
            loop.post(.framesPerSecond(preferredFramesPerSecond))
        }
        if let window, let screen = window.screen {
            let filled = window.styleMask.contains(.fullScreen) || window is DisplayWindow
            if filled != sentFullScreen {
                sentFullScreen = filled
                loop.post(
                    .display(
                        FrameDisplay(
                            refresh: screen.minimumRefreshInterval,
                            longest: screen.maximumRefreshInterval,
                            granularity: screen.displayUpdateGranularity, isFullScreen: filled)))
            }
        }
        let shown = panelShown()
        if shown != sentPanelShown {
            sentPanelShown = shown
            loop.post(.panel(shown))
        }
        let values = tuning.effective
        if values != sentTuning {
            sentTuning = values
            loop.post(.tuning(values))
        }
        if tuning.isPaused != sentPaused {
            sentPaused = tuning.isPaused
            loop.post(.paused(tuning.isPaused))
        }
        if tuning.takeStep() { loop.post(.step) }
        let playing = track()
        if sentTrack != .some(playing) {
            sentTrack = .some(playing)
            loop.post(.track(playing, seed: Director.seed(playing, at: Date())))
        }
        let audio = playedAudio()
        if sentOutput.map({ $0 !== audio }) ?? true {
            sentOutput = .some(audio)
            loop.post(.output(audio))
        }
        song?.follow(path: playing?.path)
        _ = song?.position(at: CACurrentMediaTime())
    }

    /// The screen's frame interval the last frame stepped by.
    var nominalSeconds: Double { report.nominalSeconds }

    /// The frames' statistics as of the last frame, for the panel's chart.
    var frames: FrameStats { panelReport.frames }

    /// The features the last frame followed, for the panel's meters.
    var features: LiveFeatures { report.features }

    /// What the director has done, for the panel's log.
    var directorLog: DirectorLog { panelReport.directorLog }

    /// What the director gave the last frame, nil with it off, for the panel's live values.
    var direction: Direction? { panelReport.direction }

    /// The director's plan and the position it plans from, for the panel's song strip.
    var plan: SongPlan? { panelReport.plan }
    var planSeconds: Double? { panelReport.planSeconds }
    /// The look on screen, for the strip's mark.
    var look: LookStatus? { panelReport.look }
    /// The map the app has of the track playing, for the strip's lanes and the analysis line:
    /// it gains its sound layers after the deep map, read here on main, where they arrive.
    var songMap: SongMap? { song?.map }

    /// What the tuning panel's top shows now.
    func readouts() -> TuningReadouts {
        let drawable = drawableSize
        return TuningReadouts(
            frames: panelReport.frames.summary(now: CACurrentMediaTime()),
            nominalSeconds: nominalSeconds, gpuSeconds: gpuTimes.seconds,
            particles: report.particles, particleNote: report.stats.note,
            sceneSize: panelReport.sceneSize,
            drawableSize: TuningReadouts.Size(
                width: Int(drawable.width), height: Int(drawable.height)),
            headroom: Double(headroom),
            timestep: tuning.effective.choice(.timestep, as: TimestepMode.self),
            stepSeconds: Double(panelReport.lastStep), features: report.features,
            occupancy: panelReport.occupancy, focus: panelReport.focus,
            director: panelReport.directorReadout,
            beatSource: panelReport.beatSource, look: panelReport.look, leads: panelReport.leads,
            cast: panelReport.cast,
            analysis: song.map { AnalysisStatus(map: $0.map, playing: track()?.path != nil) },
            analysisTimings: song?.timings,
            gpuName: gpuName,
            system: "macOS " + ProcessInfo.processInfo.operatingSystemVersionString)
    }

    private func showStats(now: Double) {
        guard model.statsDue(now: now) else { return }
        stats.stringValue = report.stats.line(headroom: Double(headroom))
    }

    /// Steps the flock `steps` frames at 60 a second without drawing, then shows one frame,
    /// mapped for SDR, as a still over the view, for `--snapshot-of visualizer`.
    func showStill(afterSteps steps: Int) throws {
        feed()
        let size = convertToBacking(bounds).size
        let width = max(Int(size.width), 1)
        let height = max(Int(size.height), 1)
        let image = try loop.sync { try $0.still(afterSteps: steps, width: width, height: height) }
        let view = still ?? NSImageView()
        view.image = NSImage(cgImage: image, size: bounds.size)
        view.imageScaling = .scaleAxesIndependently
        view.frame = bounds
        view.autoresizingMask = [.width, .height]
        if still == nil { addSubview(view, positioned: .below, relativeTo: corner) }
        still = view
    }
}

private let logger = moduleLogger()

/// Hands the frames' reports to the view, which is made after its loop.
@MainActor
private final class ReportRelay {
    weak var view: VisualizerView?
}
