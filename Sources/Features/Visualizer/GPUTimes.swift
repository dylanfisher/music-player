import Foundation

/// The GPU time of the last frame, which a command buffer's completion handler records on a
/// Metal thread and the tuning panel reads on the main one. `lock` guards `last`, its only
/// state, so it's safe to share.
final class GPUTimes: @unchecked Sendable {
    private let lock = NSLock()
    private var last: Double?

    func record(_ seconds: Double) {
        lock.lock()
        last = seconds
        lock.unlock()
    }

    var seconds: Double? {
        lock.lock()
        defer { lock.unlock() }
        return last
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
