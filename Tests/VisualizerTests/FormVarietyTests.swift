import Testing
import simd

@testable import Choreography
@testable import Visualizer

/// Form Variety (`FormVariety`): each showing draws its own rings and lattice, and the lever
/// takes the rings from even to the draw in a pass after the steer.
@Suite(.largeStack) struct FormVarietyTests {
    /// Two showings draw different rings and lattices, and one showing draws the same ones
    /// each time. Fails if the draw ignores the showing's number or draws at random.
    @Test func eachShowingDrawsItsOwnRings() {
        let one = FormVariety.drawn(seed: 0.31)
        let other = FormVariety.drawn(seed: 0.72)
        #expect(one == FormVariety.drawn(seed: 0.31))
        #expect(one.rings != other.rings)
        #expect(one.ringScale != other.ringScale)
        #expect(one.cell != other.cell)
        let offsets = one.rings.map(\.x)
        #expect(offsets.max()! - offsets.min()! > 0.05, "\(offsets)")
    }

    /// How far, on average, the rings' particles sit off the even rings out from the axis,
    /// in spacings, after 240 frames of 4,096 particles at Form Variety `lever`.
    static func offEven(_ lever: Double) throws -> (renderer: FlockRenderer, off: Float) {
        let made = try FlockShapeTests.live(.rings, frames: 240, particles: 4096) {
            $0.tuning[.formVariety] = lever
        }
        let step = try #require(made.lastStep)
        let a = SIMD3(step.axis.x, step.axis.y, step.axis.z)
        let spacing = step.fold.w
        let off = try made.readPositions().map { p -> Float in
            let q = SIMD3(p.x, p.y, p.z)
            let r = simd_length(q - simd_dot(q, a) * a) / spacing
            return abs(r - max(r.rounded(), 1))
        }
        return (made, off.reduce(0, +) / Float(off.count))
    }

    /// At its whole the lever reaches the pass and the rings' particles spread off the even
    /// radii further than at 0. Fails if the lever never reaches the kernel or the pass
    /// doesn't move the rings.
    @Test func theLeverSpreadsTheRingsRadii() throws {
        let varied = try Self.offEven(1)
        let even = try Self.offEven(0)
        #expect(varied.renderer.formVariety.lever == 1)
        #expect(varied.renderer.formVariety.runs(try #require(varied.renderer.lastStep)))
        #expect(varied.off > even.off * 1.2, "\(varied.off) against \(even.off)")
        // And the lattice's drawn cell and bars step it with every position finite.
        let lattice = try FlockShapeTests.live(.lattice, frames: 120, particles: 4096) {
            $0.tuning[.formVariety] = 1
        }
        #expect(lattice.formVariety.runs(try #require(lattice.lastStep)))
        #expect(
            try lattice.readPositions().allSatisfy {
                $0.x.isFinite && $0.y.isFinite && $0.z.isFinite
            })
    }
}
