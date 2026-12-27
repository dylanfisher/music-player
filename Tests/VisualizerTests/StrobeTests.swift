import Foundation
import Metal
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The strobe in dense light (ADR 0252): a dense, bright, near-still clump, drawn frame after
/// frame, and how much the light of its bright blocks jumps from one frame to the next beyond
/// what a steady motion moves it.
@Suite(.serialized, .largeStack) struct StrobeTests {
    static let fps: Float = 120
    static let block = 16

    /// A renderer of `count` particles, its flock slowed to near still with the director off.
    static func clump(count: Int) throws -> FlockRenderer {
        let renderer = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: count)
        renderer.tuning[.director] = 0
        renderer.tuning.silenceSwarm()
        renderer.tuning[.topSpeed] = 0.06
        renderer.tuning[.lowestSpeed] = 0.04
        renderer.tuning[.whiteCeiling] = 1
        return renderer
    }

    /// Each frame's light in each `block` square of `width` by `height` RGBA `pixels`, the
    /// brightest channel summed.
    static func blocks(_ pixels: [Float], width: Int, height: Int) -> [Float] {
        let across = width / block
        var sums = [Float](repeating: 0, count: across * (height / block))
        for y in 0..<(height / block * block) {
            for x in 0..<(across * block) {
                let index = 4 * (y * width + x)
                sums[(y / block) * across + x / block] += max(
                    pixels[index], pixels[index + 1], pixels[index + 2])
            }
        }
        return sums
    }

    /// The strobe of `frames` of blocks: over the blocks bright in the mean, the mean of each
    /// frame's light off the line through its neighbors, against the block's mean light.
    static func strobe(_ frames: [[Float]]) -> Float {
        let count = frames[0].count
        var mean = [Float](repeating: 0, count: count)
        for frame in frames { for index in 0..<count { mean[index] += frame[index] } }
        for index in 0..<count { mean[index] /= Float(frames.count) }
        let bright = (mean.max() ?? 0) * 0.3
        var off: Float = 0
        var light: Float = 0
        for index in 0..<count where mean[index] > bright {
            for t in 1..<(frames.count - 1) {
                off += abs(frames[t][index] - (frames[t - 1][index] + frames[t + 1][index]) / 2)
            }
            light += mean[index] * Float(frames.count - 2)
        }
        return light > 0 ? off / light : 0
    }

    /// A dense, near-still scene of `scenario`: `clump`, the flock slowed; `dense`, slowed,
    /// packed and bright; `banks`, the calm haze's banks with no trails.
    static func scene(_ scenario: String, count: Int) throws -> FlockRenderer {
        let renderer = try clump(count: count)
        switch scenario {
        case "dense":
            renderer.tuning[.separation] = 0.3
            renderer.tuning[.crowdDensity] = 20
            renderer.tuning[.brightness] = 1
        case "banks":
            renderer.tuning[.spread] = 1
            renderer.tuning[.topSpeed] = 0.08
            var ambience = Ambience.Frame()
            ambience.steer = 1.2
            ambience.windSpeed = 0.08
            ambience.cloud = 0.5
            ambience.bank = Float(Tune.hazeBanks.defaultValue)
            ambience.settle = Ambience.bankSettle
            ambience.separation = 1 - Ambience.bankParting
            ambience.white = Ambience.calmWhite
            renderer.ambience = ambience
        default: break
        }
        return renderer
    }

    /// The strobe of `scenario` at `count`, warmed `warm` seconds and drawn for `frames`,
    /// the field's sample thinned `every` times once warm.
    static func measure(
        _ scenario: String, count: Int, every: Int = 1, warm: Float = 4, frames: Int = 48
    ) throws -> (local: Float, global: Float, slow: Float) {
        let width = FlockClipTests.width
        let height = FlockClipTests.height
        let renderer = try scene(scenario, count: count)
        let target = try renderer.makeTarget(width: width, height: height)
        var commands = try #require(renderer.makeCommandBuffer())
        for index in 0..<Int(warm * fps) {
            renderer.encodeFrame(
                into: target, features: FlockRendererTests.quiet, dt: 1 / fps, headroom: 1,
                on: commands)
            if index % 60 == 59 {
                commands.commit()
                commands = try #require(renderer.makeCommandBuffer())
            }
        }
        commands.commit()
        renderer.splatThinning = every
        var drawn: [[Float]] = []
        for _ in 0..<frames {
            let commands = try #require(renderer.makeCommandBuffer())
            renderer.encodeFrame(
                into: target, features: FlockRendererTests.quiet, dt: 1 / fps, headroom: 1,
                on: commands)
            commands.commit()
            commands.waitUntilCompleted()
            let pixels = try renderer.pixels(of: target)
            drawn.append(blocks(pixels, width: width, height: height))
            if let still = ProcessInfo.processInfo.environment["VISUALIZER_STROBE_STILL"],
                drawn.count == 1
            {
                print("strobe still \(scenario) \(count): " + FlockClipTests.describe(pixels))
                try FlockClipTests.writePNG(
                    pixels, to: URL(fileURLWithPath: still + "-\(scenario)-\(count).png"))
            }
        }
        // The whole frame's light as one block, for a pulse of all of it, and over every two frames in
        // a row, for one slower than from each frame to the next, which at 120 Hz can't be seen.
        let whole = drawn.map { $0.reduce(0, +) }
        let pairs = zip(whole, whole.dropFirst()).map { [($0 + $1) / 2] }
        return (strobe(drawn), strobe(whole.map { [$0] }), strobe(pairs))
    }

    /// The calm haze's banks at a million, the field's sample thinned as the frames' time
    /// thins it: the whole frame's light doesn't pulse. A big flock's is filled in every other step
    /// (`GridTurns`, ADR 0646), which moves the light by up to a two hundredth from each frame to the
    /// next, far too little and too fast to see, and by no more than before over every two.
    @Test(.soak) func aThinnedFieldDoesNotPulseTheFrame() throws {
        let full = try Self.measure("banks", count: 1_000_000, every: 1)
        let thinned = try Self.measure("banks", count: 1_000_000, every: 2)
        #expect(thinned.slow < 3 * max(full.slow, 2e-4), "\(thinned) against \(full)")
        #expect(thinned.slow < 1e-3 && thinned.global < 0.01, "\(thinned)")
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_STROBE"] != nil))
    func measureTheStrobe() throws {
        let scenarios = ProcessInfo.processInfo.environment["VISUALIZER_STROBE"]!
            .split(separator: ",").map(String.init)
        for scenario in scenarios {
            for count in [1_000_000, 2_000_000, 4_000_000] {
                for every in [1, 2, 4] {
                    let value = try Self.measure(scenario, count: count, every: every)
                    print(
                        String(
                            format: "strobe %@ %d thinned %d: local %.4f global %.4f slow %.4f",
                            scenario, count, every, value.local, value.global, value.slow))
                }
            }
        }
    }
}
