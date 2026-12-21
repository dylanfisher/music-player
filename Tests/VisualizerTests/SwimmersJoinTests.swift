import Testing
import simd

@testable import Choreography
@testable import Visualizer

/// Swimmers Join (ADR 0464) from the panel through the director to the swimmers' step, on this
/// Mac's GPU: 262,144 particles under a swimmers draw the director is held to, to
/// `SwimmersWiringTests`' music. At 16k the swimmers' cells are denser than the body, so the
/// grid round them reads the swimmers, not the body: the count must be one where the body is
/// the denser, as at the owner's moments.
@Suite(.largeStack) struct SwimmersJoinTests {
    static let draw = Swimmers.Draw(share: 0.25, drums: 1)

    /// The body's density where the swimmers are over its density at its own particles
    /// (`SwimmerPlacement.mingle`) after 600 frames at Swimmers Join `lever`, and each step's
    /// lane.
    static func run(_ lever: Double) throws -> (mingle: Float, lanes: [Float]) {
        let made = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: 262_144)
        made.tuning.silenceSwarm()
        made.tuning[.director] = 1
        made.tuning[.swimmersJoin] = lever
        made.tuning[.swimmerMusic] = 0
        var lanes: [Float] = []
        let commands = try #require(made.makeCommandBuffer())
        for frame in 0..<600 {
            if frame == 1 { made.director.heardSnare.swimmers.pinned = draw }
            made.encodeStep(
                features: SwimmersWiringTests.features(frame), dt: SwimmersWiringTests.step,
                on: commands)
            lanes.append(made.lastStep?.swimJoin.x ?? 0)
        }
        commands.commit()
        commands.waitUntilCompleted()
        let measure = SwimmerPlacement.measure(
            positions: try made.readPositions(), velocities: try made.readVelocities(),
            share: draw.share, settle: 1, top: 1, viewProjection: matrix_identity_float4x4)
        return (measure.mingle, lanes)
    }

    /// At 1 the swimmers sit where the body is denser than at 0 (0.59 to 0.72 when written);
    /// at 0 every step's lane is 0, so the swimmers' step skips the join, and its positions
    /// and lights match the code before it (`SwimmersJoinHash`). Fails if the lever doesn't
    /// reach the director's frame or the uniform, or the pull doesn't gather.
    @Test func joinedSwimmersSitInTheBody() throws {
        let off = try Self.run(0)
        let on = try Self.run(1)
        #expect(off.lanes.allSatisfy { $0 == 0 })
        #expect(on.lanes.last ?? 0 > 0.5, "\(on.lanes.last ?? 0)")
        #expect(on.mingle > 1.1 * off.mingle, "mingle \(off.mingle) to \(on.mingle)")
    }
}
