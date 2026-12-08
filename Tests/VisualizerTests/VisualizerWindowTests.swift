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
            playedAudio: { output }, tuningFile: temporaryTuningFile(), settings: nil)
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

    @Test func showingItAgainKeepsOneWindow() throws {
        let visualizer = Visualizer(
            playedAudio: { nil }, tuningFile: temporaryTuningFile(), settings: nil)
        visualizer.show()
        let first = try #require(visualizer.window)
        visualizer.show()
        #expect(visualizer.window === first)
        first.close()
    }

    /// The panel opens beside the visualizer, fits a 1440 by 900 screen, and closes again.
    @Test func theTuningPanelTogglesAndFits() throws {
        let visualizer = Visualizer(
            playedAudio: { nil }, tuningFile: temporaryTuningFile(), settings: nil)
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
