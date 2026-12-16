import Metal
import Testing

@testable import Choreography
@testable import Visualizer

/// Fine structure at high counts (ADR 0416): past `FlockRenderer.grainCount` particles the
/// strands' wander shrinks with the count and the formations' pull stiffens; at the count or
/// under, and at 0, nothing changes.
@Suite(.largeStack) struct FineStructureTests {
    /// A renderer of `count` with the director off, the sheets held and Fine Structure at
    /// `lever`, stepped and drawn a few frames; its particles, its last frame's pixels and its
    /// last uniform's `fine`.
    static func run(count: Int, lever: Double) throws -> (
        positions: [SIMD4<Float>], pixels: [Float], fine: SIMD4<Float>
    ) {
        let renderer = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: count)
        renderer.tuning[.director] = 0
        renderer.tuning[.formation] = Double(Formation.allCases.firstIndex(of: .sheets)!)
        renderer.tuning[.fineStructure] = lever
        let target = try renderer.makeTarget(width: 160, height: 90)
        for _ in 0..<3 {
            let commands = try #require(renderer.makeCommandBuffer())
            renderer.encodeFrame(
                into: target, features: .untapped, dt: 1.0 / 120, headroom: 1, on: commands)
            commands.commit()
            commands.waitUntilCompleted()
            #expect(commands.error == nil)
        }
        return (
            try renderer.readPositions(), try renderer.pixels(of: target),
            try #require(renderer.lastStep).fine
        )
    }

    /// At the grain's count the flock steps and draws the same bit for bit at the lever's
    /// most as at 0. Mutation: the share taken against half the count fails.
    @Test func atTheGrainsCountNothingChanges() throws {
        let count = Int(FlockRenderer.grainCount)
        let off = try Self.run(count: count, lever: 0)
        let on = try Self.run(count: count, lever: 1)
        #expect(on.fine == SIMD4(1, 1, 0, 0))
        #expect(off.positions == on.positions)
        #expect(off.pixels == on.pixels)
    }

    /// The panel's value reaches the step: at twice the count, the particles keep their jitter
    /// toward the square root of a half and the flock steps otherwise; at 0 the uniform is
    /// none. Mutation: the lever not read, taken as 1, fails.
    @Test func pastItsCountTheLeverReachesTheStep() throws {
        let count = 2 * Int(FlockRenderer.grainCount)
        let off = try Self.run(count: count, lever: 0)
        let on = try Self.run(count: count, lever: 1)
        #expect(off.fine == SIMD4(1, 1, 0, 0))
        let kept = 1 - FineStructure.jitter * (1 - Float(0.5).squareRoot())
        #expect(abs(on.fine.x - kept) < 1e-6, "\(on.fine)")
        #expect(off.positions != on.positions)
    }
}
