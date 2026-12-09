import Foundation
import Metal

/// The share of the drawn frame near white, and the share the slow trails light (ADR 0252):
/// the last pass counts one pixel in `stride` by `stride` into `buffer`, spread over `slots`
/// so its atomics don't all meet on one address, and a command buffer's completion handler
/// reads it, so reading never waits on the GPU. One count is on the GPU at a time, as in
/// `OccupancyCount`; `lock` guards its state.
final class WhiteCount: @unchecked Sendable {
    /// Every how many pixels a side one is counted, and the counters each value is spread over.
    static let stride = 4
    static let slots = 64
    /// The values counted, each `slots` long: the pixels counted, those near white, and those
    /// the slow trails light past `trailLit`.
    static let values = 3

    let buffer: MTLBuffer
    private let lock = NSLock()
    private var pending = false
    private weak var carrier: MTLCommandBuffer?
    private var generation = 0
    private var lastWhite: Float?
    private var lastTrails: Float?

    init(device: MTLDevice) throws {
        guard
            let buffer = device.makeBuffer(
                length: Self.values * Self.slots * MemoryLayout<UInt32>.size,
                options: .storageModeShared)
        else { throw VisualizerError(description: "The GPU couldn't hold the white count.") }
        self.buffer = buffer
    }

    /// Zeroes the count for one carried by `commands`; nil while the last is still on the GPU.
    /// A last count whose command buffer was dropped uncommitted counts as done.
    func begin(on commands: MTLCommandBuffer) -> Int? {
        lock.lock()
        defer { lock.unlock() }
        guard !pending || carrier == nil else { return nil }
        pending = true
        carrier = commands
        generation += 1
        memset(buffer.contents(), 0, buffer.length)
        return generation
    }

    /// Reads the count `number` the GPU finished; nothing for one a later `begin` took over.
    func finish(_ number: Int) {
        let counts = buffer.contents().bindMemory(
            to: UInt32.self, capacity: Self.values * Self.slots)
        var sums = [Int](repeating: 0, count: Self.values)
        for value in 0..<Self.values {
            for slot in 0..<Self.slots { sums[value] += Int(counts[value * Self.slots + slot]) }
        }
        lock.lock()
        defer { lock.unlock() }
        guard number == generation else { return }
        pending = false
        guard sums[0] > 0 else { return }
        lastWhite = Float(sums[1]) / Float(sums[0])
        lastTrails = Float(sums[2]) / Float(sums[0])
    }

    /// The share of the last frame counted near white, nil before the first.
    var white: Float? {
        lock.lock()
        defer { lock.unlock() }
        return lastWhite
    }

    /// The share of the last frame counted that the slow trails light, nil before the first.
    var trails: Float? {
        lock.lock()
        defer { lock.unlock() }
        return lastTrails
    }
}
