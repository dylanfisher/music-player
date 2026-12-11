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
/// asked for, on a serial queue of its own at user-interactive quality of service (ADR 0278).
/// Nothing on the main thread can hold a frame back, and a frame waiting for a drawable never
/// holds main. A frame is asked for by `tick`, from any thread, while the
/// loop is open; a tick while a frame waits to start is dropped, so a slow frame skips a
/// refresh rather than queueing behind it. Each frame's report waits in a slot until main
/// takes it; a busy main takes only the latest. What main posts for the body crosses in the
/// order main posted it, everything posted in one turn of main as one block, so no frame falls
/// between inputs main produced together.
///
/// Unchecked Sendable: `body` is touched only in blocks on `queue`, a serial queue, and `lock`
/// guards the rest of the state; no frame runs under it.
final class RenderLoop<Body: RenderBody>: @unchecked Sendable {
    private let queue: DispatchQueue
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
        queue = DispatchQueue(label: "Visualizer.frames", qos: .userInteractive)
        self.delivered = delivered
    }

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
    func sync<T>(_ work: (Body) throws -> T) rethrows -> T {
        try queue.sync { try work(body) }
    }
}
