import AppKit
import Foundation
import Metal
import MetalKit
import QuartzCore
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The GPU's frame as the app sees it, beside the lane's (item 19's performance pass). The
/// lane commits a frame and waits for it before the next, so the GPU runs flat out and no two
/// frames overlap; the app commits a frame each refresh without waiting, up to three in
/// flight, and presents each. Each mode draws the same warmed renderer, 2M particles at
/// 1728 x 1056 by default, and prints, in ms, the GPU span each frame's completed handler
/// reports (`gpuEndTime - gpuStartTime`, the app's `gpu`), the span less any part of it spent
/// before the frame before had ended (own), and the interval between frames' ends. The GPU
/// lowers its clock while it idles between frames, so the same frame paced at 120 a second
/// takes about twice the lane's time on it.
///
/// - `serial`: commit and wait, as the lane.
/// - `paced`: one commit each 1/120 s, never waiting for the GPU, at most three in flight.
/// - `window`: into an `MTKView`'s layer set up as the app's (half float, extended linear
///   Display P3, EDR) in a window on the main screen, a drawable taken, presented and committed
///   each frame, as `FlockFrames.frame` does; the drawable's wait and the frame's own CPU too.
/// - `ticked`: `window`, each frame started by a tick at 120 a second, one kept while a frame
///   runs, as the display link starts `RenderLoop`'s.
///
/// `VISUALIZER_PERF_PACED_HZ` sets `paced`'s and `ticked`'s rate, and
/// `VISUALIZER_PERF_PACED_CPU_MS` adds that much CPU time to each window frame before it takes
/// its drawable, the debug build's frame in the app (about 3 ms in the owner's journal).
///
/// To put the window frames in the state of the owner's journal, frames that overlap on the GPU
/// and a pipeline that falls refreshes behind: `VISUALIZER_PERF_PACED_EXTRA` encodes that many
/// frames more into an offscreen target on a heavy frame's command buffer, and
/// `VISUALIZER_PERF_PACED_BURST` makes heavy only every other run of that many frames (all of
/// them when unset). `VISUALIZER_PERF_PACED_CAPS`, comma-separated, runs each window mode once
/// per cap on the frames on the GPU, a semaphore taken before the drawable and signalled in the
/// completed handler, the usual Metal pattern (3, the drawables' own limit, by default; an
/// experiment, not the app's path). Each window run also prints the frames' intervals, how many
/// frames were on the GPU at each commit, the refreshes the run took less its frames (dropped)
/// and the frames over 3 refreshes (long, the journal's trigger).
///
/// Runs only with `VISUALIZER_PERF_PACED` set to the modes, comma-separated (all four for
/// `all`), alone on the Mac. `VISUALIZER_PERF_STATES` (one state), `VISUALIZER_PERF_SIZES`,
/// `VISUALIZER_PERF_HEADROOM` (16 by default here, an XDR panel at full brightness),
/// `VISUALIZER_PERF_THINNING`, `VISUALIZER_PERF_FORMATION` and `VISUALIZER_PERF_TUNE` set its
/// conditions as `FlockPerfTests`' do; the app draws at thinning 4 once its controller settles.
/// `VISUALIZER_PERF_PACED_FRAMES` frames a mode, 480 by default.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_PERF_PACED"] != nil),
    .serialized, .largeStack)
struct PacedFramePerfTests {
    static let frames =
        FlockPerfTests.environment["VISUALIZER_PERF_PACED_FRAMES"].flatMap { Int($0) } ?? 480
    static let inFlight = 3
    /// The rate `paced` commits at, `VISUALIZER_PERF_PACED_HZ`, 120 by default.
    static let rate =
        FlockPerfTests.environment["VISUALIZER_PERF_PACED_HZ"].flatMap(Double.init) ?? 120

    /// One completed frame's GPU span on the host's clock.
    struct Span {
        var start: Double
        var end: Double
    }

    /// Spans in completion order, filled by completed handlers on any thread.
    final class Spans: @unchecked Sendable {
        private let lock = NSLock()
        private var spans: [Span] = []
        func add(_ span: Span) { lock.withLock { spans.append(span) } }
        var all: [Span] { lock.withLock { spans } }
    }

    /// CPU time each window frame spends before its drawable, `VISUALIZER_PERF_PACED_CPU_MS`, as
    /// a debug build's director and trackers do in the app: 0 by default.
    static let cpuSeconds =
        (FlockPerfTests.environment["VISUALIZER_PERF_PACED_CPU_MS"].flatMap(Double.init) ?? 0)
        / 1000
    /// Frames more on a heavy frame, and the runs of light and heavy frames, 0 for all heavy.
    static let extra =
        FlockPerfTests.environment["VISUALIZER_PERF_PACED_EXTRA"].flatMap { Int($0) } ?? 0
    static let burst =
        FlockPerfTests.environment["VISUALIZER_PERF_PACED_BURST"].flatMap { Int($0) } ?? 0
    static let caps = FlockPerfTests.list("VISUALIZER_PERF_PACED_CAPS", ["3"]).compactMap {
        Int($0)
    }

    /// Counts the frames on the GPU: up at each commit, down at each completion.
    final class InFlight: @unchecked Sendable {
        private let lock = NSLock()
        private var count = 0
        func up() -> Int {
            lock.withLock {
                count += 1
                return count
            }
        }
        func down() { lock.withLock { count -= 1 } }
    }

    /// Ticks at `rate` on a thread of its own, as the view's display link ticks `RenderLoop`: a
    /// tick while one waits is dropped, so a slow frame is followed at once by the next.
    final class Ticks: @unchecked Sendable {
        private let condition = NSCondition()
        private var due = false
        private var stopped = false

        init(rate: Double) {
            let thread = Thread { [self] in
                var tick = CACurrentMediaTime()
                while !condition.withLock({ stopped }) {
                    tick += 1 / rate
                    let rest = tick - CACurrentMediaTime()
                    if rest > 0 { Thread.sleep(forTimeInterval: rest) }
                    condition.withLock {
                        due = true
                        condition.signal()
                    }
                }
            }
            thread.qualityOfService = .userInteractive
            thread.start()
        }

        /// Waits for a tick and takes it.
        func next() {
            condition.withLock {
                while !due { condition.wait() }
                due = false
            }
        }

        func stop() { condition.withLock { stopped = true } }
    }

    /// Adds `commands`' span to `spans` once it completes, and signals `slots`.
    static func record(
        _ commands: MTLCommandBuffer, into spans: Spans?, freeing slots: DispatchSemaphore?
    ) {
        commands.addCompletedHandler { done in
            spans?.add(Span(start: done.gpuStartTime, end: done.gpuEndTime))
            slots?.signal()
        }
    }

    static func rows(_ spans: [Span]) -> [(String, [Double])] {
        let sorted = spans.sorted { $0.end < $1.end }
        var own: [Double] = []
        var ends: [Double] = []
        for (index, span) in sorted.enumerated() {
            guard index > 0 else { continue }
            let before = sorted[index - 1].end
            own.append(span.end - max(span.start, before))
            ends.append(span.end - before)
        }
        return [
            ("gpu span (app's gpu)", sorted.map { $0.end - $0.start }), ("gpu own", own),
            ("between ends", ends),
        ]
    }

    @Test func measureFramesAsTheAppPacesThem() throws {
        let modes = FlockPerfTests.environment["VISUALIZER_PERF_PACED"]!
        let chosen =
            modes == "all"
            ? ["serial", "paced", "window", "ticked"]
            : modes.split(separator: ",").map(String.init)
        let size = FlockPerfTests.list("VISUALIZER_PERF_SIZES", ["1728x1056"])[0]
            .split(separator: "x").compactMap { Int($0) }
        let state = FlockPerfTests.list("VISUALIZER_PERF_STATES", ["hard"])[0]
        let headroom =
            FlockPerfTests.environment["VISUALIZER_PERF_HEADROOM"].flatMap(Float.init) ?? 16
        let (renderer, source) = try FlockPerfTests.warmed(state, count: 2_000_000)
        let target = try FlockPerfLane.drawable(renderer, width: size[0], height: size[1])
        let dt = Float(1 / FlockPerfTests.fps)
        var shaping = AudioShaping()
        var time = 20.0
        func features() -> LiveFeatures {
            time += 1 / FlockPerfTests.fps
            return shaping.features(
                live: source(time), mode: .live, smoothingSeconds: 0, dt: 1 / FlockPerfTests.fps)
        }
        var report = [
            "paced \(state) 2M \(size[0])x\(size[1]) headroom \(headroom) thinning "
                + "\(renderer.splatThinning) extra \(Self.extra) burst \(Self.burst) cpu "
                + "\(Self.cpuSeconds * 1000) ms | mean p95 worst | over"
        ]
        for mode in chosen {
            let spans = Spans()
            switch mode {
            case "serial":
                for index in 0..<(Self.frames + 10) {
                    FlockPerfLane.hold(state, on: renderer)
                    let commands = try #require(renderer.makeCommandBuffer())
                    renderer.encodeFrame(
                        into: target, features: features(), dt: dt, headroom: headroom,
                        on: commands)
                    commands.commit()
                    commands.waitUntilCompleted()
                    if index >= 10 {
                        spans.add(Span(start: commands.gpuStartTime, end: commands.gpuEndTime))
                    }
                }
            case "paced":
                // Made empty and signalled: libdispatch traps on freeing a semaphore below the
                // value it was made with.
                let slots = DispatchSemaphore(value: 0)
                for _ in 0..<Self.inFlight { slots.signal() }
                var tick = CACurrentMediaTime()
                for index in 0..<(Self.frames + 10) {
                    tick += 1 / Self.rate
                    let rest = tick - CACurrentMediaTime()
                    if rest > 0 { Thread.sleep(forTimeInterval: rest) }
                    slots.wait()
                    FlockPerfLane.hold(state, on: renderer)
                    let commands = try #require(renderer.makeCommandBuffer())
                    renderer.encodeFrame(
                        into: target, features: features(), dt: dt, headroom: headroom,
                        on: commands)
                    Self.record(commands, into: index >= 10 ? spans : nil, freeing: slots)
                    commands.commit()
                }
                for _ in 0..<Self.inFlight { slots.wait() }
            case "window", "ticked":
                for cap in Self.caps {
                    report += try window(
                        mode, cap: cap, renderer: renderer, state: state, size: size,
                        headroom: headroom, target: target, dt: dt, features: features)
                }
                continue
            default:
                Issue.record("no mode \(mode)")
            }
            report += Self.rows(spans.all).map { FramePartsPerfTests.row("\(mode) \($0.0)", $0.1) }
        }
        for line in report { print("paced " + line) }
        try FileManager.default.createDirectory(
            at: FlockPerfTests.outputFolder, withIntermediateDirectories: true)
        try report.joined(separator: "\n").write(
            to: FlockPerfTests.outputFolder.appendingPathComponent("paced-\(modes).txt"),
            atomically: true, encoding: .utf8)
    }

    /// One run of `mode`, `window` or `ticked`, at most `cap` frames on the GPU, and its rows.
    func window(
        _ mode: String, cap: Int, renderer: FlockRenderer, state: String, size: [Int],
        headroom: Float, target: MTLTexture, dt: Float, features: () -> LiveFeatures
    ) throws -> [String] {
        let spans = Spans()
        var cpu: [Double] = []
        var waits: [Double] = []
        var capWaits: [Double] = []
        var starts: [Double] = []
        var depths: [Int] = []
        let inFlight = InFlight()
        let capped = cap < Self.inFlight
        let slots = DispatchSemaphore(value: 0)
        for _ in 0..<cap { slots.signal() }
        let ticks = mode == "ticked" ? Ticks(rate: Self.rate) : nil
        defer { ticks?.stop() }
        let device = renderer.device
        let (width, height) = (size[0], size[1])
        // The test runs off main, which stays free to make the window.
        let shown = try DispatchQueue.main.sync {
            try MainActor.assumeIsolated {
                let (window, layer) = try Self.window(device, width: width, height: height)
                return Shown(window: window, layer: layer)
            }
        }
        let layer = shown.layer
        defer {
            DispatchQueue.main.sync { MainActor.assumeIsolated { shown.window.close() } }
        }
        var last: MTLCommandBuffer?
        for index in 0..<(Self.frames + 30) {
            ticks?.next()
            let start = CACurrentMediaTime()
            FlockPerfLane.hold(state, on: renderer)
            let heard = features()
            while CACurrentMediaTime() - start < Self.cpuSeconds {}
            let held = CACurrentMediaTime()
            if capped { slots.wait() }
            let asked = CACurrentMediaTime()
            let next = layer.nextDrawable()
            let wait = CACurrentMediaTime() - asked
            let drawable = try #require(next)
            let commands = try #require(renderer.makeCommandBuffer())
            let heavy = Self.burst == 0 || (index / Self.burst) % 2 == 1
            for _ in 0..<(heavy ? Self.extra : 0) {
                renderer.encodeFrame(
                    into: target, features: heard, dt: dt, headroom: headroom, on: commands)
            }
            renderer.encodeFrame(
                into: drawable.texture, features: heard, dt: dt, headroom: headroom,
                on: commands)
            commands.present(drawable)
            let kept = index >= 30
            commands.addCompletedHandler { done in
                if kept { spans.add(Span(start: done.gpuStartTime, end: done.gpuEndTime)) }
                inFlight.down()
                if capped { slots.signal() }
            }
            let depth = inFlight.up()
            commands.commit()
            last = commands
            if kept {
                cpu.append(CACurrentMediaTime() - start - wait - (asked - held))
                waits.append(wait)
                capWaits.append(asked - held)
                starts.append(start)
                depths.append(depth)
            }
        }
        last?.waitUntilCompleted()
        // Every handler run, so the semaphore isn't freed below the value it was made with.
        if capped {
            for _ in 0..<cap { slots.wait() }
            for _ in 0..<cap { slots.signal() }
        }
        let label = "\(mode) cap \(capped ? String(cap) : "-")"
        let nominal = 1 / Self.rate
        let intervals = zip(starts.dropFirst(), starts).map { $0 - $1 }
        let dropped = Int((intervals.reduce(0, +) / nominal).rounded()) - intervals.count
        let long = intervals.filter { $0 > 3 * nominal }.count
        let histogram = (1...Self.inFlight + 1).map { n in
            "\(n): \(depths.filter { $0 == n }.count)"
        }
        return Self.rows(spans.all).map { FramePartsPerfTests.row("\(label) \($0.0)", $0.1) } + [
            FramePartsPerfTests.row("\(label) interval", intervals),
            FramePartsPerfTests.row("\(label) own cpu", cpu),
            FramePartsPerfTests.row("\(label) drawable wait", waits),
            FramePartsPerfTests.row("\(label) cap wait", capWaits),
            "\(label) in flight at commit \(histogram.joined(separator: ", ")); dropped "
                + "\(dropped) of \(intervals.count), long \(long)",
        ]
    }

    /// The window and its layer, used off main: `nextDrawable` may be called on any thread.
    struct Shown: @unchecked Sendable {
        var window: NSWindow
        var layer: CAMetalLayer
    }

    /// A window on the main screen whose content is an `MTKView` set up as `VisualizerView`
    /// sets up its own, its drawable `width` by `height`, and the view's layer.
    @MainActor static func window(
        _ device: MTLDevice, width: Int, height: Int
    ) throws -> (NSWindow, CAMetalLayer) {
        let screen = try #require(NSScreen.main, "no screen in this session")
        let points = NSSize(
            width: CGFloat(width) / screen.backingScaleFactor,
            height: CGFloat(height) / screen.backingScaleFactor)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: points), styleMask: [.borderless],
            backing: .buffered, defer: false, screen: screen)
        window.isReleasedWhenClosed = false
        let view = MTKView(frame: NSRect(origin: .zero, size: points), device: device)
        view.colorPixelFormat = FlockRenderer.pixelFormat
        view.colorspace = CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3)
        view.isPaused = true
        view.enableSetNeedsDisplay = false
        view.autoResizeDrawable = false
        view.drawableSize = CGSize(width: width, height: height)
        let layer = try #require(view.layer as? CAMetalLayer)
        layer.wantsExtendedDynamicRangeContent = true
        window.contentView = view
        window.orderFrontRegardless()
        let deadline = Date(timeIntervalSinceNow: 0.5)
        while Date() < deadline { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02)) }
        return (window, layer)
    }
}
