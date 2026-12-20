import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The passes after the steer whose levers are at 0 by default cost nothing there: with the
/// director on over hard music at the defaults, no step encodes the flash's field, the bound's
/// outline or the forms' variety, the swimmers' step reads no join and the steer no current.
/// Fails if one of them runs at its lever's 0, as a pass, a texture or a branch taken.
@Suite(.largeStack) struct LeverZeroPassesTests {
    @Test func noPassRunsForALeverAtZero() throws {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 4096)
        #expect(made.tuning[.flashTravel] == 0)
        #expect(made.tuning[.boundOutline] == 0)
        #expect(made.tuning[.formVariety] == 0)
        #expect(made.tuning[.swimmersJoin] == 0)
        var shaping = AudioShaping()
        var steps = 0
        for frame in 0..<480 {
            let features = shaping.features(
                live: DirectorTests.hard(Double(frame) / 60), mode: .live, smoothingSeconds: 0,
                dt: 1.0 / 60)
            let commands = try #require(made.makeCommandBuffer())
            made.encodeStep(features: features, dt: 1.0 / 60, on: commands)
            commands.commit()
            let step = try #require(made.lastStep)
            #expect(step.flash == .zero, "frame \(frame)")
            #expect(!BoundOutlineShaders.runs(step), "frame \(frame)")
            #expect(!made.formVariety.runs(step), "frame \(frame)")
            #expect(step.swimJoin.x == 0, "frame \(frame)")
            #expect(step.localOrder.y == 0, "frame \(frame)")
            steps += 1
            commands.waitUntilCompleted()
        }
        #expect(steps == 480)
    }
}
