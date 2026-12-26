import Metal
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The sprites drawn in tiles, as capsules, where the tiles draw (ADR 0251).
@Suite(.serialized, .largeStack) struct TiledSpriteTests {
    /// A 20,000-particle flock in the takeover, eased in to its whole weight, so every
    /// particle is a sprite, and its renderer and target.
    static func takeover(sprites: Bool = false) throws -> (FlockRenderer, MTLTexture) {
        let renderer = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: 20_000)
        renderer.tuning[.director] = 0
        renderer.tuning[.trails] = 0
        renderer.tuning[.formation] = Double(Formation.allCases.firstIndex(of: .takeover)!)
        if sprites {
            renderer.tuning[.streaks] = Double(StreakMode.allCases.firstIndex(of: .sprites)!)
        }
        let target = try renderer.makeTarget(width: 480, height: 270)
        let commands = try #require(renderer.makeCommandBuffer())
        for _ in 0..<120 {
            renderer.encodeFrame(
                into: target, features: FlockRendererTests.loud, dt: 1.0 / 60, headroom: 1,
                on: commands)
        }
        commands.commit()
        commands.waitUntilCompleted()
        return (renderer, target)
    }

    /// The frame drawn again with no step, in tiles or by the hardware, and its passes.
    static func still(_ renderer: FlockRenderer, into target: MTLTexture, tiles: Bool) throws
        -> (pixels: [Float], passes: Set<String>)
    {
        renderer.rasterizes = tiles
        renderer.passTimes = PassTimes()
        let commands = try #require(renderer.makeCommandBuffer())
        renderer.encodeFrame(
            into: target, features: FlockRendererTests.loud, dt: 0, headroom: 1, on: commands)
        commands.commit()
        commands.waitUntilCompleted()
        let passes = Set(try #require(renderer.passTimes).drain().keys)
        renderer.passTimes = nil
        return (try renderer.pixels(of: target), passes)
    }

    /// In a whole takeover, and in Sprites mode, the tiles draw every sprite, with no pass of
    /// the hardware's, and light what its quads do but for the rounding of their sums: each
    /// pixel within 2.5% of the brighter of the hardware's and a twentieth of the frame's
    /// brightest, the frame's light within 0.1%.
    @Test(arguments: [false, true]) func theTilesDrawTheSpritesTheHardwareDoes(sprites: Bool)
        throws
    {
        let (renderer, target) = try Self.takeover(sprites: sprites)
        #expect(try #require(renderer.lastStep?.axis.w) > 0.999)
        let drawn = try Self.still(renderer, into: target, tiles: false)
        let tiled = try Self.still(renderer, into: target, tiles: true)
        #expect(drawn.passes.contains("sprites"), "\(drawn.passes.sorted())")
        #expect(!tiled.passes.contains("sprites"), "\(tiled.passes.sorted())")
        #expect(tiled.passes.contains("particles raster"), "\(tiled.passes.sorted())")
        var brightest: Float = 0
        var light: (drawn: Double, tiled: Double) = (0, 0)
        for at in drawn.pixels.indices where at % 4 != 3 {
            brightest = max(brightest, drawn.pixels[at])
            light.drawn += Double(drawn.pixels[at])
            light.tiled += Double(tiled.pixels[at])
        }
        #expect(brightest > 0)
        let worst =
            drawn.pixels.indices.filter { $0 % 4 != 3 }.map {
                abs(tiled.pixels[$0] - drawn.pixels[$0]) / max(drawn.pixels[$0], brightest * 0.05)
            }.max() ?? 0
        #expect(worst < 0.025, "worst pixel \(worst) of the brighter of it and the frame's")
        #expect(abs(light.tiled / light.drawn - 1) < 0.001, "\(light)")
    }

    /// The takeover's sprite radius, in pixels.
    static let radius: Float = 2.2

    /// 4,096 sprites on one spot astride four tiles: the hardware's half-float blend stops
    /// adding once a pixel's light is past 2,048 times a sprite's share of it, so the tiles'
    /// fixed-point counts are the reference there. They hold 4,096 times one sprite's light in
    /// every pixel but for the rounding of a half; the quads fall short of them.
    @Test func aPileOfSpritesKeepsEveryOnesLight() throws {
        let harness = try TileHarness(width: 64, height: 64)
        let count = 4096
        let spot = SIMD2<Float>(31.6, 32.3)
        func pile(_ count: Int) -> [(from: SIMD2<Float>, to: SIMD2<Float>)] {
            Array(repeating: (spot, spot), count: count)
        }
        let one = try harness.run(.particles, lines: pile(1), dt: 1, sprite: Self.radius)
        let tiled = try harness.run(
            .particles, lines: pile(count), dt: 1, entries: 4 * count, sprite: Self.radius)
        let drawn = try harness.drawn(lines: pile(count), dt: 1, sprite: Self.radius)
        let n = Float(count)
        var lit = 0
        for at in one.pixels.indices where at % 4 != 3 {
            let wanted = n * one.pixels[at]
            if wanted > 0 { lit += 1 }
            #expect(
                abs(tiled.pixels[at] - wanted) <= wanted / 1024 + n / FlockRenderer.rasterScale,
                "pixel \(at / 4) channel \(at % 4): \(tiled.pixels[at]) against \(wanted)")
        }
        #expect(lit >= 3 * 12, "\(lit) channels lit")
        func brightest(_ pixels: [Float]) -> Float {
            pixels.indices.filter { $0 % 4 != 3 }.map { pixels[$0] }.max() ?? 0
        }
        let peak = (tiled: brightest(tiled.pixels), drawn: brightest(drawn.pixels))
        #expect(peak.drawn < peak.tiled * 0.8, "\(peak)")
        #expect(drawn.total < tiled.total, "\(drawn.total) against \(tiled.total)")
    }

    /// A big flock's sprites, each spread by the tile's one kernel, light what the quads do,
    /// a seventh of it at most on other pixels: still and streaking, at places all over a pixel and across tiles'
    /// borders. Fails if a spot loses light at a border, lands off its place or takes another
    /// shape.
    @Test(arguments: [0, 1.5, 6, 40] as [Float]) func aSpotIsTheSpriteTheHardwareDraws(
        _ streak: Float
    ) throws {
        let harness = try TileHarness(width: 256, height: 256)
        let lines = (0..<100).map { index -> (from: SIMD2<Float>, to: SIMD2<Float>) in
            let at = SIMD2(Float(index % 10), Float(index / 10)) * 24.37 + 15
            let way = 0.7 * Float(index)
            let along = 0.5 * streak * SIMD2(cos(way), sin(way))
            return (at - along, at + along)
        }
        let drawn = try harness.drawn(lines: lines, dt: 1, sprite: Self.radius)
        let spots = try harness.run(
            .particles, lines: lines, dt: 1, sprite: Self.radius, spots: true)
        var (apart, whole) = (Float(0), Float(0))
        for at in drawn.pixels.indices where at % 4 == 0 {
            apart += abs(spots.pixels[at] - drawn.pixels[at])
            whole += drawn.pixels[at]
        }
        print("spots of \(streak) px: apart \(apart / whole), light \(spots.total / drawn.total)")
        #expect(abs(spots.total / drawn.total - 1) < 0.02)
        #expect(apart / whole < 0.17)
    }

    /// Spots hold each one's light, and a hit's share of it in the alpha, in tiles that add them
    /// up 16 bits a channel and in those too full for it: a pile is so many times one, within a
    /// fiftieth of its brightest pixel. Fails if a tile is drawn by neither kernel or by both, or if
    /// a count runs over into the channel packed beside it.
    @Test(arguments: [1, 400, LineTiles.mostPacked, LineTiles.mostPacked + 1])
    func aPileOfSpotsKeepsEveryOnesLight(count: Int) throws {
        let harness = try TileHarness(width: 96, height: 64, accents: true)
        let streaks: [(from: SIMD2<Float>, to: SIMD2<Float>)] = [
            (SIMD2(20.3, 10.6), SIMD2(44.4, 14.2)), (SIMD2(80.2, 40.4), SIMD2(80.2, 40.4)),
        ]
        let one = try harness.drawn(lines: streaks, dt: 1, sprite: Self.radius)
        let pile = try harness.run(
            .particles, lines: streaks.flatMap { Array(repeating: $0, count: count) }, dt: 1,
            entries: 8 * count, sprite: Self.radius, accents: true, spots: true)
        let share = Float(Tune.hitLight.defaultValue) / (1 + Float(Tune.hitLight.defaultValue))
        let brightest = pile.pixels.max() ?? 0
        for pixel in 0..<96 * 64 {
            let (light, alpha) = (pile.pixels[4 * pixel], pile.pixels[4 * pixel + 3])
            #expect(
                abs(alpha - share * light) <= 0.02 * brightest,
                "pixel \(pixel): \(alpha) for \(light), brightest \(brightest)")
        }
        let total = pile.total / (Float(count) * one.total)
        #expect(abs(total - 1) < 0.02, "\(total) of the light")
    }

    /// A long streak takes few places in the tiles' list: two columns a step, and none in a tile
    /// it passes by. Fails if a spot is listed for each eight pixels, as a capsule is.
    @Test func aLongStreakIsListedForSixteenPixelsAtATime() throws {
        let harness = try TileHarness(width: 256, height: 256)
        let lines = (0..<100).map { index -> (from: SIMD2<Float>, to: SIMD2<Float>) in
            let at = SIMD2(Float(index % 10), Float(index / 10)) * 20.37 + 36
            let way = 0.7 * Float(index)
            let along = 20 * SIMD2(cos(way), sin(way))
            return (at - along, at + along)
        }
        var (old, new) = (0, 0)
        _ = try harness.run(.particles, lines: lines, dt: 1, sprite: Self.radius) { old = $0 }
        _ = try harness.run(
            .particles, lines: lines, dt: 1, sprite: Self.radius, spots: true
        ) { new = $0 }
        #expect(Double(new) < 0.6 * Double(old), "\(new) against \(old)")
    }

    /// 4,096 streaks on one track across a tile's width, each listed there in chunks of
    /// `LineTiles.spriteChunk` steps, which the tile's threads take apart: one astride two
    /// tiles, and one inside a tile, which the bin and the list count by runs. Every pixel
    /// holds 4,096 times one streak's light, no chunk drawn twice or missed.
    @Test(arguments: [false, true]) func aPileOfLongStreaksInChunksKeepsEveryOnesLight(
        inOneTile: Bool
    ) throws {
        let harness = try TileHarness(width: 64, height: 64)
        let count = 4096
        let streak =
            inOneTile
            ? (from: SIMD2<Float>(4.3, 40.6), to: SIMD2<Float>(27.4, 42.2))
            : (from: SIMD2<Float>(2.3, 10.6), to: SIMD2<Float>(30.4, 12.2))
        let one = try harness.run(.particles, lines: [streak], dt: 1, sprite: Self.radius)
        let tiled = try harness.run(
            .particles, lines: Array(repeating: streak, count: count), dt: 1, entries: 6 * count,
            sprite: Self.radius)
        let n = Float(count)
        var lit = 0
        for at in one.pixels.indices where at % 4 != 3 {
            let wanted = n * one.pixels[at]
            if wanted > 0 { lit += 1 }
            #expect(
                abs(tiled.pixels[at] - wanted) <= wanted / 1024 + n / FlockRenderer.rasterScale,
                "pixel \(at / 4) channel \(at % 4): \(tiled.pixels[at]) against \(wanted)")
        }
        #expect(lit >= 3 * 24 * 4, "\(lit) channels lit")
    }

    /// A streak past the longest a sprite draws is cut to it from its head, in the tiles as by
    /// the hardware, along each axis and at a slant, across tiles.
    @Test func aStreakAtTheLengthCapIsCutAsTheQuadsCutIt() throws {
        let harness = try TileHarness(width: 256, height: 128)
        let streaks: [(from: SIMD2<Float>, to: SIMD2<Float>)] = [
            (SIMD2(10.3, 20.6), SIMD2(130.2, 22.1)),
            (SIMD2(200.7, 10.4), SIMD2(190.1, 120.3)),
            (SIMD2(60.5, 120.2), SIMD2(150.4, 40.7)),
            (SIMD2(250.1, 70.9), SIMD2(170.6, 60.2)),
        ]
        let tiled = try harness.run(.particles, lines: streaks, dt: 1, sprite: Self.radius)
        let drawn = try harness.drawn(lines: streaks, dt: 1, sprite: Self.radius)
        let brightest = drawn.pixels.max() ?? 0
        #expect(brightest > 0)
        let worst =
            drawn.pixels.indices.filter { $0 % 4 != 3 }.map {
                abs(tiled.pixels[$0] - drawn.pixels[$0]) / max(drawn.pixels[$0], brightest * 0.05)
            }.max() ?? 0
        #expect(worst < 0.02, "worst pixel \(worst) of the brighter of it and the frame's")
        #expect(abs(tiled.total / drawn.total - 1) < 0.001, "\(tiled.total) against \(drawn.total)")
    }

    /// Both paths, lines and sprites, carry a hit's light into the scene's alpha alike: with
    /// every particle struck as hard as a hit goes, each pixel's alpha is the hit's share of
    /// its light, 3 of 4 at a hit's light of 3, in the tiles as by the hardware.
    @Test(arguments: [nil, Self.radius]) func bothPathsCarryAHitsLightInTheAlpha(sprite: Float?)
        throws
    {
        let harness = try TileHarness(width: 256, height: 128, accents: true)
        let streaks: [(from: SIMD2<Float>, to: SIMD2<Float>)] = [
            (SIMD2(10.3, 20.6), SIMD2(60.2, 22.1)), (SIMD2(200.7, 10.4), SIMD2(190.1, 70.3)),
            (SIMD2(60.5, 120.2), SIMD2(110.4, 40.7)), (SIMD2(80.2, 60.4), SIMD2(80.2, 60.4)),
            (SIMD2(30.5, 30.5), SIMD2(60.5, 30.5)),
        ]
        let share = Float(Tune.hitLight.defaultValue) / (1 + Float(Tune.hitLight.defaultValue))
        let tiled = try harness.run(
            .particles, lines: streaks, dt: 1, sprite: sprite, accents: true)
        let drawn = try harness.drawn(lines: streaks, dt: 1, sprite: sprite, accents: true)
        var accent: (tiled: Float, drawn: Float) = (0, 0)
        for pixel in 0..<256 * 128 {
            // The harness clears the hardware's target to an alpha of 1, the scene to 0.
            for (pixels, cleared, name) in [
                (tiled.pixels, 0, "tiles"), (drawn.pixels, 1, "hardware"),
            ] {
                let light = pixels[4 * pixel]
                let alpha = pixels[4 * pixel + 3] - Float(cleared)
                #expect(
                    abs(alpha - share * light) <= 0.01 * light + 1e-3,
                    "\(name) pixel \(pixel): \(alpha) for \(light)")
            }
            accent.tiled += tiled.pixels[4 * pixel + 3]
            accent.drawn += drawn.pixels[4 * pixel + 3] - 1
        }
        #expect(accent.drawn > 0)
        // The hardware's alpha past 1 is rounded to a half's step there, so only the tiles'
        // sum is held close.
        #expect(abs(accent.tiled / (share * tiled.total) - 1) < 0.01, "\(accent)")
    }

    /// Without the HDR accents' code the tiles' raster keeps the three planes of threadgroup
    /// memory it had before them, and the accents' pipeline alone a fourth; and the struck
    /// lines and sprites leave the scene's alpha at 1, as before the accents.
    @Test(arguments: [nil, Self.radius]) func withoutTheAccentsTheTilesAreAsBefore(
        sprite: Float?
    ) async throws {
        let pipelines = try FlockPipelines.forDevice(FlockRenderer.systemDevice())
        let tiles = try #require(pipelines.particleTiles)
        let accented = try #require(await pipelines.accents.built()?.tiles)
        let plane = LineTiles.tileSide * LineTiles.tileSide * MemoryLayout<UInt32>.size
        #expect(tiles.raster.staticThreadgroupMemoryLength == 3 * plane)
        #expect(accented.raster.staticThreadgroupMemoryLength == 4 * plane)
        let harness = try TileHarness(width: 256, height: 128)
        let streaks: [(from: SIMD2<Float>, to: SIMD2<Float>)] = [
            (SIMD2(10.3, 20.6), SIMD2(60.2, 22.1)), (SIMD2(80.2, 60.4), SIMD2(80.2, 60.4)),
        ]
        let tiled = try harness.run(.particles, lines: streaks, dt: 1, sprite: sprite)
        let alphas = Set(stride(from: 3, to: tiled.pixels.count, by: 4).map { tiled.pixels[$0] })
        #expect(alphas == [1], "\(alphas)")
    }
}
