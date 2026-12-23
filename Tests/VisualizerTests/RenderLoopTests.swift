import Foundation
import Metal
import Testing

@testable import Analysis
@testable import Choreography
@testable import Playback
@testable import Visualizer

/// Ticks every `seconds` from a timer on a queue of its own, in place of the display's.
final class TimerTicks: FrameTicks, @unchecked Sendable {
    private let timer = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "TimerTicks"))
    private let lock = NSLock()
    private var tick: (@Sendable () -> Void)?

    init(seconds: Double) {
        timer.schedule(deadline: .now(), repeating: seconds)
        timer.setEventHandler { [weak self] in self?.lock.withLock { self?.tick }?() }
        timer.activate()
    }

    deinit { timer.cancel() }

    func start(_ tick: @escaping @Sendable () -> Void) { lock.withLock { self.tick = tick } }
    func stop() { lock.withLock { tick = nil } }
}

/// A body that counts its frames and takes numbered values, each set in two halves, which a
/// frame reads a moment apart. `lock` guards what the test reads from main.
final class CountingBody: RenderBody, @unchecked Sendable {
    private let lock = NSLock()
    private var frames = 0
    private var first = 0
    private var second = 0
    private var torn = 0
    private var outOfOrder = 0

    var counts: (frames: Int, torn: Int, outOfOrder: Int) {
        lock.withLock { (frames, torn, outOfOrder) }
    }

    func take(_ inputs: [Int]) {
        for value in inputs { take(value) }
    }

    func take(_ value: Int) {
        lock.withLock {
            if value != first + 1 { outOfOrder += 1 }
            first = value
        }
        lock.withLock { second = value }
    }

    func frame() -> Int? {
        let before = lock.withLock { first }
        Thread.sleep(forTimeInterval: 0.0005)
        return lock.withLock {
            if second != before || first != before { torn += 1 }
            frames += 1
            return frames
        }
    }
}

/// A body whose frames each take `seconds`, counting those started and those finished.
final class SlowBody: RenderBody, @unchecked Sendable {
    private let seconds: Double
    private let lock = NSLock()
    private var started = 0
    private var finished = 0

    init(seconds: Double) {
        self.seconds = seconds
    }

    var counts: (started: Int, finished: Int) { lock.withLock { (started, finished) } }

    func take(_ inputs: [Int]) {}

    func frame() -> Int? {
        let number = lock.withLock {
            started += 1
            return started
        }
        Thread.sleep(forTimeInterval: seconds)
        lock.withLock { finished += 1 }
        return number
    }
}

/// What main heard of the frames' reports, and whether it heard each on the main thread.
@MainActor final class Delivered {
    var reports: [Int] = []
    var offMain = 0
}

/// Wakes a test waiting on main once `arrive` is called there, or after a ceiling that only a
/// failure reaches. The wait yields main, so a delivery queued behind work that other suites
/// run on main still arrives in time; a deadline in wall-clock time would run out first.
@MainActor final class Arrival {
    private var arrived = false
    private var waiting: CheckedContinuation<Void, Never>?

    func arrive() {
        arrived = true
        wake()
    }

    /// Returns once `arrive` has been called, or after `seconds` without it.
    func wait(seconds: Double = 10) async {
        guard !arrived else { return }
        let ceiling = Task { [weak self] in
            try await Task.sleep(for: .seconds(seconds))
            self?.wake()
        }
        defer { ceiling.cancel() }
        await withCheckedContinuation { waiting = $0 }
    }

    private func wake() {
        waiting?.resume()
        waiting = nil
    }
}

/// A body that takes the frames' inputs and writes each block it takes as a line: a restart as
/// R, a position's report as its seconds, nil as -, anything else as ?.
final class InputLog: RenderBody, @unchecked Sendable {
    private let lock = NSLock()
    private var lines: [String] = []

    var blocks: [String] { lock.withLock { lines } }

    func take(_ inputs: [FrameInput]) {
        let line = inputs.map { input in
            switch input {
            case .restart: "R"
            case .position(let report): report.seconds.map { "\($0)" } ?? "-"
            default: "?"
            }
        }
        lock.withLock { lines.append(line.joined(separator: " ")) }
    }

    func frame() -> Int? { nil }
}

/// How deep the current thread's stack has been, read by painting: `paint` fills the part
/// below the caller with a pattern, and `measure` finds the lowest byte overwritten since. A
/// frame's bytes that were reserved and never written aren't counted, so the depth can read
/// short by a part of the deepest function's frame.
enum StackUse {
    static let pattern: UInt64 = 0xA5A5_A5A5_A5A5_A5A5
    /// Left unpainted above the bottom, so the scan never reads near the guard page.
    static let floor = 16 << 10

    /// The thread's stack: its lowest address and its size.
    static var stack: (bottom: UInt, size: Int) {
        let size = pthread_get_stacksize_np(pthread_self())
        return (UInt(bitPattern: pthread_get_stackaddr_np(pthread_self())) - UInt(size), size)
    }

    /// Fills the stack from `floor` to 64 KB below the caller with the pattern, the 64 KB left
    /// for this function and the fill's own frames.
    @inline(never) static func paint() {
        var here = 0
        let top = withUnsafeMutablePointer(to: &here) { UInt(bitPattern: $0) } - (64 << 10)
        let start = (stack.bottom + UInt(floor) + 7) & ~7
        let words = Int(top - start) / 8
        UnsafeMutablePointer<UInt64>(bitPattern: start)!.update(repeating: pattern, count: words)
    }

    /// The bytes used at the deepest since `paint`, and the stack's size.
    static func measure() -> (used: Int, size: Int) {
        let (bottom, size) = stack
        var word = UnsafePointer<UInt64>(bitPattern: (bottom + UInt(floor) + 7) & ~7)!
        while word.pointee == pattern { word += 1 }
        return (Int(bottom) + size - Int(bitPattern: word), size)
    }
}

/// The renderer drawing into a small target, its director on music with a kick on every beat
/// at 138 BPM, a step of 0.05 s a frame. `frame` reports nothing; `lastChange` is the
/// director's reason for the latest change of look and the count of changes so far, and
/// `stack` the stack of the thread the last frame ran on.
final class DirectorFrames: RenderBody, @unchecked Sendable {
    let renderer: FlockRenderer
    private let target: MTLTexture
    private var seconds = 0.0
    private(set) var stack: (bottom: UInt, size: Int)?

    init() throws {
        renderer = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 4096)
        renderer.tuning = TuningValues()
        target = try renderer.makeTarget(width: 64, height: 64)
    }

    var lastChange: (reason: LookDirector.Reason, changes: Int) {
        (renderer.director.looks.lastReason, renderer.director.looks.changes)
    }

    func take(_ inputs: [Int]) {}

    func frame() -> Int? {
        stack = StackUse.stack
        seconds += 0.05
        guard let commands = renderer.makeCommandBuffer() else { return nil }
        renderer.encodeFrame(
            into: target, features: Self.beating(seconds), dt: 0.05, headroom: 1, on: commands)
        commands.commit()
        return nil
    }

    /// A kick on every beat at 138 BPM and a bass between, loud, as `DirectorTests.hard`.
    static func beating(_ seconds: Double) -> LiveFeatures {
        let beat = 60.0 / 138
        func pulse(every period: Double, offset: Double = 0) -> Float {
            let since = (seconds - offset).truncatingRemainder(dividingBy: period)
            return since < 0 ? 0 : Float(exp(-since / 0.12))
        }
        let kick = pulse(every: beat)
        let bass = pulse(every: beat, offset: beat / 2)
        var bands = SIMD16<Float>(repeating: 0.7 + 0.05 * pulse(every: beat / 4))
        for band in Orbs.lowBands { bands[band] = min(1, 0.8 + 0.08 * max(kick, bass)) }
        return LiveFeatures(
            bands: bands, level: min(1, 0.93 + 0.04 * kick),
            onsets: SIMD3(
                max(kick, bass), pulse(every: 2 * beat, offset: beat), pulse(every: beat / 4)),
            isTapped: true)
    }
}

@MainActor @Suite struct RenderLoopTests {
    /// Waits, turning main, until `done` or 1 s has passed.
    func wait(until done: () -> Bool) async throws {
        let deadline = Date(timeIntervalSinceNow: 1)
        while !done() && Date() < deadline { try await Task.sleep(for: .milliseconds(1)) }
    }

    /// Holds main for `seconds` without letting it run anything else.
    func blockMain(seconds: Double) {
        Thread.sleep(forTimeInterval: seconds)
    }

    func running<Body: RenderBody>(_ body: Body, every seconds: Double = 0.002) -> (
        RenderLoop<Body>, TimerTicks
    ) {
        let loop = RenderLoop(body: body) { _ in }
        let ticks = TimerTicks(seconds: seconds)
        loop.open()
        ticks.start { loop.tick() }
        return (loop, ticks)
    }

    /// Mutation: `close` leaving the loop open draws on after it.
    @Test func noFrameStartsAfterTheLoopCloses() async throws {
        let body = CountingBody()
        let (loop, ticks) = running(body)
        defer { ticks.stop() }
        try await wait { body.counts.frames >= 3 }
        loop.close()
        loop.sync { _ in }
        let closed = body.counts.frames
        // The ticks go on: the loop alone keeps frames from starting.
        try await Task.sleep(for: .milliseconds(30))
        #expect(body.counts.frames == closed)
        #expect(closed >= 3)
    }

    /// Mutation: frames on the main queue, which the blocked main holds back.
    @Test func framesKeepComingWhileMainIsBlocked() async throws {
        let body = CountingBody()
        let (loop, ticks) = running(body)
        defer {
            ticks.stop()
            loop.close()
        }
        try await wait { body.counts.frames >= 1 }
        let before = body.counts.frames
        blockMain(seconds: 0.05)
        #expect(body.counts.frames - before >= 5)
    }

    /// Mutation: `send` running its work on a concurrent queue tears frames and reorders values.
    @Test func workFromMainArrivesInOrderAndWholeBetweenFrames() async throws {
        let body = CountingBody()
        let (loop, ticks) = running(body)
        defer { ticks.stop() }
        try await wait { body.counts.frames >= 1 }
        for value in 1...200 {
            loop.send { $0.take(value) }
            if value % 20 == 0 { try await Task.sleep(for: .milliseconds(2)) }
        }
        loop.sync { _ in }
        let counts = body.counts
        #expect(counts.frames >= 5)
        #expect(counts.torn == 0)
        #expect(counts.outOfOrder == 0)
    }

    /// Mutation: the restart sent to the frames on its own, as soon as it's heard, reaches the
    /// director before the position's reports.
    @Test func aRestartCrossesWithItsReportsInOrder() async throws {
        let body = InputLog()
        let loop = RenderLoop(body: body) { _ in }
        let follower = SongFollower(
            source: SongSource(map: { _, _ in throw CancellationError() }, position: { nil }),
            clock: { 0 })
        loop.follow(follower)
        let file = URL(fileURLWithPath: "/a.flac")
        follower.follow(path: file.path)
        follower.take(PlayedPosition(seconds: 5, item: 1, url: file, isPlaying: true))
        loop.flush()
        follower.take(PlayedPosition(seconds: 0.5, item: 2, url: file, isPlaying: true))
        try await wait { body.blocks.count == 2 }
        loop.sync { _ in }
        #expect(body.blocks == ["- 5.0", "- R 0.5"])
    }

    /// A map whose sound layers come after its first part reaches the director through
    /// `layered` alone, as `mapped` hears only the first part (ADR 0279). Mutation: `follow`
    /// without the `layered` hookup, or `FlockFrames.take` without the `.layers` case's call.
    @Test func layersHeardLaterReachTheDirector() async throws {
        let renderer = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 4096)
        let frames = FlockFrames(
            renderer: renderer, tier: 0, tuning: TuningValues(), gpuTimes: GPUTimes()
        ) { _ in }
        let loop = RenderLoop(body: frames) { _ in }
        let first = SongStripViewTests.map(drops: [40])
        var whole = first
        whole.layers = SoundLayers(
            drums: SoundLayers.Layer(
                reader: .musicUnderstanding,
                strength: Data(count: SoundLayers.secondCount(durationSeconds: 60)),
                present: [
                    SoundLayers.Stretch(startSeconds: 0, endSeconds: 20),
                    SoundLayers.Stretch(startSeconds: 30, endSeconds: 60),
                ]))
        let follower = SongFollower(
            source: SongSource(
                map: { [first, whole] _, hand in
                    hand(first)
                    try await Task.sleep(nanoseconds: 20_000_000)
                    return whole
                }, position: { nil }), clock: { 0 })
        loop.follow(follower)
        follower.follow(path: "/a.flac")
        // Counted in turns of main, not seconds: the suite's GPU tests run beside it and hold
        // main, and a deadline in wall-clock time runs out first.
        var turns = 0
        while loop.sync({ $0.renderer.director.layers.events == nil }) && turns < 2000 {
            try await Task.sleep(for: .milliseconds(5))
            turns += 1
        }
        #expect(loop.sync { $0.renderer.director.layers.events?.events.count } == 2)
    }

    /// Mutation: `tick` queueing a frame whether or not one is queued backs ticks up behind
    /// slow frames, which then run on after the ticks stop.
    @Test func ticksDuringSlowFramesDontQueueUp() async throws {
        let body = SlowBody(seconds: 0.005)
        let (loop, ticks) = running(body, every: 0.0005)
        defer { loop.close() }
        try await Task.sleep(for: .milliseconds(30))
        ticks.stop()
        let stopped = body.counts.started
        loop.sync { _ in }
        // The frame queued when the ticks stopped starts after; so may one more, for a tick
        // already on its way when they stopped.
        #expect(body.counts.started - stopped <= 2)
        #expect(stopped >= 3)
    }

    /// Mutation: a frame queued before `close` starting after it, the gate not checked again
    /// when the frame starts.
    @Test func closingWhileAFrameDrawsFinishesItAndStartsNoOther() async throws {
        let body = SlowBody(seconds: 0.02)
        let (loop, ticks) = running(body, every: 0.001)
        defer { ticks.stop() }
        try await wait { body.counts.started > body.counts.finished }
        // A tick queues the next frame behind the one drawing.
        try await Task.sleep(for: .milliseconds(3))
        loop.close()
        let closing = body.counts.started
        loop.sync { _ in }
        #expect(body.counts.finished == closing)
        try await Task.sleep(for: .milliseconds(30))
        #expect(body.counts.started == closing)
    }

    /// Mutation: `deliver` taking the report without handing it on.
    @Test func framesReportToMainInOrder() async throws {
        let body = CountingBody()
        let heard = Delivered()
        let three = Arrival()
        let loop = RenderLoop(body: body) { report in
            if !Thread.isMainThread { heard.offMain += 1 }
            heard.reports.append(report)
            if heard.reports.count >= 3 { three.arrive() }
        }
        let ticks = TimerTicks(seconds: 0.002)
        loop.open()
        ticks.start { loop.tick() }
        defer {
            ticks.stop()
            loop.close()
        }
        await three.wait()
        #expect(heard.reports.count >= 3)
        #expect(heard.offMain == 0)
        #expect(zip(heard.reports, heard.reports.dropFirst()).allSatisfy { $0 < $1 })
    }

    /// The deepest frame the director is known to draw, a takeover ended on a phrase's
    /// downbeat while two changes of look still ease (`Director.step`, `onBeat`, `changeLook`,
    /// `LookDirector.change`, the look's shape mix, under `makeUniforms`), leaves at least half
    /// the frames' stack (ADR 0288). In a debug build it takes 492 KB, and any frame 416 KB.
    /// Half is a margin for the paths this run doesn't reach and for what the slices to come
    /// add, with the test failing long before a frame could overflow. Mutations: the frames on
    /// a dispatch queue, whose thread isn't the one `sync` runs on, fail `framesThread`; a
    /// 512 KB stack leaves 44 KB and fails the margin.
    @Test func theDeepestFrameLeavesHalfTheStack() throws {
        let body = try DirectorFrames()
        let loop = RenderLoop(body: body) { _ in }
        loop.open()
        defer { loop.close() }
        loop.sync { _ in StackUse.paint() }
        func draw(_ frames: Int, until done: (DirectorFrames) -> Bool = { _ in false }) -> Bool {
            for _ in 0..<frames {
                loop.tick()
                if loop.sync(done) { return true }
            }
            return false
        }
        // The clock locks on the kick; then two long changes, the second to a takeover, so the
        // gather that ends it mixes three looks' shapes.
        _ = draw(80)
        let base = TuningValues()
        _ = loop.sync {
            $0.renderer.director.changeLook(.hand, over: 30, base: base, among: [.sphere])
        }
        _ = draw(10)
        let before = loop.sync {
            $0.renderer.director.changeLook(
                .hand, over: 30, base: base, takeover: true, among: [.takeover])
            $0.renderer.director.lookBeat = Int.min / 2
            return $0.lastChange.changes
        }
        #expect(loop.sync { $0.renderer.director.looks.look.formation } == .takeover)
        // A phrase is 16 beats, 7 s, 140 frames.
        let gathered = draw(300) {
            $0.lastChange.changes > before && $0.lastChange.reason == .gather
        }
        #expect(gathered, "no gather in 15 s: \(loop.sync { $0.lastChange })")
        let (used, size, framesThread) = loop.sync { body in
            let (used, size) = StackUse.measure()
            return (used, size, body.stack?.bottom == StackUse.stack.bottom)
        }
        print("render stack: \(used) bytes used of \(size), \(size - used) left")
        // Painted and read on the thread the frames ran on.
        #expect(framesThread)
        #expect(size - used >= size / 2, "\(used) bytes used of \(size)")
    }

    /// A frame's own GPU time leaves out the part of its span spent while the frame before was
    /// still on the GPU (ADR 0423), and the count in flight goes up at each commit and down at
    /// each completion. Fails if own is the span, or a completion isn't counted off.
    @Test func aFramesOwnGPUTimeLeavesOutTheFrameBefore() throws {
        let times = GPUTimes()
        #expect(times.committing() == 1)
        #expect(times.committing() == 2)
        times.record(start: 10.000, end: 10.005, at: 10.006)
        times.record(start: 10.003, end: 10.014, at: 10.015)
        let sample = try #require(times.sample)
        #expect(abs(sample.seconds - 0.011) < 1e-9)
        #expect(abs(sample.own - 0.009) < 1e-9)
        #expect(times.committing() == 1)
        times.record(start: 10.020, end: 10.024, at: 10.025)
        #expect(abs((times.sample?.own ?? 0) - 0.004) < 1e-9)
        // A frame in two buffers: the gap between them, a wait for a drawable, isn't in it.
        #expect(times.committing() == 1)
        times.recordScene(start: 10.030, end: 10.036)
        #expect(times.sample?.at == 10.025)
        times.recordTone(start: 10.050, end: 10.051, at: 10.052)
        #expect(abs((times.sample?.own ?? 0) - 0.007) < 1e-9)
        #expect(abs((times.sample?.seconds ?? 0) - 0.007) < 1e-9)
        #expect(times.committing() == 1)
    }
}
