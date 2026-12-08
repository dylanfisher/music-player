import AppKit
import Testing

@testable import Visualizer

@MainActor @Suite struct VisualizerWindowTests {
    @Test func theWindowTapsWhileOpenAndReleasesEverythingOnClose() throws {
        let output = StandInAudio()
        let visualizer = Visualizer { output }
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
        let visualizer = Visualizer { nil }
        visualizer.show()
        let first = try #require(visualizer.window)
        visualizer.show()
        #expect(visualizer.window === first)
        first.close()
    }
}
