import Dispatch
import Foundation

/// What `RenderLoop` runs: a frame each tick, whose report goes to the main thread.
protocol RenderBody: AnyObject, SendableMetatype {
    associatedtype Report: Sendable
    /// Draws a frame; nil reports nothing.
    func frame() -> Report?
}

/// Runs a body's frames, and the work main sends it, one at a time in the order they were
/// asked for, on `queue` (ADR 0278). A frame is asked for by `tick`, from any thread, while the
/// loop is open; a tick while a frame waits to start is dropped, so a slow frame skips a
/// refresh rather than queueing behind it. Each frame's report waits in a slot until main
/// takes it; a busy main takes only the latest.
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

    /// `delivered` hears each report main takes, on main.
    init(
        body: Body, queue: DispatchQueue = .main,
        delivered: @escaping @MainActor (Body.Report) -> Void
    ) {
        self.body = body
        self.queue = queue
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

    /// Runs `work` on the body after everything asked for before it, and returns at once.
    func send(_ work: @escaping @Sendable (Body) -> Void) {
        // On main, the main queue's frames have all run, so the work runs now, in order with
        // `sync`'s.
        if queue === DispatchQueue.main, Thread.isMainThread { return work(body) }
        queue.async { work(self.body) }
    }

    /// Runs `work` on the body after everything asked for before it, and waits for it: for
    /// opening and closing the window and for the snapshot's still.
    func sync<T>(_ work: (Body) throws -> T) rethrows -> T {
        if queue === DispatchQueue.main {
            dispatchPrecondition(condition: .onQueue(.main))
            return try work(body)
        }
        return try queue.sync { try work(body) }
    }
}
