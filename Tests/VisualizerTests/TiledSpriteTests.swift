import Metal
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The sprites drawn in tiles, as capsules, where the tiles draw (ADR 0251).
@Suite(.serialized) struct TiledSpriteTests {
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
    /// pixel within 2% of the brighter of the hardware's and a twentieth of the frame's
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
        #expect(worst < 0.02, "worst pixel \(worst) of the brighter of it and the frame's")
        #expect(abs(light.tiled / light.drawn - 1) < 0.001, "\(light)")
    }
}
