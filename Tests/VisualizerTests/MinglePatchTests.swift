import Testing
import simd

@testable import Choreography
@testable import Visualizer

/// A mingle in patches in the steer pass (ADR 0495): its share runs ahead in some regions of
/// the body and behind in others.
@Suite(.serialized, .largeStack) struct MinglePatchTests {
    /// A sphere's flock after one step from the same particles, mingling out of the sphere at
    /// `share` with the patches' weight `weight`: each look's forces far apart, so a particle's
    /// step says which side it took.
    static func step(share: Float, weight: Float, leans: Float = 0) throws -> (
        positions: [SIMD4<Float>], velocities: [SIMD4<Float>]
    ) {
        let made = try FlockShapeTests.live(.sphere, frames: 60, particles: 16384)
        made.steerUniforms = { u in
            u.mingle = SIMD4(share, 1, 0.3, -1)
            u.mingleFrom = SIMD4(0.3, 1, 3, 0.3)
            u.mingleTo = SIMD4(3, 1, 0.3, 3)
            u.mingleShapes = SIMD4(2, 0, 0, 0.12)
            u.minglePatch = (SIMD4(weight, 1.2, leans, leans), SIMD4(3.1, 7.4, 1.9, 0))
        }
        try OrganicShapeTests.step(made, frames: 1)
        return (try made.readPositions(), try made.readVelocities())
    }

    /// Each region's mean side at the mingle's middle, 0 the old look to 1 the new: its
    /// particles' steps projected onto the way from the step all of them take at share 0 to
    /// the one at share 1, in cubes of a third of the sphere's radius holding 100 or more.
    static func regions(weight: Float, leans: Float = 0) throws -> [Float] {
        let (old, new) = (
            try step(share: 0, weight: weight, leans: leans),
            try step(share: 1, weight: weight, leans: leans)
        )
        let middle = try step(share: 0.5, weight: weight, leans: leans)
        var sums: [SIMD3<Int32>: (along: Float, whole: Float, count: Int)] = [:]
        for index in middle.positions.indices {
            let p = middle.positions[index]
            let cell = SIMD3<Int32>(
                Int32((p.x * 3).rounded(.down)), Int32((p.y * 3).rounded(.down)),
                Int32((p.z * 3).rounded(.down)))
            let way = new.velocities[index] - old.velocities[index]
            let moved = middle.velocities[index] - old.velocities[index]
            var sum = sums[cell] ?? (0, 0, 0)
            sum.along += simd_dot(moved, way)
            sum.whole += simd_dot(way, way)
            sum.count += 1
            sums[cell] = sum
        }
        return sums.values.filter { $0.count >= 100 && $0.whole > 0 }.map { $0.along / $0.whole }
    }

    /// With the patches on, some regions of the body have taken the new look and others hold
    /// the old at the mingle's middle; with them off every region is about halfway.
    @Test func aMingleAdvancesInPatches() throws {
        let off = try Self.regions(weight: 0)
        let on = try Self.regions(weight: 1)
        let assembling = try Self.regions(weight: 1, leans: 1)
        #expect(off.count >= 8 && on.count >= 8, "\(off.count), \(on.count) regions")
        #expect(off.max()! - off.min()! < 0.3, "off: \(off.sorted())")
        #expect(on.min()! < 0.25 && on.max()! > 0.75, "on: \(on.sorted())")
        // Dense first and strand by strand (ADR 0553), it still holds both looks at once.
        #expect(assembling != on && assembling.max()! - assembling.min()! > 0.5)
    }
}
