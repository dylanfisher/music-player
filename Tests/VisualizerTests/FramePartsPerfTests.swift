import Foundation
import Metal
import QuartzCore
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// Where a frame's CPU time goes, part by part, at 2M in the lane's hard state with the
/// director on (item 19's performance pass): the whole encode, `makeUniforms` alone, the
/// director's `step` alone, the tuning panel's report, and the rest of `FlockFrames.frame`
/// without a drawable, with the panel closed and open. Each as mean, 95th percentile, worst
/// and frames over the 120 Hz budget, in ms. The live analysis is `LiveAnalysisCostTests`'.
/// Runs only with `VISUALIZER_PERF_PARTS` set, alone on the Mac; `VISUALIZER_PERF_SIZES`
/// (one size, as 1728x1056) and `VISUALIZER_PERF_STATES` (one state) narrow it.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_PERF_PARTS"] != nil),
    .serialized, .largeStack)
struct FramePartsPerfTests {
    /// `VISUALIZER_PERF_PARTS_FRAMES` frames a part, 240 by default; more for a profiler.
    static let frames =
        FlockPerfTests.environment["VISUALIZER_PERF_PARTS_FRAMES"].flatMap { Int($0) } ?? 240

    /// Mean, 95th percentile, worst and the count over budget of `values`, in seconds.
    static func row(_ name: String, _ values: [Double]) -> String {
        String(
            format: "%@ | %@ | %4ld", name.padding(toLength: 28, withPad: " ", startingAt: 0),
            FlockPerfTests.spread(values), FlockPerfTests.over(values))
    }

    static func timed(_ body: () -> Void) -> Double {
        let start = CACurrentMediaTime()
        body()
        return CACurrentMediaTime() - start
    }

    @Test func measureTheFramesParts() throws {
        let size = FlockPerfTests.list("VISUALIZER_PERF_SIZES", ["1728x1056"])[0]
            .split(separator: "x").compactMap { Int($0) }
        let state = FlockPerfTests.list("VISUALIZER_PERF_STATES", ["hard"])[0]
        let (renderer, source) = try FlockPerfTests.warmed(state, count: 2_000_000)
        let target = try FlockPerfLane.drawable(renderer, width: size[0], height: size[1])
        let headroom = FlockPerfLane.headroom
        let dt = Float(1 / FlockPerfTests.fps)
        var shaping = AudioShaping()
        var time = 20.0
        var parts: [(String, [Double])] = []
        func features() -> LiveFeatures {
            time += 1 / FlockPerfTests.fps
            return shaping.features(
                live: source(time), mode: .live, smoothingSeconds: 0, dt: 1 / FlockPerfTests.fps)
        }
        // The encode, then the GPU's frame, as the lane times them.
        var shaped: [Double] = []
        var encode: [Double] = []
        var gpu: [Double] = []
        for index in 0..<(Self.frames + 10) {
            var heard = LiveFeatures.untapped
            let shape = Self.timed { heard = features() }
            FlockPerfLane.hold(state, on: renderer)
            let commands = try #require(renderer.makeCommandBuffer())
            let encoded = Self.timed {
                renderer.encodeFrame(
                    into: target, features: heard, dt: dt, headroom: headroom, on: commands)
                commands.commit()
            }
            commands.waitUntilCompleted()
            guard index >= 10 else { continue }
            shaped.append(shape)
            encode.append(encoded)
            gpu.append(commands.gpuEndTime - commands.gpuStartTime)
        }
        parts += [("audio shaping", shaped), ("encodeFrame", encode), ("GPU frame", gpu)]
        // `makeUniforms` alone, the director's step inside it, no GPU work.
        parts.append(
            (
                "makeUniforms",
                (0..<Self.frames).map { _ in
                    let heard = features()
                    return Self.timed {
                        _ = renderer.makeUniforms(
                            heard, dt: dt, headroom: headroom, width: size[0], height: size[1])
                    }
                }
            ))
        // The director's step alone, on a copy made outside the time.
        var director = renderer.director
        let base = renderer.tuning
        parts.append(
            (
                "Director.step",
                (0..<Self.frames).map { _ in
                    let heard = features()
                    return Self.timed {
                        _ = director.step(
                            features: heard, occupancy: renderer.occupancy, dt: dt, base: base)
                    }
                }
            ))
        // The panel's report, and the frame without a drawable with the panel closed and open.
        let frames = FlockFrames(
            renderer: renderer, tier: renderer.capacity, tuning: renderer.tuning,
            gpuTimes: GPUTimes()
        ) { _ in }
        parts.append(
            ("panel report", (0..<Self.frames).map { _ in Self.timed { _ = frames.panel } }))
        for shown in [false, true] {
            frames.take([.panel(shown)])
            parts.append(
                (
                    "frame, no draw, panel \(shown ? "open" : "shut")",
                    (0..<Self.frames).map { _ in Self.timed { _ = frames.frame() } }
                ))
        }
        let report =
            ["part \(state) 2M \(size[0])x\(size[1]) | mean p95 worst | over"]
            + parts.map { Self.row($0.0, $0.1) }
        for line in report { print("frame parts " + line) }
        try FileManager.default.createDirectory(
            at: FlockPerfTests.outputFolder, withIntermediateDirectories: true)
        try report.joined(separator: "\n").write(
            to: FlockPerfTests.outputFolder.appendingPathComponent(
                "parts-\(FlockPerfTests.environment["VISUALIZER_PERF_PARTS"]!).txt"),
            atomically: true, encoding: .utf8)
    }
}
