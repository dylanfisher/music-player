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
