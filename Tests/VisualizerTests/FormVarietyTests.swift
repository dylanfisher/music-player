import Foundation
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

    /// A composition's rings are few and unequal, one of them open, and its lattice loses its
    /// bars toward one side, no two showings alike; with none showing the pass's lanes are the
    /// showing's even draw, as they are at a share of 0.
    @Test func aCompositionsDrawIsLopsided() throws {
        let lopsided = (1...40).map { FormVariety.Lopsided.drawn(seed: Float($0) / 41) }
        for draw in lopsided {
            let kept = draw.rings.filter { $0.y > FormVariety.ringGone }
            #expect(!kept.isEmpty)
            #expect(kept.contains { $0.w >= FormVariety.Lopsided.breaks.lowerBound })
            #expect(abs(simd_length(draw.way) - 1) < 1e-4)
        }
        #expect(Set(lopsided.map(\.opens)).count == lopsided.count)
        let strengths = lopsided.map { $0.rings.map(\.y).max()! - $0.rings.map(\.y).min()! }
        #expect(strengths.min()! > 0.3, "\(strengths)")
        func packed(_ composed: Float) -> [SIMD4<Float>] {
            var variety = FormVariety()
            variety.step(lever: 1, seed: 0.3, kick: 0, snare: 0, composed: composed, dt: 1 / 60)
            return variety.packed()
        }
        #expect(packed(1)[2..<10] != packed(0)[2..<10])
        let none = packed(0)
        #expect(Array(none[2..<10]) == FormVariety.drawn(seed: 0.3).rings)
        #expect(none.suffix(2).allSatisfy { $0 == .zero })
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

    /// How far the rings' particles' distance from the axis swings four times round it: its
    /// fourth harmonic over its mean, after 360 frames of 16,384 particles at Form Variety 1 on
    /// generated music with the rings held as `shape`. A circle's is near 0, whatever its
    /// tilt; a square's corners stand out. `VISUALIZER_SHAPE_STILLS=<folder>` also writes the
    /// last frame there.
    static func fourfold(_ shape: FormVariety.Shape) throws -> Float {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 16384)
        made.tuning[.director] = 0
        made.tuning.silenceSwarm()
        made.tuning[.formation] = Double(Formation.allCases.firstIndex(of: .rings)!)
        made.tuning[.formVariety] = 1
        made.formVariety.pinnedShape = shape
        let commands = try #require(made.makeCommandBuffer())
        for frame in 0..<360 {
            made.encodeStep(features: PopulationsHash.features(frame), dt: 1.0 / 60, on: commands)
        }
        commands.commit()
        commands.waitUntilCompleted()
        let step = try #require(made.lastStep)
        #expect(made.formVariety.runs(step))
        let a = simd_normalize(SIMD3(step.axis.x, step.axis.y, step.axis.z))
        let b = simd_normalize(simd_cross(a, abs(a.x) < 0.9 ? SIMD3(1, 0, 0) : SIMD3(0, 1, 0)))
        let c = simd_cross(a, b)
        var swing = SIMD2<Float>.zero
        var sum: Float = 0
        for p in try made.readPositions() {
            let q = SIMD3(p.x, p.y, p.z)
            let (y, z) = (simd_dot(q, b), simd_dot(q, c))
            let r = (y * y + z * z).squareRoot()
            let angle = 4 * atan2(z, y)
            swing += r * SIMD2(cos(angle), sin(angle))
            sum += r
        }
        if let folder = ProcessInfo.processInfo.environment["VISUALIZER_SHAPE_STILLS"] {
            let target = try made.makeTarget(
                width: FlockClipTests.width, height: FlockClipTests.height)
            let still = try #require(made.makeCommandBuffer())
            made.encodeFrame(
                into: target, features: PopulationsHash.features(360), dt: 1.0 / 60, headroom: 1,
                on: still)
            still.commit()
            still.waitUntilCompleted()
            try FlockClipTests.writePNG(
                try made.pixels(of: target),
                to: URL(fileURLWithPath: folder).appendingPathComponent("rings-\(shape).png"))
        }
        return simd_length(swing) / max(sum, 1e-6)
    }

    /// Rings held as squares swing four times round the axis further than the same rings as
    /// circles. Fails if the drawn shape never reaches the pass or doesn't move the rings.
    @Test func squareRingsHaveCorners() throws {
        let circles = try Self.fourfold(.circles)
        let squares = try Self.fourfold(.squares)
        print("rings' fourfold swing: circles \(circles), squares \(squares)")
        #expect(squares > 1.5 * circles && squares > 0.02, "\(circles) against \(squares)")
    }

    /// A showing whose rings answer each other pushes the mirrored ring the other way, its
    /// delay after a kick's push. Fails if the answer never comes.
    @Test func ringsAnswerEachOther() throws {
        let seed = try #require(
            (1..<200).map { Float($0) / 200 }.first { FormVariety.drawn(seed: $0).answer > 0 })
        var variety = FormVariety()
        variety.step(lever: 1, seed: seed, kick: 1, snare: 0, dt: 1.0 / 60)
        let pushed = variety.hits.map(\.x)
        var answered = variety
        for _ in 0..<40 { answered.step(lever: 1, seed: seed, kick: 0, snare: 0, dt: 1.0 / 60) }
        #expect(pushed.contains { $0 > 0.9 }, "\(pushed)")
        #expect(answered.hits.contains { $0.x < 0 }, "\(answered.hits.map(\.x))")
    }
}
