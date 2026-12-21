import Testing

@testable import Choreography
@testable import Visualizer

/// The tuning panel's test scenes, stepped with no director and no audio.
@Suite(.largeStack) struct TestSceneTests {
    /// Every scene's settings are values of their parameters, and the director is off in each.
    @Test func everySceneLoads() {
        for scene in TestScene.allCases {
            #expect(!scene.values(keeping: TuningValues()).isOn(.director))
        }
    }

    /// The flock scene sits at its transition, where Local Order decides the side: under 0
    /// the flock's cells agree, over 0 they don't. Fails if the scene's alignment and noise
    /// leave the transition, or the steer pass drops the lever.
    @Test func localOrderTipsTheFlockScene() throws {
        // Local Order alone: Flock Order and Density Drag held at 0 (ADR 0483).
        let held: [Tune: Double] = [.flockOrder: 0, .densityDrag: 0]
        let streams = try FlockOrderMeasure.order(
            .flock, held.merging([.localOrder: -2]) { $1 }, frames: 1200)
        let boil = try FlockOrderMeasure.order(
            .flock, held.merging([.localOrder: 2]) { $1 }, frames: 1200)
        #expect(streams.cells > boil.cells + 0.3, "\(streams) against \(boil)")
    }
}
