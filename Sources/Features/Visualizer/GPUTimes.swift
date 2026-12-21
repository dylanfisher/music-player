import Foundation

/// The GPU time of the last frame, which a command buffer's completion handler records on a
/// Metal thread and the tuning panel reads on the main one, and how many frames are on the GPU.
/// `lock` guards its state, so it's safe to share.
final class GPUTimes: @unchecked Sendable {
    /// A frame's GPU span, from its start to its end; the part of it after the frame before
    /// had ended, its own (ADR 0423), which is the span unless frames overlap; and when its
    /// completion was heard.
    struct Sample {
        var seconds: Double
        var own: Double
        var at: Double
    }

    private let lock = NSLock()
    private var last: Sample?
    private var lastEnd: Double?
    private var inFlight = 0
    private var failure: String?

    /// Counts a frame about to be committed, and returns how many are then on the GPU, it
    /// among them; each is counted off when `record` hears it complete.
    func committing() -> Int {
        lock.withLock {
            inFlight += 1
            return inFlight
        }
    }

    /// Records a frame that ran on the GPU from `start` to `end`, heard complete at `at` on the
    /// clock the view's frames use.
    func record(start: Double, end: Double, at: Double, error: Error? = nil) {
        lock.withLock {
            if let error { failure = "\(error)" }
            inFlight -= 1
            last = Sample(seconds: end - start, own: end - max(start, lastEnd ?? start), at: at)
            lastEnd = end
        }
    }

    /// What a frame's command buffer that ended in an error reported, once, nil after it has
    /// been taken or with none.
    func takeFailure() -> String? {
        lock.withLock {
            defer { failure = nil }
            return failure
        }
    }

    var seconds: Double? { sample?.seconds }

    /// The last frame's times.
    var sample: Sample? {
        lock.withLock { last }
    }
}

/// The GPU time of each of the flock's passes, which `FlockRenderer` records while it's set,
/// each pass on a command buffer of its own (ADR 0251); for the performance clip. `lock`
/// guards `seconds`.
final class PassTimes: @unchecked Sendable {
    private let lock = NSLock()
    private var seconds: [String: [Double]] = [:]

    func record(_ pass: String, _ time: Double) {
        lock.lock()
        seconds[pass, default: []].append(time)
        lock.unlock()
    }

    /// The times recorded since the last call, by pass.
    func drain() -> [String: [Double]] {
        lock.lock()
        defer {
            seconds = [:]
            lock.unlock()
        }
        return seconds
    }
}
