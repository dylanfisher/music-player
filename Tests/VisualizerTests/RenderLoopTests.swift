import Foundation
import Testing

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

    func running(_ body: CountingBody) -> (RenderLoop<CountingBody>, TimerTicks) {
        let loop = RenderLoop(body: body) { _ in }
        let ticks = TimerTicks(seconds: 0.002)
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
}
