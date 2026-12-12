import Foundation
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
}
