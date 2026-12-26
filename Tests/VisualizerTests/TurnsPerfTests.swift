import Foundation
import Metal
import QuartzCore
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// Two ways to draw the same music timed by turns in one process: runs apart spread by more than most
/// changes gain, since the GPU's clock follows its load and other work comes and goes. Runs only with
/// `VISUALIZER_PERF_TURNS` set, alone on the Mac, at 3456x2234 and 2M particles, or the first of
/// `VISUALIZER_PERF_COUNTS`, for `VISUALIZER_PERF_STATES`:
///
/// - `about`: a frame each in turn, each waited for. Both have the same clock, so this compares work.
/// - `blocks`: frames paced at 120 a second as the app's, two seconds of one way and then of the other.
///   The clock follows each way's own load.
/// - `window`: `blocks`, each frame presented in a window set up as the app's, which may move the clock
///   too. Also counts the refreshes the screen missed: this compares what the display shows. It
///   fails where no frame reaches the screen, as on a Mac that is locked or its display asleep.
///
/// A frame of `blocks` and `window` is two command buffers, as the app's are. Each is timed by its
/// span, its start to its end; its own, the span less any part before the frame before had ended;
/// and how late it is, its end past its tick, which counts the frames before that it waited for.
///
/// `VISUALIZER_PERF_WAYS` names what the first way changes back: `same`, the default, changes nothing
/// and shows the noise; `whole` steps every particle's forces each frame, a large known cost;
/// `overlap` lets a frame start before the one before has ended (ADR 0580); `columns` adds up every
/// spot a column at a time (ADR 0582); `wholesort` sorts all the particles at once (ADR 0611); `heavy` draws every 60th frame nine times over, to show that a
/// miss is counted; `sort8` sets `FlockRenderer.sortSteps` to 8. A change under test adds its own in
/// `change`. The state `burst` fires a burst each second.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_PERF_TURNS"] != nil),
    .serialized, .largeStack)
struct TurnsPerfTests {
    static let environment = FlockPerfTests.environment
    static let count =
        Int(FlockPerfTests.list("VISUALIZER_PERF_COUNTS", ["2000000"])[0]) ?? 2_000_000
    static let blockFrames = 240
    /// The frames at a block's start left out while the clock settles.
    static let settling = 40
    static let blocks = environment["VISUALIZER_PERF_BLOCKS"].flatMap { Int($0) } ?? 8

    static func change(_ way: Way) throws {
        switch environment["VISUALIZER_PERF_WAYS"] ?? "same" {
        case "same": break
        case "whole": way.renderer.halfSteer.isOff = true
        case "overlap": way.order = nil
        case "heavy": way.extra = 8
        case "lines": way.renderer.lineTurns.isOff = true
        case "wholesort": way.renderer.sortsWhole = true
        case "columns": way.renderer.lineTiles?.longStreak = .infinity
        case let name where name.hasPrefix("sort"):
            way.renderer.sortSteps = try #require(Int(name.dropFirst(4)))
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
        var order: FrameOrder?
        /// The frames more that every 60th draws.
        var extra = 0

        init(_ state: String, changed: Bool) throws {
            (renderer, source) = try FlockPerfTests.warmed(state, count: TurnsPerfTests.count)
            target = try FlockPerfLane.drawable(renderer, width: 3456, height: 2234)
            order = FrameOrder(device: renderer.device)
            if changed { try TurnsPerfTests.change(self) }
        }

        private func features(_ state: String) -> LiveFeatures {
            var features = shaping.features(
                live: source(20 + Double(frame) / 120), mode: .live, smoothingSeconds: 0,
                dt: 1 / 120)
            FlockPerfLane.excite(state, frame: frame, features: &features, on: renderer)
            if state == "burst" && frame % 120 == 0 { renderer.fire(.burst) }
            frame += 1
            return features
        }

        /// The next frame's commands on one buffer, not yet committed.
        func next(_ state: String) throws -> MTLCommandBuffer {
            let commands = try #require(renderer.makeCommandBuffer())
            renderer.encodeFrame(
                into: target, features: features(state), dt: 1 / 120, headroom: 14, on: commands)
            return commands
        }

        /// Commits the next frame as `FlockFrames.draw` does: the scene, then, once `drawable`
        /// gives the texture to draw into, the last pass on a buffer of its own. `done` hears each
        /// buffer complete, the last one second.
        func draw(
            _ state: String, into drawable: (MTLCommandBuffer) throws -> MTLTexture,
            done: @escaping @Sendable (_ isLast: Bool, MTLCommandBuffer) -> Void
        ) throws {
            let commands = try #require(renderer.makeCommandBuffer())
            order?.start(commands)
            let heard = features(state)
            for _ in 0..<(frame % 60 == 0 ? extra : 0) {
                renderer.encodeFrame(
                    into: target, features: heard, dt: 1 / 120, headroom: 14, on: commands)
            }
            let tone = renderer.encodeScene(
                width: target.width, height: target.height, features: heard, dt: 1 / 120,
                headroom: 14, on: commands)
            commands.addCompletedHandler { done(false, $0) }
            commit(commands)
            let last = try #require(renderer.makeCommandBuffer())
            renderer.encodeTone(try #require(tone), into: try drawable(last), on: last)
            last.addCompletedHandler { done(true, $0) }
            commit(last)
        }

        private func commit(_ commands: MTLCommandBuffer) {
            if let order { order.commit(commands) } else { commands.commit() }
        }
    }

    /// What the GPU's and the screen's handlers report of a run's frames.
    final class Spans: @unchecked Sendable {
        /// One command buffer's time, the scene's or the last pass's.
        struct Part {
            var frame: Int
            var tick: Double
            var start: Double
            var end: Double
            /// How long the kernel took to hand the buffer to the GPU.
            var scheduling: Double
        }

        private let lock = NSLock()
        private var parts: [Part] = []
        private var shown: [Double] = []

        func add(_ part: Part) { lock.withLock { parts.append(part) } }
        func show(at time: Double) { lock.withLock { shown.append(time) } }

        /// Each frame's seconds from `first` on.
        func frames(from first: Int) -> Run {
            lock.withLock {
                var (spans, own, late): ([Int: Double], [Int: Double], [Int: Double]) =
                    ([:], [:], [:])
                var before = -Double.infinity
                for part in parts.sorted(by: { $0.end < $1.end }) {
                    spans[part.frame, default: 0] += part.end - part.start
                    own[part.frame, default: 0] += part.end - max(part.start, before)
                    late[part.frame] = part.end - part.tick
                    before = part.end
                }
                let kept = spans.keys.filter { $0 >= first }.sorted()
                return Run(
                    span: kept.map { spans[$0]! }, own: kept.map { own[$0]! },
                    late: kept.map { late[$0]! },
                    stalls: parts.filter { $0.frame >= first && $0.scheduling > 0.01 }.count,
                    shown: shown)
            }
        }
    }

    /// The seconds of one block's frames.
    struct Run {
        var span: [Double]
        var own: [Double]
        var late: [Double]
        /// The buffers the kernel took over 10 ms to hand to the GPU, which takes 0.3 (ADR 0580).
        var stalls: Int
        /// When frames reached the screen, 0 for one that never did.
        var shown: [Double]
    }

    @Test func timeTheTwoWaysByTurns() async throws {
        // Else a way draws without them until they compile, some seconds in.
        try await FlockPipelines.accentsBuilt()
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
        var runs: [[Run]] = [[], []]
        // The first frames wake the GPU and the screen.
        for way in ways { _ = try paced(state, way, on: layer) }
        for block in 0..<Self.blocks {
            for way in block % 2 == 0 ? [0, 1] : [1, 0] {
                runs[way].append(try paced(state, ways[way], on: layer))
            }
        }
        var lines: [String] = []
        let figures: [(String, KeyPath<Run, [Double]>)] = [
            ("span", \.span), ("own", \.own), ("late", \.late),
        ]
        for (name, run) in zip(["old", "new"], runs) {
            for (figure, path) in figures {
                let all = run.flatMap { $0[keyPath: path] }
                lines.append(
                    "\(name) \(figure) \(FlockPerfTests.spread(all)) | over "
                        + "\(FlockPerfTests.over(all)) of \(all.count)")
            }
        }
        lines.append("stalls: old \(runs[0].map(\.stalls)), new \(runs[1].map(\.stalls))")
        if layer != nil {
            let missed = runs.map { $0.map { Self.missed($0.shown, of: Self.keptFrames) } }
            #expect(
                runs.joined().contains { $0.shown.contains { $0 > 0 } },
                "no frame reached the screen, so no miss could be counted: unlock the Mac and wake its display"
            )
            lines.append("refreshes missed: old \(missed[0]), new \(missed[1])")
        }
        for (figure, path) in figures {
            func change(_ name: String, _ value: ([Double]) -> Double) -> String {
                Self.change(
                    name,
                    zip(runs[0], runs[1]).map {
                        value($1[keyPath: path]) - value($0[keyPath: path])
                    })
            }
            lines.append(
                "new less old, a block, \(figure): "
                    + [
                        change("mean ms") { $0.reduce(0, +) / Double($0.count) * 1000 },
                        change("p95 ms") { FlockPerfTests.p95($0) * 1000 },
                        change("worst ms") { $0.max()! * 1000 },
                        change("over") { Double(FlockPerfTests.over($0)) },
                    ].joined(separator: ", "))
        }
        return lines
    }

    /// The mean of `each` block's difference and its standard error.
    private static func change(_ name: String, _ each: [Double]) -> String {
        let mean = each.reduce(0, +) / Double(each.count)
        let spread =
            (each.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(each.count - 1))
            .squareRoot()
        return String(
            format: "%@ %+.2f ± %.2f", name, mean, spread / Double(each.count).squareRoot())
    }

    static let keptFrames = blockFrames - settling

    /// The refreshes that showed no new frame between the first and the last of `shown`, the times
    /// `frames` presented frames reached the screen; a frame never shown, 0 or not reported at all,
    /// counts as one more.
    static func missed(_ shown: [Double], of frames: Int) -> Int {
        let seen = shown.filter { $0 > 0 }.sorted()
        guard let first = seen.first, let last = seen.last else { return frames }
        return max(Int(((last - first) * 120).rounded()) + 1 - seen.count, 0) + frames - seen.count
    }

    /// One way's frames committed each 1/120 s, at most three on the GPU.
    private func paced(_ state: String, _ way: Way, on layer: CAMetalLayer?) throws -> Run {
        let spans = Spans()
        // Made empty and signalled: libdispatch traps on freeing a semaphore below its first value.
        let slots = DispatchSemaphore(value: 0)
        for _ in 0..<3 { slots.signal() }
        var tick = CACurrentMediaTime()
        for frame in 0..<Self.blockFrames {
            tick += 1 / 120
            let rest = tick - CACurrentMediaTime()
            if rest > 0 { Thread.sleep(forTimeInterval: rest) }
            slots.wait()
            let due = tick
            try way.draw(state) { commands in
                guard let layer else { return way.target }
                let drawable = try #require(layer.nextDrawable())
                drawable.addPresentedHandler {
                    if frame >= Self.settling { spans.show(at: $0.presentedTime) }
                }
                commands.present(drawable)
                return drawable.texture
            } done: { isLast, done in
                spans.add(
                    Spans.Part(
                        frame: frame, tick: due, start: done.gpuStartTime, end: done.gpuEndTime,
                        scheduling: done.kernelEndTime - done.kernelStartTime))
                if isLast { slots.signal() }
            }
        }
        for _ in 0..<3 { slots.wait() }
        for _ in 0..<3 { slots.signal() }
        // The last frames reach the screen after the GPU is done with them.
        if layer != nil { Thread.sleep(forTimeInterval: 0.05) }
        return spans.frames(from: Self.settling)
    }
}
