import Foundation
import Testing
import simd

@testable import Choreography
@testable import Visualizer

/// The escape field (ADR 0493): where a drifting noise over the ways out stands over its
/// threshold, particles at the body's edge are pushed far out by a force in the steer pass, as
/// many strands as the field has peaks, and the camera's reach doesn't follow them.
@Suite(.largeStack) struct EscapeStrandTests {
    /// On the GPU, with a field of many peaks leaning to +x held out: particles end past the
    /// grid's guard, in many ways, not two or three, most on the drawn side, and the reach the
    /// camera frames grows by under 5%. At a weight of 0 none goes past the guard. Fails if the
    /// steer pass leaves the push out, or the bound or the guard keeps holding the freed
    /// particles, or the field acts as a few drawn lines.
    @Test func manyStrandsGoFarOutAndTheReachStays() throws {
        let count = 16_384
        func run(weight: Float) throws -> (far: [SIMD3<Float>], reach: Float) {
            let renderer = try FlockRenderer(
                device: FlockRenderer.systemDevice(), particleCount: count)
            renderer.tuning[.director] = 0
            renderer.tuning.holdFlockLevers()
            var direction = Direction(base: TuningValues())
            direction.escapeStrands = EscapeStrands.Frame(
                weight: weight, side: SIMD3(1, 0, 0), share: 0.08, reach: 2.5, scale: 4,
                drift: .zero, seed: 7)
            for _ in 0..<360 {
                try autoreleasepool {
                    var u = renderer.makeUniforms(
                        .untapped, dt: 1 / 60, headroom: 1, width: 64, height: 64)
                    FlockRenderer.encodeStrands(&u, direction)
                    let commands = try #require(renderer.makeCommandBuffer())
                    renderer.encodeStep(&u, on: commands)
                    commands.commit()
                    commands.waitUntilCompleted()
                }
            }
            let measured = try #require(try renderer.readCounts().reach)
            let points = try renderer.readPositions().map { SIMD3($0.x, $0.y, $0.z) }
            let far = points.filter { simd_length($0) > FlockSpace.gridHalfWidth * 1.05 }
            return (far, measured)
        }
        let off = try run(weight: 0)
        let on = try run(weight: 1)
        #expect(off.far.isEmpty, "\(off.far.count)")
        #expect(on.far.count > 20, "\(on.far.count) far out")
        // The far ways in cells of about 0.2 radians: a few drawn lines would fill a few.
        let cells = Set(
            on.far.map { point -> SIMD2<Int> in
                let way = simd_normalize(point)
                return SIMD2(Int(acos(way.z) / 0.2), Int((atan2(way.y, way.x) + .pi) / 0.2))
            })
        #expect(cells.count > 6, "\(cells.count) cells")
        let leaning = on.far.filter { simd_normalize($0).x > 0 }.count
        #expect(leaning * 3 > on.far.count * 2, "\(leaning) of \(on.far.count) on the side")
        #expect(on.reach < off.reach * 1.05, "reach \(on.reach) with strands, \(off.reach) without")
    }

    /// The passes after the steer let go the particles the steer does, though they skip half the
    /// noise where it can't decide. Fails if their bound on the skipped half is wrong.
    @Test func thePassesAfterTheSteerFreeTheSameParticles() throws {
        let harness = try SwarmHarness()
        var direction = Direction(base: TuningValues())
        direction.escapeStrands = EscapeStrands.Frame(
            weight: 1, side: SIMD3(0, 1, 0), share: 0.5, reach: 2, scale: 4, drift: .zero, seed: 9)
        var u = harness.uniforms()
        FlockRenderer.encodeStrands(&u, direction)
        var random = SeededRandom(seed: 5)
        let places = (0..<20_000).map { _ in
            let from = SIMD3(random.next(), random.next(), random.next()) * 2 - 1
            return SIMD4(1.5 * u.reach.x * from, random.next())
        }
        let buffer = try harness.buffer(places)
        let freed = try harness.floats(places.count, kernel: "probeStrands") { encoder, out in
            encoder.setBytes(&u, length: MemoryLayout<FlockUniforms>.stride, index: 0)
            encoder.setBuffer(buffer, offset: 0, index: 1)
            encoder.setBuffer(out, offset: 0, index: 2)
        }
        let near = zip(places, freed).filter {
            simd_length(SIMD3($0.0.x, $0.0.y, $0.0.z)) < EscapeStrandShaders.stray * u.reach.x
        }
        #expect(freed.allSatisfy { $0 == 0 || $0 == 3 })
        let count = near.filter { $0.1 == 3 }.count
        #expect(count > 500 && count < near.count - 500, "\(count) of \(near.count) freed")
    }

    /// The director's field reaches the steer pass's uniforms, its share as the noise's
    /// threshold, and none with the director off. Fails if the renderer leaves it out.
    @Test func theDirectorsFieldReachesTheUniforms() throws {
        var direction = Direction(base: TuningValues())
        direction.escapeStrands = EscapeStrands.Frame(
            weight: 0.7, side: SIMD3(0, 1, 0), share: 0.02, reach: 2, scale: 3,
            drift: SIMD3(0.5, 0, 0), seed: 12)
        let renderer = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 1_000)
        var u = renderer.makeUniforms(.untapped, dt: 1 / 60, headroom: 1, width: 64, height: 64)
        FlockRenderer.encodeStrands(&u, direction)
        let threshold = SnarePartMask.pieceThreshold(0.02)
        #expect(u.strands.0.x == 0.7 && u.strands.0.y == threshold && u.strands.0.w == 3)
        #expect(u.strands.0.z > 0 && u.strands.1 == SIMD4(0, 1, 0, 2))
        #expect(u.strands.2 == SIMD4(0.5, 0, 0, 12))
        FlockRenderer.encodeStrands(&u, nil)
        #expect(u.strands.0 == .zero && u.strands.1 == .zero && u.strands.2 == .zero)
    }
}
