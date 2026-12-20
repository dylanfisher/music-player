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

    /// Raise the New Levers puts each at the top of its range, which is 1, from a default of
    /// 0, and changes nothing else. Fails if a lever in the list has moved off 0 by default.
    @Test func raisingTheNewLeversMovesOnlyThem() {
        let before = TuningValues()
        let raised = NewLevers.values(over: before)
        for tune in Tune.allCases {
            if NewLevers.levers.contains(tune) {
                #expect(before[tune] == 0 && raised[tune] == 1, "\(tune)")
            } else {
                #expect(raised[tune] == before[tune], "\(tune)")
            }
        }
    }

    /// The flock scene sits at its transition, where Local Order decides the side: under 0
    /// the flock's cells agree, over 0 they don't. Fails if the scene's alignment and noise
    /// leave the transition, or the steer pass drops the lever.
    @Test func localOrderTipsTheFlockScene() throws {
        let streams = try FlockOrderMeasure.order(.flock, [.localOrder: -2], frames: 1200)
        let boil = try FlockOrderMeasure.order(.flock, [.localOrder: 2], frames: 1200)
        #expect(streams.cells > boil.cells + 0.3, "\(streams) against \(boil)")
    }
}
