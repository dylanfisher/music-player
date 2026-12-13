import Foundation
import Metal
import TestSupport
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The whole picture's sway (ADR 0253).
@Suite(.serialized, .largeStack) struct SwayTests {
    /// The sway over `seconds` at 60 frames a second, for a track of `calm` with Sway at
    /// `sway`, each frame's.
    static func sways(calm: Float, sway: Double, seconds: Float = 240) -> [SIMD4<Float>] {
        var ambience = Ambience(seed: 7)
        var base = TuningValues()
        base[.sway] = sway
        return (0..<Int(seconds * 60)).map { _ in
            ambience.step(dt: 1.0 / 60, calm: calm, topSpeed: 0.1, lit: 0.5, base: base).sway
        }
    }

    /// Calm music sways farther and slower than hard music, and Sway at 0 holds the picture.
    @Test func calmSwaysFartherAndSlowerAndZeroTurnsItOff() {
        func reach(_ sways: [SIMD4<Float>]) -> Float { sways.map { abs($0.z) }.max() ?? 0 }
        func turns(_ sways: [SIMD4<Float>]) -> Int {
            zip(sways, sways.dropFirst()).filter { ($0.z < 0) != ($1.z < 0) && $1.z != 0 }.count
        }
        let calm = Self.sways(calm: 1, sway: 1)
        let hard = Self.sways(calm: 0, sway: 1)
        #expect(reach(calm) > 2 * reach(hard), "turned \(reach(calm)) calm, \(reach(hard)) hard")
        #expect(turns(calm) < turns(hard), "\(turns(calm)) turns calm, \(turns(hard)) hard")
        #expect(Self.sways(calm: 1, sway: 0).allSatisfy { $0 == .zero })
    }

    /// The last pass shows the frame drawn, trails and all, turned, moved and zoomed in by the
    /// sway, each pixel read from one pixel of it and none from past its edge.
    @Test func aSwayedFrameIsTheFrameDrawnMoved() throws {
        let renderer = try LightCeilingTests.trailing(count: 300_000)
        let (width, height) = (320, 180)
        let target = try renderer.makeTarget(width: width, height: height)
        _ = try LightCeilingTests.run(renderer, into: target, seconds: 2)
        func drawn(_ sway: SIMD4<Float>) throws -> [Float] {
            renderer.ambience.sway = sway
            let commands = try #require(renderer.makeCommandBuffer())
            // A step of zero draws the same flock and trails again.
            renderer.encodeFrame(
                into: target, features: FlockRendererTests.quiet, dt: 0, headroom: 1,
                on: commands)
            commands.commit()
            commands.waitUntilCompleted()
            return try renderer.pixels(of: target)
        }
        let still = try drawn(.zero)
        let sway = SIMD4<Float>(0.02, -0.015, 0.02, 0.01)
        let swayed = try drawn(sway)
        let u = FlockRenderer.swayUniform(sway, width: width, height: height)
        let center = SIMD2(Float(width), Float(height)) / 2
        var lit = 0
        var wrong = 0
        for y in 0..<height {
            for x in 0..<width {
                let offset = SIMD2(Float(x) + 0.5, Float(y) + 0.5) - center
                let from =
                    center + SIMD2(u.x * offset.x - u.y * offset.y, u.y * offset.x + u.x * offset.y)
                    + SIMD2(u.z, u.w)
                #expect(
                    from.x >= 0 && from.y >= 0 && from.x <= Float(width)
                        && from.y <= Float(height), "pixel \(x), \(y) reads past the edge")
                let (sx, sy) = (Int(from.x), Int(from.y))
                let shown = 4 * (y * width + x)
                let read = 4 * (sy * width + sx)
                if still[read] > 0.01 { lit += 1 }
                if abs(swayed[shown] - still[read]) > 1e-3 { wrong += 1 }
            }
        }
        #expect(lit > width * height / 20, "\(lit) lit pixels")
        // Rounding at a pixel's edge may pick its neighbor.
        #expect(wrong < width * height / 200, "\(wrong) pixels not read from the frame drawn")
    }
}
