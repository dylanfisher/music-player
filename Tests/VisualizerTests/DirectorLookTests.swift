import AppKit
import Foundation
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The director's looks (ADR 0248): what it picks for the character, when it changes them, and
/// the panel's fixed axes.
extension DirectorTests {
    /// N in the window: the next look, at once, never the formation it had, and the log says
    /// so.
    @MainActor @Test func nGoesToTheNextLook() {
        #expect(VisualizerView.key(characters: "n", flags: []) == .look)
        var director = Director()
        let before = director.looks.look
        director.nextLook(base: TuningValues())
        #expect(director.looks.look.formation != before.formation)
        #expect(director.log.lines.last?.contains("hand") == true, "\(director.log.lines)")
    }
}
