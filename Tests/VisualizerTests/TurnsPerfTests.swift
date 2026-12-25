import Foundation
import Metal
import QuartzCore
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// Two ways to draw the same music timed by turns in one process: runs apart spread by more than most
/// changes gain, since the GPU's clock follows its load and other work comes and goes. Runs only with
/// `VISUALIZER_PERF_TURNS` set, alone on the Mac, at 2M particles and 3456x2234, for
/// `VISUALIZER_PERF_STATES`:
///
/// - `about`: a frame each in turn, each waited for. Both have the same clock, so this compares work.
/// - `blocks`: frames paced at 120 a second as the app's, two seconds of one way and then of the other.
///   The clock follows each way's own load.
/// - `window`: `blocks`, each frame presented in a window set up as the app's, which may move the clock
///   too. Also counts the refreshes the screen missed: this compares what the display shows.
///
/// `VISUALIZER_PERF_WAYS` names what the first way changes back: `same`, the default, changes nothing
/// and shows the noise; `whole` steps every particle's forces each frame, a large known cost. A change
/// under test adds its own in `change`.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_PERF_TURNS"] != nil),
    .serialized, .largeStack)
struct TurnsPerfTests {
    static let environment = FlockPerfTests.environment
    static let blockFrames = 240
    /// The frames at a block's start left out while the clock settles.
    static let settling = 40
    static let blocks = environment["VISUALIZER_PERF_BLOCKS"].flatMap { Int($0) } ?? 8

    static func change(_ renderer: FlockRenderer) throws {
        switch environment["VISUALIZER_PERF_WAYS"] ?? "same" {
        case "same": break
        case "whole": renderer.halfSteer.isOff = true
        case let name: Issue.record("no way \(name)")
        }
    }

    /// One way's renderer, its music and its target.
    final class Way {
        let renderer: FlockRenderer
        let source: (Double) -> LiveFeatures
        let target: MTLTexture
        var shaping = AudioShaping()
        var frame = 0

        init(_ state: String, changed: Bool) throws {
            (renderer, source) = try FlockPerfTests.warmed(state, count: 2_000_000)
            if changed { try TurnsPerfTests.change(renderer) }
            renderer.splatThinning = 4
            target = try FlockPerfLane.drawable(renderer, width: 3456, height: 2234)
        }

        /// The next frame's commands, not yet committed.
        func next(_ state: String, into drawn: MTLTexture? = nil) throws -> MTLCommandBuffer {
            var features = shaping.features(
                live: source(20 + Double(frame) / 120), mode: .live, smoothingSeconds: 0,
                dt: 1 / 120)
            FlockPerfLane.excite(state, frame: frame, features: &features, on: renderer)
            frame += 1
            let commands = try #require(renderer.makeCommandBuffer())
            renderer.encodeFrame(
                into: drawn ?? target, features: features, dt: 1 / 120, headroom: 14, on: commands)
            return commands
        }
    }

    /// Times the GPU's or the screen's handlers report, a start and an end, in order of the frames.
    final class Spans: @unchecked Sendable {
        private let lock = NSLock()
        private var times: [Int: (Double, Double)] = [:]
        func add(_ frame: Int, _ start: Double, _ end: Double) {
            lock.withLock { times[frame] = (start, end) }
        }
        var seconds: [Double] {
            lock.withLock { times.sorted { $0.key < $1.key }.map { $0.value.1 - $0.value.0 } }
        }
    }

    @Test func timeTheTwoWaysByTurns() throws {
        let mode = try #require(Self.environment["VISUALIZER_PERF_TURNS"])
        for state in FlockPerfTests.list(
            "VISUALIZER_PERF_STATES", ["hard", "calm", "sphere", "helix", "cells", "zoom"])
        {
            let ways = [try Way(state, changed: true), try Way(state, changed: false)]
            let shown = mode == "window" ? try Self.window(ways[0].renderer.device) : nil
            defer {
                if let shown {
                    DispatchQueue.main.sync { MainActor.assumeIsolated { shown.window.close() } }
                }
            }
            let lines =
                mode == "about" ? try about(state, ways) : try blocks(state, ways, on: shown?.layer)
            for line in lines {
                print("turns \(mode) \(state) \(line)")
            }
        }
    }

    private func about(_ state: String, _ ways: [Way]) throws -> [String] {
        var times: [[Double]] = [[], []]
        for frame in 0..<260 {
            for way in frame % 2 == 0 ? [0, 1] : [1, 0] {
                let commands = try ways[way].next(state)
                commands.commit()
                commands.waitUntilCompleted()
                if frame >= 20 { times[way].append(commands.gpuEndTime - commands.gpuStartTime) }
            }
        }
        return zip(["old", "new"], times).map { "\($0) \(FlockPerfTests.spread($1))" }
    }

    /// The window the frames are presented in, made on the main thread, which the test runs off.
    private static func window(_ device: MTLDevice) throws -> PacedFramePerfTests.Shown {
        try DispatchQueue.main.sync {
            try MainActor.assumeIsolated {
                let (window, layer) = try PacedFramePerfTests.window(
                    device, width: 3456, height: 2234)
                return PacedFramePerfTests.Shown(window: window, layer: layer)
            }
        }
    }

    private func blocks(_ state: String, _ ways: [Way], on layer: CAMetalLayer?) throws -> [String]
    {
        var runs: [[[Double]]] = [[], []]
        var missed: [[Double]] = [[], []]
        // The first frames wake the GPU and the screen.
        for way in ways { _ = try paced(state, way, on: layer) }
        for block in 0..<Self.blocks {
            for way in block % 2 == 0 ? [0, 1] : [1, 0] {
                let (seconds, shown) = try paced(state, ways[way], on: layer)
                runs[way].append(seconds)
                missed[way].append(Double(Self.missed(shown)))
            }
        }
        var lines: [String] = []
        for (name, run) in zip(["old", "new"], runs) {
            let all = run.flatMap { $0 }
            lines.append(
                "\(name) \(FlockPerfTests.spread(all)) | over \(FlockPerfTests.over(all)) of \(all.count)"
            )
        }
        func change(_ name: String, _ value: ([Double]) -> Double) -> String {
            let each = zip(runs[0], runs[1]).map { value($1) - value($0) }
            let mean = each.reduce(0, +) / Double(each.count)
            let spread =
                (each.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(each.count - 1))
                .squareRoot()
            return String(
                format: "%@ %+.2f ± %.2f", name, mean, spread / Double(each.count).squareRoot())
        }
        if layer != nil {
            let sums = missed.map { Int($0.reduce(0, +)) }
            lines.append("refreshes missed: old \(sums[0]), new \(sums[1]); each block \(missed)")
        }
        lines.append(
            "new less old, a block: "
                + [
                    change("mean ms") { $0.reduce(0, +) / Double($0.count) * 1000 },
                    change("p95 ms") { FlockPerfTests.p95($0) * 1000 },
                    change("over") { Double(FlockPerfTests.over($0)) },
                ].joined(separator: ", "))
        return lines
    }

    /// The refreshes that showed no new frame between the first and the last of `shown`, the times
    /// frames reached the screen; a frame never shown is 0 and counts as one.
    static func missed(_ shown: [Double]) -> Int {
        let seen = shown.filter { $0 > 0 }.sorted()
        guard let first = seen.first, let last = seen.last else { return shown.count }
        return max(Int(((last - first) * 120).rounded()) + 1 - seen.count, 0)
    }

    /// One way's frames committed each 1/120 s, at most three on the GPU: their GPU seconds, and
    /// when each reached the screen if they are presented on `layer`.
    private func paced(_ state: String, _ way: Way, on layer: CAMetalLayer?) throws
        -> ([Double], [Double])
    {
        let (spans, shown) = (Spans(), Spans())
        // Made empty and signalled: libdispatch traps on freeing a semaphore below its first value.
        let slots = DispatchSemaphore(value: 0)
        for _ in 0..<3 { slots.signal() }
        var tick = CACurrentMediaTime()
        for frame in 0..<Self.blockFrames {
            tick += 1 / 120
            let rest = tick - CACurrentMediaTime()
            if rest > 0 { Thread.sleep(forTimeInterval: rest) }
            slots.wait()
            let drawable = try layer.map { try #require($0.nextDrawable()) }
            let commands = try way.next(state, into: drawable?.texture)
            if let drawable {
                drawable.addPresentedHandler {
                    if frame >= Self.settling { shown.add(frame, 0, $0.presentedTime) }
                }
                commands.present(drawable)
            }
            commands.addCompletedHandler { done in
                if frame >= Self.settling { spans.add(frame, done.gpuStartTime, done.gpuEndTime) }
                slots.signal()
            }
            commands.commit()
        }
        for _ in 0..<3 { slots.wait() }
        for _ in 0..<3 { slots.signal() }
        // The last frames reach the screen after the GPU is done with them.
        if layer != nil { Thread.sleep(forTimeInterval: 0.05) }
        return (spans.seconds, shown.seconds)
    }
}
