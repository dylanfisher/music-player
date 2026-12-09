import AppKit
import Testing

@testable import Visualizer

/// A tuning file in a folder of its own under the temporary folder, never the app's.
func temporaryTuningFile() -> URL {
    FileManager.default.temporaryDirectory
        .appendingPathComponent("visualizer-tuning-\(UUID().uuidString)", isDirectory: true)
        .appendingPathComponent("visualizer-tuning.json", isDirectory: false)
}

@MainActor @Suite struct VisualizerWindowTests {
    @Test func theWindowTapsWhileOpenAndReleasesEverythingOnClose() throws {
        let output = StandInAudio()
        let visualizer = Visualizer(
            playedAudio: { output }, track: { nil }, tuningFile: temporaryTuningFile(),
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
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.2))
        #expect(view == nil)
    }

    @Test func aNewWindowStartsUnpausedAndShowingTheTunedValues() throws {
        let visualizer = Visualizer(
            playedAudio: { nil }, track: { nil }, tuningFile: temporaryTuningFile(), settings: nil)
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
    }

    @Test func holdingDEndsWhenTheViewLosesFocusOrTheWindowOrAppResigns() throws {
        let visualizer = Visualizer(
            playedAudio: { nil }, track: { nil }, tuningFile: temporaryTuningFile(), settings: nil)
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
            playedAudio: { nil }, track: { nil }, tuningFile: temporaryTuningFile(), settings: nil)
        visualizer.show()
        let first = try #require(visualizer.window)
        visualizer.show()
        #expect(visualizer.window === first)
        first.close()
    }

    /// The panel opens beside the visualizer, fits a 1440 by 900 screen, and closes again.
    @Test func theTuningPanelTogglesAndFits() throws {
        let visualizer = Visualizer(
            playedAudio: { nil }, track: { nil }, tuningFile: temporaryTuningFile(), settings: nil)
        visualizer.toggleTuning()
        let panel = try #require(visualizer.tuningWindow)
        #expect(visualizer.window != nil)
        #expect(panel.isFloatingPanel)
        #expect(panel.frame.width <= 1440 && panel.frame.height <= 900 - 25)
        visualizer.toggleTuning()
        #expect(visualizer.tuningWindow == nil)
        visualizer.window?.close()
    }
}
