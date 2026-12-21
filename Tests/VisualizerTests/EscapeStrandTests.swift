import Foundation
import Testing
import simd

@testable import Choreography
@testable import Visualizer

/// The escaping strands (ADR 0490): a thin share of the particles is pulled far out of the
/// body toward a strand's point by a force in the steer pass, and the camera's reach doesn't
/// follow them.
@Suite(.largeStack) struct EscapeStrandTests {
    /// On the GPU, with one strand held out along +x to 2.8 of the body's reach: a share of the
    /// flock near the strand's own ends up past the grid's guard toward its point, the rest
    /// stays inside it, and the reach the camera frames grows by under 5%. At a weight of 0
    /// none goes past the guard. Fails if the steer pass leaves the pull out, or the bound or
    /// the guard keeps holding the strand's particles.
    @Test func aShareGoesFarOutAndTheReachStays() throws {
        let count = 16_384
        func run(weight: Float) throws -> (far: Int, outside: Int, reach: Float) {
            let renderer = try FlockRenderer(
                device: FlockRenderer.systemDevice(), particleCount: count)
            renderer.tuning[.director] = 0
            renderer.tuning.holdFlockLevers()
            var reach: Float = 1
            for _ in 0..<360 {
                try autoreleasepool {
                    var u = renderer.makeUniforms(
                        .untapped, dt: 1 / 60, headroom: 1, width: 64, height: 64)
                    reach = u.reach.x
                    u.strands.0 = SIMD4(2.8 * reach, 0, 0, weight)
                    u.strands.1 = SIMD4(1.9 * reach, 0.3 * reach, 0, 0.08 * reach)
                    let commands = try #require(renderer.makeCommandBuffer())
                    renderer.encodeStep(&u, on: commands)
                    commands.commit()
                    commands.waitUntilCompleted()
                }
            }
            let measured = try #require(try renderer.readCounts().reach)
            let points = try renderer.readPositions().map { SIMD3($0.x, $0.y, $0.z) }
            let guardReach = FlockSpace.gridHalfWidth
            let far = points.filter {
                simd_length($0) > guardReach * 1.05 && simd_normalize($0).x > 0.85
            }.count
            let outside = points.filter { simd_length($0) > guardReach * 1.05 }.count
            return (far, outside, measured)
        }
        let off = try run(weight: 0)
        let on = try run(weight: 1)
        let held = Int(EscapeStrandShaders.share * Float(count))
        #expect(off.outside == 0, "\(off)")
        #expect(on.far > held / 3, "\(on.far) far out of the strand's \(held)")
        #expect(on.outside < held * 3 / 2, "\(on.outside) outside, the strand holds \(held)")
        #expect(
            on.reach < off.reach * 1.05, "reach \(on.reach) with the strand, \(off.reach) without")
    }

    /// The director's strands reach the steer pass's uniforms in world units by the body's
    /// reach, and none with the director off. Fails if the renderer leaves them out.
    @Test func theDirectorsStrandsReachTheUniforms() throws {
        var direction = Direction(base: TuningValues())
        direction.escapeStrands.strands[1] = EscapeStrands.Strand(
            tip: SIMD4(2, 0.5, 0, 0.7), bend: SIMD4(1.4, 0.4, 0.2, 0.06))
        let renderer = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 1_000)
        var u = renderer.makeUniforms(.untapped, dt: 1 / 60, headroom: 1, width: 64, height: 64)
        u.reach.x = 0.9
        FlockRenderer.encodeStrands(&u, direction)
        #expect(u.strands.2 == SIMD4(1.8, 0.45, 0, 0.7))
        #expect(abs(u.strands.3.w - 0.054) < 1e-6 && u.strands.0 == .zero)
        FlockRenderer.encodeStrands(&u, nil)
        #expect(u.strands.2 == .zero && u.strands.3 == .zero)
    }
}
