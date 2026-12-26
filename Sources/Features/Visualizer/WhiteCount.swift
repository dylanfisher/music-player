import Choreography
import Foundation
import Metal

/// The share of the drawn frame near white, and the share the slow trails light (ADR 0252):
/// the last pass counts one pixel in `stride` by `stride` into `buffer`, spread over `slots`
/// so its atomics don't all meet on one address, and a command buffer's completion handler
/// reads it, so reading never waits on the GPU. The luminance of one pixel in `focusStride` a
/// side, summed into the frame's 32 by 18 cells after the counts, gives the focus figure of
/// the light drawn (99u2, ADR 0271). One count is on the GPU at a time, as in
/// `OccupancyCount`; `lock` guards its state.
final class WhiteCount: @unchecked Sendable {
    /// Every how many pixels a side one is counted, and the counters each value is spread over.
    static let stride = 4
    static let slots = 64
    /// The least seconds from one count to the next: every fourth frame at 120 Hz, every second
    /// at 60.
    static let between: Float = 1.0 / 35
    /// The values counted, each `slots` long: the pixels counted, those near white, those the
    /// slow trails light past `trailLit`, and those past `HighlightRoom.bright`.
    static let values = 4
    /// A counted pixel's luminance, 0 to 1, is added as a whole number of 1/`lightScale`: a
    /// cell of an 8K frame sums under 2,000 pixels, far inside a 32-bit counter.
    static let lightScale: Float = 4096
    /// Each cell's sum is spread over `cellCopies` counters, as the values are over `slots`:
    /// every counted pixel of a cell adding into one address queued them all on it.
    static let cellCopies = 8
    /// Every how many pixels a side one's luminance is summed, a multiple of `stride`.
    static let focusStride = 8
    /// How many of the pixels counted there are for one whose luminance is summed.
    static let focusEvery = (focusStride / stride) * (focusStride / stride)
    /// The counters: the values' slots, then the frame's cells, each's copies side by side.
    static var counters: Int { values * slots + FocusFigure.cells * cellCopies }

    let buffer: MTLBuffer
    private let lock = NSLock()
    private var pending = false
    private weak var carrier: MTLCommandBuffer?
    private var generation = 0
    private var lastWhite: Float?
    private var lastTrails: Float?
    private var lastBright: Float?
    private var lastLight: Float?
    /// The last count's frame cells, and their figure, worked out when first asked for.
    private var cells = [UInt32](repeating: 0, count: FocusFigure.cells)
    private var cellsFresh = false
    /// Whether a count has finished since `newFocus` last gave its figure.
    private var unseen = false
    private var lastFocus: FocusFigure?

    init(device: MTLDevice) throws {
        guard
            let buffer = device.makeBuffer(
                length: Self.counters * MemoryLayout<UInt32>.size,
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
        let counts = buffer.contents().bindMemory(to: UInt32.self, capacity: Self.counters)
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
        lastBright = Float(sums[3]) / Float(sums[0])
        for index in 0..<FocusFigure.cells {
            let first = Self.values * Self.slots + index * Self.cellCopies
            cells[index] = (first..<first + Self.cellCopies).reduce(0) { $0 + counts[$1] }
        }
        let sampled = Self.lightScale * Float(max(sums[0], 1)) / Float(Self.focusEvery)
        lastLight = cells.reduce(0) { $0 + Float($1) } / sampled
        cellsFresh = true
        unseen = true
    }

    /// The focus figure of the light the last frame counted drew, nil before the first or for a
    /// black frame.
    var focus: FocusFigure? {
        lock.lock()
        defer { lock.unlock() }
        return figure()
    }

    /// The focus figure of a count finished since the last call, nil for none or a black
    /// frame: what the director steers by, so it can tell a count that stopped from one that
    /// holds still.
    func newFocus() -> FocusFigure? {
        lock.lock()
        defer { lock.unlock() }
        guard unseen else { return nil }
        unseen = false
        return figure()
    }

    /// The last count's figure, worked out once a count; call holding `lock`.
    private func figure() -> FocusFigure? {
        if cellsFresh {
            lastFocus = cells.withUnsafeBufferPointer { FocusFigure.of(counts: $0.baseAddress!) }
            cellsFresh = false
        }
        return lastFocus
    }

    /// The share of the last frame counted near white, nil before the first.
    var white: Float? {
        lock.lock()
        defer { lock.unlock() }
        return lastWhite
    }

    /// The mean luminance of the last frame counted, 0 to 1, nil before the first.
    var light: Float? { lock.withLock { lastLight } }

    /// The share of the last frame counted past `HighlightRoom.bright`, nil before the first.
    var bright: Float? { lock.withLock { lastBright } }

    /// The share of the last frame counted that the slow trails light, nil before the first.
    var trails: Float? {
        lock.lock()
        defer { lock.unlock() }
        return lastTrails
    }
}
