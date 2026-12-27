import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// Flock Order reaches the steer pass (ADR 0469).
@Suite(.largeStack) struct FlockOrderWiringTests {
    /// With Flock Order up, the Flock and Noise scene at the panel's alignment, which boils at
    /// 0, sits between a boil and a stream, and its cells differ more from each other. Fails if
    /// the lever doesn't reach the uniforms or the table no longer finds the transition.
    @Test func flockOrderPutsTheSceneAtItsTransition() throws {
        let alignment = Tune.alignment.defaultValue
        // Density Drag, another feature, held at 0 (ADR 0483); Flock Order's 0 set, not assumed.
        let before = try FlockOrderMeasure.order(
            .flock, [.alignment: alignment, .flockOrder: 0, .densityDrag: 0])
        let at = try FlockOrderMeasure.order(
            .flock, [.alignment: alignment, .flockOrder: 1, .densityDrag: 0])
        #expect((0.35...0.8).contains(at.cells), "\(at)")
        #expect(at.spread > before.spread, "\(at) against \(before)")
    }

    /// With Flock Order up and the director on over hard music, the Local Order the director
    /// sets is the steer pass's each step, and it moves off the panel's 0. Fails if the steer
    /// reads the panel's value in its place.
    @Test func theDirectedLocalOrderReachesTheSteer() throws {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 4096)
        made.tuning[.flockOrder] = 1
        var shaping = AudioShaping()
        var directed = false
        for frame in 0..<240 {
            let features = shaping.features(
                live: DirectorTests.hard(Double(frame) / 60), mode: .live, smoothingSeconds: 0,
                dt: 1.0 / 60)
            let commands = try #require(made.makeCommandBuffer())
            made.encodeStep(features: features, dt: 1.0 / 60, on: commands)
            commands.commit()
            let local = try #require(made.direction).localOrder
            // Too low to see, it is off (ADR 0625).
            let reaches = abs(local) < FaintLevels.weight ? 0 : local
            let given = try #require(made.lastStep).localOrder.x
            #expect(given == reaches, "frame \(frame): \(local)")
            directed = directed || local != 0
        }
        #expect(directed)
    }
}
