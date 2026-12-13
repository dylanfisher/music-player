import Dispatch
import Foundation

/// What `RenderLoop` runs: a frame each tick, whose report goes to the main thread, and the
/// inputs main posts it.
protocol RenderBody: AnyObject, SendableMetatype {
    associatedtype Input: Sendable
    associatedtype Report: Sendable
    /// Takes what main posted, in the order main posted it.
    func take(_ inputs: [Input])
    /// Draws a frame; nil reports nothing.
    func frame() -> Report?
}

/// Runs a body's frames, and the work main sends it, one at a time in the order they were
/// asked for, on a thread of its own at user-interactive quality of service (ADR 0278), with
/// a stack of `stackBytes` (ADR 0288).
/// Nothing on the main thread can hold a frame back, and a frame waiting for a drawable never
/// holds main. A frame is asked for by `tick`, from any thread, while the
/// loop is open; a tick while a frame waits to start is dropped, so a slow frame skips a
/// refresh rather than queueing behind it. Each frame's report waits in a slot until main
/// takes it; a busy main takes only the latest. What main posts for the body crosses in the
/// order main posted it, everything posted in one turn of main as one block, so no frame falls
/// between inputs main produced together.
///
/// Unchecked Sendable: `body` is touched only in blocks on `queue`, which runs one at a time,
/// and `lock` guards the rest of the state; no frame runs under it.
final class RenderLoop<Body: RenderBody>: @unchecked Sendable {
    /// The frames' stack, as the main thread's. A dispatch queue's thread has 512 KB, and in a
    /// debug build every frame takes 416 KB of it and a beat that changes the look 492 KB
    /// (ADR 0288).
    static var stackBytes: Int { 8 << 20 }

    private let queue: FrameQueue
    private let body: Body
    private let delivered: @MainActor (Body.Report) -> Void
    private let lock = NSLock()
    private var isOpen = false
    private var frameQueued = false
    private var report: Body.Report?
    private var reportQueued = false
    /// What main posted and hasn't sent yet.
    @MainActor private var posted: [Body.Input] = []
    @MainActor private var flushQueued = false

    /// `delivered` hears each report main takes, on main.
    init(body: Body, delivered: @escaping @MainActor (Body.Report) -> Void) {
        self.body = body
        queue = FrameQueue(name: "Visualizer.frames", stackBytes: Self.stackBytes)
        self.delivered = delivered
    }

    deinit { queue.stop() }

    /// Lets ticks start frames.
    func open() {
        lock.withLock { isOpen = true }
    }

    /// Stops ticks from starting frames, and drops a frame queued and not yet started; one
    /// already drawing finishes.
    func close() {
        lock.withLock { isOpen = false }
    }

    /// Asks for a frame, unless one is queued or the loop is closed.
    func tick() {
        let due = lock.withLock {
            guard isOpen, !frameQueued else { return false }
            frameQueued = true
            return true
        }
        if due { queue.async { self.drawFrame() } }
    }

    private func drawFrame() {
        let open = lock.withLock {
            frameQueued = false
            return isOpen
        }
        guard open, let made = body.frame() else { return }
        let post = lock.withLock {
            report = made
            defer { reportQueued = true }
            return !reportQueued
        }
        if post { DispatchQueue.main.async { MainActor.assumeIsolated { self.deliver() } } }
    }

    @MainActor private func deliver() {
        let taken = lock.withLock {
            reportQueued = false
            defer { report = nil }
            return report
        }
        if let taken { delivered(taken) }
    }

    /// Queues `input` for the body behind everything posted before it. It crosses at the next
    /// `flush`, or at the end of main's turn.
    @MainActor func post(_ input: Body.Input) {
        posted.append(input)
        guard !flushQueued else { return }
        flushQueued = true
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                self.flushQueued = false
                self.flush()
            }
        }
    }

    /// Sends what was posted, as one block, after everything asked for before it.
    @MainActor func flush() {
        guard !posted.isEmpty else { return }
        let inputs = posted
        posted = []
        queue.async { self.body.take(inputs) }
    }

    /// Runs `work` on the body after everything asked for before it, and returns at once.
    func send(_ work: @escaping @Sendable (Body) -> Void) {
        queue.async { work(self.body) }
    }

    /// Runs `work` on the body after everything asked for before it, and waits for it: for
    /// opening and closing the window and for the snapshot's still.
    func sync<T, Failure: Error>(_ work: (Body) throws(Failure) -> T) throws(Failure) -> T {
        try queue.sync { () throws(Failure) -> T in try work(body) }
    }
}

/// Blocks run one at a time in the order they were queued, on a thread of their own at
/// user-interactive quality of service with a stack of `stackBytes`: a serial dispatch queue
/// with a stack of a chosen size, which GCD doesn't offer. The thread ends once `stop` is
/// called and the blocks queued before it have run.
///
/// Unchecked Sendable: `condition` guards `blocks` and `stopped`, and `thread` is set before
/// the thread starts.
private final class FrameQueue: @unchecked Sendable {
    private let condition = NSCondition()
    private var blocks: [@Sendable () -> Void] = []
    private var stopped = false
    /// Weak: the thread holds this queue until it ends.
    private weak var thread: Thread?

    init(name: String, stackBytes: Int) {
        let thread = Thread { [self] in run() }
        thread.name = name
        thread.stackSize = stackBytes
        thread.qualityOfService = .userInteractive
        self.thread = thread
        thread.start()
    }

    func async(_ block: @escaping @Sendable () -> Void) {
        condition.withLock {
            blocks.append(block)
            condition.signal()
        }
    }

    /// Runs `work` after everything queued before it, and waits for it.
    func sync<T, Failure: Error>(_ work: () throws(Failure) -> T) throws(Failure) -> T {
        precondition(Thread.current !== thread, "sync from the frames' own thread waits forever")
        let outcome: Result<T, Failure> = withoutActuallyEscaping(work) { work in
            // Read and cleared by the block before `done.signal()`: the semaphore orders it.
            nonisolated(unsafe) var pending: (() throws(Failure) -> T)? = work
            // Written before `done.signal()`, read after `done.wait()`: the semaphore orders it.
            nonisolated(unsafe) var outcome: Result<T, Failure>?
            let done = DispatchSemaphore(value: 0)
            async {
                outcome = Result { () throws(Failure) -> T in try pending!() }
                // The block outlives this call in the thread's batch, and `work` mustn't.
                pending = nil
                done.signal()
            }
            done.wait()
            return outcome!
        }
        return try outcome.get()
    }

    func stop() {
        condition.withLock {
            stopped = true
            condition.signal()
        }
    }

    private func run() {
        while let batch = next() {
            // Each block in its own pool: the thread never returns to drain one, and a frame's
            // drawable and command buffer are autoreleased.
            for block in batch { autoreleasepool { block() } }
        }
    }

    /// The blocks queued since the last batch, waiting for one; nil once stopped with none.
    private func next() -> [@Sendable () -> Void]? {
        condition.withLock {
            while blocks.isEmpty && !stopped { condition.wait() }
            guard !blocks.isEmpty else { return nil }
            defer { blocks = [] }
            return blocks
        }
    }
}
