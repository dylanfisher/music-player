import AppKit
import Testing

@testable import Choreography
@testable import Visualizer

@MainActor @Suite struct VisualizerWindowTests {
    @Test func theWindowTapsWhileOpenAndReleasesEverythingOnClose() throws {
        let output = StandInAudio()
        let visualizer = Visualizer(
            playedAudio: { output }, track: { nil }, savedTuning: SavedTuning(),
            saveTuning: { _ in },
            settings: nil)
        weak var view: VisualizerView?
        // The pool lets go of what the window's getters handed back autoreleased.
        try autoreleasepool {
            visualizer.show()
            let window = try #require(visualizer.window)
            #expect(output.taps == [true])
            view = window.contentView as? VisualizerView
            #expect(view?.model.isTapping == true)
            window.close()
        }
        #expect(output.taps == [true, false])
        #expect(visualizer.window == nil)
        // AppKit lets go of a closed window's views on a later turn of the run loop. The view
        // holds the only reference to the renderer, so that frees the GPU's resources too.
        // Turns of the run loop until it has, 0.2 s at most.
        let deadline = Date(timeIntervalSinceNow: 0.2)
        while view != nil && Date() < deadline {
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01))
        }
        #expect(view == nil)
    }

    @Test func aNewWindowStartsUnpausedAndShowingTheTunedValues() throws {
        let visualizer = Visualizer(
            playedAudio: { nil }, track: { nil }, savedTuning: SavedTuning(), saveTuning: { _ in },
            settings: nil)
        visualizer.show()
        visualizer.tuning.isPaused = true
        visualizer.tuning.showsDefaults = true
        try #require(visualizer.window).close()
        visualizer.show()
        #expect(!visualizer.tuning.isPaused)
        #expect(!visualizer.tuning.showsDefaults)
        visualizer.window?.close()
    }

    @Test func theShortcutsIgnoreShiftAndCapsLockButNotChords() {
        let key = VisualizerView.key
        #expect(key("d", []) == .defaults)
        #expect(key("D", [.shift]) == .defaults)
        #expect(key("p", [.capsLock]) == .pause)
        #expect(key("p", [.command]) == nil)
        #expect(key("t", [.control]) == nil)
        #expect(key("i", [.option, .capsLock]) == nil)
        #expect(key("x", []) == nil)
        #expect(key("S", [.shift]) == .shock)
        #expect(key("b", []) == .burst)
        #expect(key("c", [.command]) == nil)
        #expect(key("m", []) == .mark)
        #expect(key("U", [.shift]) == .unmark)
    }

    @Test func holdingDEndsWhenTheViewLosesFocusOrTheWindowOrAppResigns() throws {
        let visualizer = Visualizer(
            playedAudio: { nil }, track: { nil }, savedTuning: SavedTuning(), saveTuning: { _ in },
            settings: nil)
        visualizer.show()
        defer { visualizer.window?.close() }
        let window = try #require(visualizer.window)
        let view = try #require(visualizer.window?.contentView as? VisualizerView)
        let tuning = visualizer.tuning
        tuning.showsDefaults = true
        #expect(view.resignFirstResponder())
        #expect(!tuning.showsDefaults)
        tuning.showsDefaults = true
        NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: window)
        #expect(!tuning.showsDefaults)
        tuning.showsDefaults = true
        NotificationCenter.default.post(
            name: NSApplication.didResignActiveNotification, object: NSApp)
        #expect(!tuning.showsDefaults)
    }

    @Test func showingItAgainKeepsOneWindow() throws {
        let visualizer = Visualizer(
            playedAudio: { nil }, track: { nil }, savedTuning: SavedTuning(), saveTuning: { _ in },
            settings: nil)
        visualizer.show()
        let first = try #require(visualizer.window)
        visualizer.show()
        #expect(visualizer.window === first)
        first.close()
    }

    /// The view sizes its drawables itself, under the frames' drawable lock (ADR 0278): they
    /// follow the window's size in pixels.
    @Test func theDrawablesFollowTheWindowsSize() throws {
        let visualizer = Visualizer(
            playedAudio: { nil }, track: { nil }, savedTuning: SavedTuning(), saveTuning: { _ in },
            settings: nil)
        visualizer.show()
        defer { visualizer.window?.close() }
        let window = try #require(visualizer.window)
        let view = try #require(window.contentView as? VisualizerView)
        for size in [NSSize(width: 400, height: 300), NSSize(width: 640, height: 360)] {
            window.setContentSize(size)
            #expect(view.drawableSize == view.convertToBacking(view.bounds).size)
            #expect(view.bounds.size == size)
        }
    }

    /// With every display asleep a display link can't be made, and there is nothing to draw
    /// to: the window shows the flock's view, not an error, and nothing ticks. Once a display
    /// is active the link is made and ticks, and a frame runs; a display waking restarts it.
    @Test func withEveryDisplayAsleepTheViewWaitsForOne() async throws {
        let displays = StandInDisplays()
        let controller = VisualizerWindow(
            playedAudio: { nil }, track: { nil },
            tuning: TuningPanelModel(overriding: TuningValues()), displayLinks: displays.make)
        controller.showWindow(nil)
        defer { controller.window?.close() }
        let view = try #require(controller.window?.contentView as? VisualizerView)
        var frames = 0
        let drawn = Arrival()
        view.frameDrawn = { _ in
            frames += 1
            drawn.arrive()
        }
        // Visible whatever the real displays' state, so the view draws once something ticks.
        view.update(open: true, visible: true, miniaturized: false)
        #expect(displays.link == nil)
        displays.isActive = true
        NotificationCenter.default.post(
            name: NSApplication.didChangeScreenParametersNotification, object: NSApp)
        let link = try #require(displays.link)
        let tick = try #require(link.tick)
        tick()
        // The frame's report reaches main in a block of its own, which runs while this waits.
        await drawn.wait()
        #expect(frames > 0)
        #expect(link.isRunning)
        let before = link.calls.count
        NSWorkspace.shared.notificationCenter.post(
            name: NSWorkspace.screensDidWakeNotification, object: NSWorkspace.shared)
        // A start while the link runs does nothing, so the restart has to stop it first.
        #expect(Array(link.calls.dropFirst(before)) == [.stop, .start])
        #expect(link.isRunning)
        #expect(link.tick != nil)
    }

    /// The panel opens beside the visualizer, fits a 1440 by 900 screen, and closes again.
    @Test func theTuningPanelTogglesAndFits() throws {
        let visualizer = Visualizer(
            playedAudio: { nil }, track: { nil }, savedTuning: SavedTuning(), saveTuning: { _ in },
            settings: nil)
        visualizer.toggleTuning()
        let panel = try #require(visualizer.tuningWindow)
        #expect(visualizer.window != nil)
        #expect(panel.isFloatingPanel)
        #expect(panel.frame.width <= 1440 && panel.frame.height <= 900 - 25)
        visualizer.toggleTuning()
        #expect(visualizer.tuningWindow == nil)
        visualizer.window?.close()
    }

    /// At the panel's default size the director's log shows at least eight lines, with text
    /// past them, and no row's label is cut short.
    @Test func theTuningPanelShowsTheLogAndWholeLabels() throws {
        let visualizer = Visualizer(
            playedAudio: { nil }, track: { nil }, savedTuning: SavedTuning(), saveTuning: { _ in },
            settings: nil)
        visualizer.toggleTuning()
        let panel = try #require(visualizer.tuningWindow)
        panel.setContentSize(NSSize(width: 450, height: 800))
        let controller = try #require(panel.windowController as? TuningPanel)
        var log = DirectorLog()
        for line in 0..<40 { log.add("line \(line)", seconds: Float(line), beat: line) }
        controller.logView.show(log)
        panel.contentView?.layoutSubtreeIfNeeded()
        let lineHeight = try #require(controller.logView.textView.font).boundingRectForFont.height
        #expect(controller.logView.frame.height >= 8 * lineHeight)
        #expect(controller.logView.contentView.bounds.height >= 8 * lineHeight)
        #expect(controller.logView.textView.frame.height >= 40 * lineHeight * 0.9)
        let cut = Tune.allCases.filter { tune in
            let field = NSTextField(
                labelWithString: TuningPanelModel(overriding: TuningValues()).row(tune).label)
            field.font = TuningPanel.labelFont
            return field.intrinsicContentSize.width > TuningPanel.labelWidth - 10
        }
        #expect(
            cut.isEmpty, "\(cut.map { TuningPanelModel(overriding: TuningValues()).row($0).label })"
        )
        // And as laid out: no label shown is narrower than its text.
        func labels(_ view: NSView) -> [NSTextField] {
            view.subviews.flatMap(labels)
                + ((view as? NSTextField).map {
                    $0.isEditable || $0.isHiddenOrHasHiddenAncestor ? [] : [$0]
                } ?? [])
        }
        let narrow = labels(try #require(panel.contentView)).filter {
            $0.lineBreakMode == .byTruncatingTail
                && $0.frame.width + 0.5 < $0.intrinsicContentSize.width
        }
        #expect(narrow.isEmpty, "\(narrow.map { ($0.stringValue, $0.frame.width) })")
        visualizer.toggleTuning()
        visualizer.window?.close()
    }
}

/// Displays all asleep until `isActive`, and the link made once one is.
final class StandInDisplays {
    var isActive = false
    private(set) var link: StandInLink?

    func make() -> (any DisplayLink)? {
        guard isActive else { return nil }
        let made = StandInLink()
        link = made
        return made
    }
}

/// A display link that ticks only when the test calls its `tick`. Like `CoreVideoLink`, a
/// start while it runs takes the new tick and starts nothing.
final class StandInLink: DisplayLink {
    enum Call: Equatable {
        /// A start that started the link.
        case start
        /// A start while the link was running, which started nothing.
        case startWhileRunning
        case stop
    }

    private(set) var tick: (@Sendable () -> Void)?
    private(set) var isRunning = false
    /// Each start and stop, in order.
    private(set) var calls: [Call] = []

    func follow(display: CGDirectDisplayID) {}
    func start(_ tick: @escaping @Sendable () -> Void) {
        self.tick = tick
        calls.append(isRunning ? .startWhileRunning : .start)
        isRunning = true
    }
    func stop() {
        tick = nil
        isRunning = false
        calls.append(.stop)
    }
}
