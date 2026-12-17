import Metal
import Testing

@testable import Choreography
@testable import Visualizer

/// Filaments in the free looks (ADR 0425): past `FlockRenderer.grainCount` particles a free
/// look's flock is pulled toward the zeros of a noise field; at the count or under, at 0, and
/// on a look all shape, the cells or the vortex, nothing changes.
@Suite(.largeStack) struct FreeFilamentsTests {
    /// A renderer of `count` with the director off, `formation` held and Filaments at `lever`,
    /// stepped and drawn a few frames; its particles, its last frame's pixels and its last
    /// uniform's `fine`.
    static func run(count: Int, lever: Double, formation: Formation = .field) throws -> (
        positions: [SIMD4<Float>], pixels: [Float], fine: SIMD4<Float>
    ) {
        let renderer = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: count)
        renderer.tuning[.director] = 0
        renderer.tuning[.formation] = Double(Formation.allCases.firstIndex(of: formation)!)
        renderer.tuning[.filaments] = lever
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

    /// At the grain's count a free look steps and draws the same bit for bit at the lever's
    /// most as at 0. Mutation: the reach taken against half the count fails.
    @Test func atTheGrainsCountNothingChanges() throws {
        let count = Int(FlockRenderer.grainCount)
        let off = try Self.run(count: count, lever: 0)
        let on = try Self.run(count: count, lever: 1)
        #expect(on.fine.z == 0)
        #expect(off.positions == on.positions)
        #expect(off.pixels == on.pixels)
    }

    /// The panel's value reaches the step of a free look past the count, and none of a look a
    /// formation holds whole, nor the vortex's. Mutation: the lever not read, taken as 1,
    /// fails; the free share not read fails; the vortex's share not read fails.
    @Test func pastItsCountTheLeverReachesAFreeLooksStep() throws {
        let count = 2 * Int(FlockRenderer.grainCount)
        let off = try Self.run(count: count, lever: 0)
        let on = try Self.run(count: count, lever: 1)
        #expect(off.fine.z == 0)
        let reach = 1 - Float(0.5).squareRoot()
        #expect(abs(on.fine.z - reach) < 1e-6, "\(on.fine)")
        #expect(off.positions != on.positions)
        let sheets = try Self.run(count: count, lever: 1, formation: .sheets)
        #expect(sheets.fine.z == 0, "\(sheets.fine)")
        let vortex = try Self.run(count: count, lever: 1, formation: .vortex)
        #expect(vortex.fine.z == 0, "\(vortex.fine)")
    }
}
