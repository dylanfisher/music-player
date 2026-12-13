import Foundation
import Metal
import TestSupport
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// A particle at rest is one crisp pixel (ADR 0251): it lights the pixel it is in and no
/// other, the scene maps 1:1 to the target with the cap off, and the count changes only each
/// particle's light, not the frame's.
@Suite(.serialized, .largeStack) struct OnePixelTests {
    struct Lit {
        /// The pixels particles are in, those lit, and those lit that no particle is in.
        var heads: Int
        var lit: Int
        var strays: Int
        /// The frame's mean light.
        var meanLight: Float
    }

    /// `count` particles held all but still, drawn into a `width` by `height` target with the
    /// cap off, against where each one is. The frame drawn steps a hundredth of a frame, so
    /// none moves a pixel even on a 6K screen, where the slowest the panel allows moves one; `rasterizes` false takes the drawn lines Intel GPUs
    /// get.
    static func rest(
        count: Int, width: Int, height: Int, rasterizes: Bool = true, dt: Float = 1.0 / 6000
    ) throws -> Lit {
        let renderer = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: count)
        renderer.rasterizes = renderer.rasterizes && rasterizes
        renderer.tuning[.director] = 0
        renderer.tuning.silenceSwarm()
        renderer.tuning[.sceneCap] = 0
        renderer.tuning[.trails] = 0
        renderer.tuning[.topSpeed] = 0.02
        renderer.tuning[.lowestSpeed] = 0.018
        let target = try renderer.makeTarget(width: width, height: height)
        let commands = try #require(renderer.makeCommandBuffer())
        for _ in 0..<30 {
            renderer.encodeStep(features: FlockRendererTests.quiet, dt: 1.0 / 60, on: commands)
        }
        renderer.encodeFrame(
            into: target, features: FlockRendererTests.quiet, dt: dt, headroom: 1,
            on: commands)
        commands.commit()
        commands.waitUntilCompleted()
        #expect(renderer.sceneSize?.width == width && renderer.sceneSize?.height == height)
        let pixels = try renderer.pixels(of: target)
        let viewProjection = try #require(renderer.lastStep).viewProjection
        var heads = Set<Int>()
        for position in try renderer.readPositions() {
            let clip = viewProjection * SIMD4(position.x, position.y, position.z, 1)
            guard clip.w > 0 else { continue }
            let x = Int(((clip.x / clip.w + 1) * Float(width) / 2).rounded(.down))
            let up = Int(((clip.y / clip.w + 1) * Float(height) / 2).rounded(.down))
            guard x >= 0, x < width, up >= 0, up < height else { continue }
            heads.insert((height - 1 - up) * width + x)
        }
        var lit = 0
        var strays = 0
        var light: Float = 0
        for pixel in 0..<width * height {
            let sum = pixels[4 * pixel] + pixels[4 * pixel + 1] + pixels[4 * pixel + 2]
            light += sum
            guard sum > 0 else { continue }
            lit += 1
            if !heads.contains(pixel) { strays += 1 }
        }
        return Lit(
            heads: heads.count, lit: lit, strays: strays,
            meanLight: light / Float(width * height))
    }

    /// Every lit pixel holds a particle, and nearly every particle's pixel is lit: the few
    /// left are where float rounding puts a head on a pixel's edge.
    @Test(arguments: [true, false]) func aParticleAtRestLightsExactlyItsPixel(rasterizes: Bool)
        throws
    {
        let lit = try Self.rest(count: 4096, width: 1280, height: 720, rasterizes: rasterizes)
        #expect(lit.lit <= 4096)
        Self.expectCrisp(lit)
    }

    /// The lines drawn in tiles light the pixels, and add the light, that the hardware's lines
    /// do, for a flock whose lines run from one pixel to tens.
    @Test func theTiledLinesDrawWhatTheDrawnLinesDo() throws {
        func frame(rasterizes: Bool) throws -> (lit: Int, light: Float) {
            let renderer = try FlockRenderer(
                device: FlockRenderer.systemDevice(), particleCount: 20_000)
            renderer.rasterizes = rasterizes
            renderer.tuning[.director] = 0
            renderer.tuning.silenceSwarm()
            renderer.tuning[.trails] = 0
            let target = try renderer.makeTarget(width: 1280, height: 720)
            let commands = try #require(renderer.makeCommandBuffer())
            for _ in 0..<20 {
                renderer.encodeFrame(
                    into: target, features: FlockRendererTests.loud, dt: 1.0 / 60, headroom: 1,
                    on: commands)
            }
            commands.commit()
            commands.waitUntilCompleted()
            let pixels = try renderer.pixels(of: target)
            var lit = 0
            var light: Float = 0
            for pixel in 0..<1280 * 720 {
                let sum = pixels[4 * pixel] + pixels[4 * pixel + 1] + pixels[4 * pixel + 2]
                light += sum
                if sum > 0 { lit += 1 }
            }
            return (lit, light)
        }
        let tiled = try frame(rasterizes: true)
        let drawn = try frame(rasterizes: false)
        #expect(drawn.lit > 20_000, "\(drawn)")
        // The hardware lights the pixel a line leaves its diamond in, the tiles those whose
        // centers it passes, so it lights a few more at the ends of short lines.
        #expect(abs(Float(tiled.lit) / Float(drawn.lit) - 1) < 0.03, "\(tiled) against \(drawn)")
        #expect(abs(tiled.light / drawn.light - 1) < 0.03, "\(tiled) against \(drawn)")
    }

    /// A particle whose streak is a pixel or a little more, as the slowest are on a 5K or 6K
    /// screen, is still one pixel at its whole light, not two at half.
    @Test(arguments: [true, false]) func aStreakUnderAPixelAndAHalfIsOnePixel(rasterizes: Bool)
        throws
    {
        let lit = try Self.rest(
            count: 4096, width: 1280, height: 720, rasterizes: rasterizes, dt: 0.02)
        Self.expectCrisp(lit)
    }

    static func expectCrisp(_ lit: Lit) {
        #expect(Float(lit.strays) <= 0.005 * Float(lit.lit), "\(lit)")
        #expect(Float(lit.lit) >= 0.99 * Float(lit.heads), "\(lit)")
    }

    /// The owner's counts at the scene sizes the cap off gives, each still one pixel a particle,
    /// with the frame's mean light. Slow, so run on its own with VISUALIZER_ONE_PIXEL set.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_ONE_PIXEL"] != nil))
    func everyCountAndSizeIsOnePixelAParticle() throws {
        for (width, height) in [(1920, 1080), (5120, 2880), (6016, 3384)] {
            for count in [150_000, 1_000_000, 2_000_000, 4_000_000, 5_000_000] {
                let lit = try Self.rest(count: count, width: width, height: height)
                Self.expectCrisp(lit)
                print("one pixel \(count) \(width)x\(height): \(lit)")
            }
        }
    }
}
