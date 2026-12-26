import Metal
import Testing

@testable import Analysis
@testable import Visualizer

/// The last pass's tiles, drawn without the orbs' code and Dense Light's where neither acts
/// (ADR 0628).
@Suite(.serialized, .largeStack) struct TiledToneTests {
    /// Fails if a tile is taken for plain where an orb or a dense body's shading reaches a pixel of
    /// it, or if both draws leave one out: the picture is to the bit the whole shader's, with half
    /// the flock held and at a headroom with the accents. Dense Light has to act somewhere in it.
    @Test(arguments: [Float(1), 8]) func theTilesDrawWhatTheWholeShaderDoes(headroom: Float)
        async throws
    {
        try await FlockPipelines.accentsBuilt()
        let made = try HalfSteerTests.flock()
        made.halfSteer.tick = 1.0 / 120
        made.tuning[.brightness] = 1
        try HalfSteerTests.step(made, 0..<120)
        let target = try made.makeTarget(width: 640, height: 360)
        var shaded = 0
        for frame in 120..<126 {
            let commands = try #require(made.makeCommandBuffer())
            let tone = try #require(
                made.encodeScene(
                    width: 640, height: 360, features: DirectorTests.hard(Double(frame) / 120),
                    dt: 1.0 / 120, headroom: headroom, on: commands))
            commands.commit()
            func drawn(byTile: Bool, dense: Bool = true) throws -> [Float] {
                made.tonesByTile = byTile
                var tone = tone
                if !dense { tone.uniforms.dense.x = 0 }
                let commands = try #require(made.makeCommandBuffer())
                made.encodeTone(tone, into: target, on: commands)
                commands.commit()
                commands.waitUntilCompleted()
                #expect(commands.error == nil)
                return try made.pixels(of: target)
            }
            let whole = try drawn(byTile: false)
            #expect(try drawn(byTile: true) == whole, "frame \(frame)")
            let flat = try drawn(byTile: false, dense: false)
            shaded += zip(whole, flat).filter { $0 != $1 }.count
        }
        #expect(shaded > 0)
    }
}
