import Testing

@testable import Choreography
@testable import Visualizer

/// Flock Order reaches the steer pass (ADR 0469).
@Suite(.largeStack) struct FlockOrderWiringTests {
    /// With Flock Order up, the Flock and Noise scene at the panel's alignment, which boils at
    /// 0, sits between a boil and a stream, and its cells differ more from each other. Fails if
    /// the lever doesn't reach the uniforms or the table no longer finds the transition.
    @Test func flockOrderPutsTheSceneAtItsTransition() throws {
        let alignment = Tune.alignment.defaultValue
        let before = try FlockOrderMeasure.order(.flock, [.alignment: alignment])
        let at = try FlockOrderMeasure.order(.flock, [.alignment: alignment, .flockOrder: 1])
        #expect((0.35...0.8).contains(at.cells), "\(at)")
        #expect(at.spread > before.spread, "\(at) against \(before)")
    }
}
