import TestSupport
import Testing
import simd

@testable import Choreography
@testable import Visualizer

/// What the tile kernels draw for lines placed in pixels (ADR 0251).
@Suite(.serialized, .largeStack) struct TileLineTests {
    /// A slow trail's segment lays down light for the frame's time over the pixels it
    /// crosses: a particle that jumped, on a respawn or a takeover, adds no more than one that
    /// moved as far as a trail goes, and a longer segment isn't a trail.
    @Test func aJumpDepositsNoMoreTrailLightThanTheLongestTrail() throws {
        let harness = try TileHarness(width: 4096, height: 64)
        func light(_ pixels: Float) throws -> Float {
            try harness.run(
                .trails, lines: [(SIMD2(100, 32.2), SIMD2(100 + pixels, 32.2))], dt: 1
            ).total
        }
        let longest = try light(48)
        let jump = try light(2000)
        #expect(longest > 0.01, "\(longest)")
        #expect(jump <= longest * 1.01, "a jump of 2000 px laid \(jump) against \(longest)")
    }

    /// A particle's light is the same at every speed, through the one-pixel threshold, at any
    /// frame rate and wherever in its pixel it is: none lost, none doubled, and the threshold
    /// is a speed, so 60 and 120 fps are alike.
    @Test(arguments: [Float(1.0 / 60), Float(1.0 / 120)])
    func aParticlesLightIsContinuousThroughTheOnePixelThreshold(dt: Float) throws {
        let harness = try TileHarness(width: 256, height: 64)
        for speed in stride(from: Float(10), through: 400, by: 10) {
            let length = speed * dt
            for phase in 0..<6 {
                let from = SIMD2<Float>(20.1 + Float(phase) * 31.37, 20.3 + Float(phase) * 0.61)
                let light = try harness.run(
                    .particles, lines: [(from, from + SIMD2(length, length * 0.3))], dt: dt
                ).total
                #expect(abs(light - 1) < 0.03, "\(speed) px/s at \(dt) s, phase \(phase): \(light)")
            }
        }
    }

    /// A view whose clip w is the depth, so a point behind the eye has a negative w.
    static let perspective = simd_float4x4(
        columns: (
            SIMD4(1, 0, 0, 0), SIMD4(0, 1, 0, 0), SIMD4(0, 0, 1, 1), SIMD4(0, 0, 0, 0)
        ))

    /// A streak with one end behind the eye is drawn to where it leaves the view, in the tiles
    /// and as lines alike, not skipped by one of them.
    @Test func aStreakWithOneEndBehindTheEyeIsDrawnByBothPaths() throws {
        let harness = try TileHarness(width: 256, height: 64)
        let streak = [(from: SIMD4<Float>(0.3, 0.1, -2, 0.5), to: SIMD4<Float>(0.3, 0.1, 2, 0.5))]
        let tiled = try harness.run(
            .particles, world: streak, dt: 1.0 / 60, viewProjection: Self.perspective)
        let drawn = try harness.drawn(
            world: streak, dt: 1.0 / 60, viewProjection: Self.perspective)
        func lit(_ pixels: [Float]) -> Int {
            (0..<256 * 64).filter { pixels[4 * $0] > 0 }.count
        }
        #expect(lit(drawn.pixels) > 0, "the hardware drew nothing")
        #expect(lit(tiled.pixels) > 0, "the tiles drew nothing")
        #expect(
            abs(tiled.total - drawn.total) < 0.1 * drawn.total,
            "\(tiled.total) against \(drawn.total)")
    }

    /// A streak whose head sits right near the near plane is still shortened to `largestSprite`
    /// pixels on screen, not stretched across hundreds of pixels by world-space interpolation.
    @Test func aNearPlaneStreakStillStaysWithinLargestSpritePixels() throws {
        let harness = try TileHarness(width: 1024, height: 64)
        // Head at z = 0.06 (just past nearW = 0.05), tail at z = 2.0: huge perspective span.
        let streak = [
            (from: SIMD4<Float>(-0.5, 0.0, 2.0, 0.5), to: SIMD4<Float>(0.02, 0.0, 0.06, 0.5))
        ]
        let tiled = try harness.run(
            .particles, world: streak, dt: 1.0 / 60, viewProjection: Self.perspective)
        let lit = Self.lit(tiled.pixels, width: 1024, height: 64)
        #expect(!lit.isEmpty, "the streak drew nothing")
        #expect(lit.count <= 52, "near-plane streak lit \(lit.count) pixels, past largestSprite")
    }

    static func lit(_ pixels: [Float], width: Int, height: Int) -> Set<Int> {
        Set((0..<width * height).filter { pixels[4 * $0] > 0 })
    }

    /// A line crossing tile borders lights one pixel for each pixel center it passes along its
    /// longer axis, none twice, none missed, at one count's share of its light, in scenes
    /// no multiple of the tile's side; the hardware's lines light the same but for a pixel
    /// or two at the ends, and where its own rasterizer drops one.
    @Test(arguments: [(100, 70), (33, 65), (64, 64)])
    func aLineCrossingTileBordersIsTheSameInBothPaths(width: Int, height: Int) throws {
        let harness = try TileHarness(width: width, height: height)
        // None longer than a streak is drawn, 48 pixels.
        let lines: [(SIMD2<Float>, SIMD2<Float>)] = [
            (SIMD2(2.3, 5.4), SIMD2(44.6, 5.7)),
            (SIMD2(6.2, 3.1), SIMD2(6.6, 48.3)),
            (SIMD2(1.3, 2.2), SIMD2(33.6, 34.7)),
            (SIMD2(45.7, 3.4), SIMD2(20.4, 40.3)),
            (SIMD2(28.4, 28.3), SIMD2(32.6, 32.55)),
        ]
        for (from, to) in lines {
            let tiled = try harness.run(.particles, lines: [(from, to)], dt: 1.0 / 60)
            let drawn = try harness.drawn(lines: [(from, to)], dt: 1.0 / 60)
            // The pixels the line's centers pass, worked out here.
            let across = abs(to.x - from.x) >= abs(to.y - from.y)
            let (major0, major1) = across ? (from.x, to.x) : (from.y, to.y)
            let (minor0, minor1) = across ? (from.y, to.y) : (from.x, to.x)
            let first = Int((min(major0, major1) - 0.5).rounded(.up))
            let last = Int((max(major0, major1) - 0.5).rounded(.up)) - 1
            var want = Set<Int>()
            for step in first...last {
                let along = (Float(step) + 0.5 - major0) / (major1 - major0)
                let minor = Int((minor0 + along * (minor1 - minor0)).rounded(.down))
                let (x, y) = across ? (step, minor) : (minor, step)
                if x >= 0, x < width, y >= 0, y < height { want.insert(y * width + x) }
            }
            // In a tile it runs straight from the first of them to the last, so one between may lie
            // a row off (ADR 0595), but there is one a step.
            let got = Self.lit(tiled.pixels, width: width, height: height)
            func step(_ pixel: Int) -> Int { across ? pixel % width : pixel / width }
            let rows = across ? width : 1
            #expect(got.map(step).sorted() == want.map(step).sorted(), "\(from) to \(to)")
            #expect(
                got.allSatisfy { at in [0, -rows, rows].contains { want.contains(at + $0) } },
                "\(width)x\(height) \(from) to \(to): a pixel over a row off")
            for pixel in got {
                #expect(
                    abs(tiled.pixels[4 * pixel] - 1 / Float(last - first + 1)) < 0.001,
                    "\(width)x\(height) \(from) to \(to): pixel \(pixel)")
            }
            let hardware = Self.lit(drawn.pixels, width: width, height: height)
            #expect(
                hardware.symmetricDifference(got).count <= 4,
                "\(width)x\(height) \(from) to \(to): \(hardware.symmetricDifference(got).count) pixels differ from the hardware's"
            )
        }
    }

    /// A tight clump of particles, each one pixel, adds up the same in both paths in every
    /// pixel: thousands of lines in one tile's list, each of some 20 counts there, rounded up or
    /// down by chance (ADR 0590).
    @Test func aTightClumpIsTheSameInBothPaths() throws {
        let harness = try TileHarness(width: 100, height: 70)
        let lines = (0..<3000).map { index -> (SIMD2<Float>, SIMD2<Float>) in
            let at = SIMD2<Float>(
                30 + Float(index % 7) + Float(index % 13) * 0.07,
                30 + Float(index % 5) + Float(index % 11) * 0.09)
            return (at, at + SIMD2(0.01, 0.0))
        }
        let tiled = try harness.run(.particles, lines: lines, dt: 1.0 / 60, entries: 16_384)
        let drawn = try harness.drawn(lines: lines, dt: 1.0 / 60)
        #expect(abs(tiled.total - 3000) < 3, "\(tiled.total)")
        for pixel in 0..<100 * 70 {
            let want = drawn.pixels[4 * pixel]
            #expect(
                abs(tiled.pixels[4 * pixel] - want) <= 0.02 * max(want, 1),
                "pixel \(pixel % 100),\(pixel / 100): \(tiled.pixels[4 * pixel]) against \(want)")
        }
    }

    /// The trailing share, a run of identities from a start that wraps past the last, lays
    /// down to the bit what its lines lay down alone: the trails' bin packs the share's lines
    /// and the list takes only those, runs of them in one tile among lines that don't trail.
    @Test func theTrailingShareLaysDownWhatItsLinesDoAlone() throws {
        let harness = try TileHarness(width: 100, height: 70)
        let lines = (0..<600).map { index -> (SIMD2<Float>, SIMD2<Float>) in
            let at = SIMD2<Float>(
                5 + Float(index / 40 * 6 % 90) + Float(index % 7) * 0.4,
                5 + Float(index / 40 * 4 % 60) + Float(index % 5) * 0.3)
            return (at, at + SIMD2(1.5, 0.5))
        }
        let share = try harness.run(.trails, lines: lines, dt: 1.0 / 60, share: SIMD2(450, 300))
        let trailing = lines.enumerated().filter { $0.offset >= 450 || $0.offset < 150 }
        let alone = try harness.run(.trails, lines: trailing.map(\.element), dt: 1.0 / 60)
        #expect(alone.total > 0)
        let differ = zip(share.pixels, alone.pixels).filter { $0.bitPattern != $1.bitPattern }
        #expect(differ.isEmpty, "\(differ.count) values differ")
    }

    /// A faint trail count fades as an exponential, not a count a frame: 40 counts, faded by
    /// 0.98 a frame for 100 frames, hold about 40 * 0.98^100 = 5.3, where truncating leaves none.
    @Test func aFaintTrailFadesExponentially() throws {
        let harness = try TileHarness(width: 64, height: 64)
        let mean = try harness.fadedTrails(from: 40, by: 0.98, frames: 100)
        #expect(abs(mean - 5.3) < 0.5, "\(mean)")
    }
}
