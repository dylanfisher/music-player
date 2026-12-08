import Foundation
import Metal

/// The occupancy (ADR 0246): the share of the grid's cells inside the sphere that hold
/// particles, which the GPU counts into `buffer` and a command buffer's completion handler
/// reads on a Metal thread, so reading it never waits on the GPU. One count is on the GPU at a
/// time: `begin` refuses while one is, so the handler reads a buffer nothing else writes.
/// `lock` guards `pending` and `last`, its only mutable state, so it's safe to share.
final class OccupancyCount: @unchecked Sendable {
    let buffer: MTLBuffer
    /// The cells whose centers lie inside the sphere, the count's whole.
    let sphereCells: Int
    private let lock = NSLock()
    private var pending = false
    private var last: Float?

    init(device: MTLDevice, sphereCells: Int) throws {
        guard
            let buffer = device.makeBuffer(
                length: MemoryLayout<UInt32>.size, options: .storageModeShared)
        else { throw VisualizerError(description: "The GPU couldn't hold the occupancy count.") }
        self.buffer = buffer
        self.sphereCells = sphereCells
    }

    /// Zeroes the count for a new one and marks it on the GPU; false while the last is still
    /// there.
    func begin() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard !pending else { return false }
        pending = true
        buffer.contents().storeBytes(of: 0, as: UInt32.self)
        return true
    }

    /// Reads the count the GPU finished.
    func finish() {
        let occupied = buffer.contents().load(as: UInt32.self)
        lock.lock()
        last = Float(occupied) / Float(sphereCells)
        pending = false
        lock.unlock()
    }

    /// The last count's share, or nil before the first is read.
    var share: Float? {
        lock.lock()
        defer { lock.unlock() }
        return last
    }
}
