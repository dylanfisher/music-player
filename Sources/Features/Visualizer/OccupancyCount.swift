import Choreography
import Foundation
import Metal

/// The occupancy (ADR 0246): the share of the grid's cells inside the sphere that hold
/// particles; and the lit share (ADR 0248), the share of a coarse grid of the frame's cells
/// that hold at least `litOfMean` of the mean particles a frame cell holds, as the camera sees
/// the grid, which shows a black stretch of the frame, or a ball with black around it, that
/// the occupancy can't. The GPU counts both into `buffer` and
/// `screen`, and a command buffer's completion handler
/// reads on a Metal thread, so reading it never waits on the GPU. One count is on the GPU at a
/// time: `begin` refuses while one is, so the handler reads a buffer nothing else writes.
/// `lock` guards `pending`, its carrier and `last`, its only mutable state, so it's safe to share.
final class OccupancyCount: @unchecked Sendable {
    /// The frame's cells for the lit share, the focus figure's cells: square at 16:9, each about two
    /// of the grid's cells across at the default camera, so a gap that shows is counted and a
    /// single particle's cell between others isn't.
    static let screenColumns = FocusFigure.columns
    static let screenRows = FocusFigure.rows
    static var screenCells: Int { screenColumns * screenRows }
    static let litOfMean = FocusFigure.darkOfMean
    /// The bins of the flock's light by distance from the center, out to the grid's half width,
    /// from which the camera's floor takes the flock's reach (`CameraFloor`).
    static let reachBins = 32

    /// The occupied cells, then the first words of the list of the body and of the list of the flocks
    /// that have left it (`PackedFlock`), how many each holds.
    let buffer: MTLBuffer
    static let listBytes = PackedFlock.header * MemoryLayout<UInt32>.size
    static let (bodyOffset, partedOffset) = (
        MemoryLayout<UInt32>.size, MemoryLayout<UInt32>.size + listBytes
    )
    /// The particles in each frame cell, as the GPU adds the grid's cells into them.
    let screen: MTLBuffer
    /// The flock's light in each of `reachBins` shells about the center.
    let radii: MTLBuffer
    /// The flock's light in each of `FocalShell.depthBins` slabs across the view, about its
    /// centre's depth, for the focal shell (ADR 0417).
    let depths: MTLBuffer
    /// The cells whose centers lie inside the sphere, the count's whole.
    let sphereCells: Int
    private let lock = NSLock()
    private var pending = false
    private var last: Float?
    private var lastParted: Float = 0
    private var lastLit: Float?
    private var lastSides: SIMD2<Float>?
    private var lastMiddle: SIMD3<Float>?
    private var lastCells: [Float]?
    private var lastKnot: SIMD3<Float>?
    private var lastMass: SIMD3<Float>?
    private var lastDense: SIMD2<Float>?
    private var lastOffFrame: Float?
    private var lastFigure: SIMD3<Float>?
    private var lastContrast: Float?
    private var lastReach: Float?
    private var lastFog: Float?
    private var lastDepths: [Float]?
    private weak var carrier: MTLCommandBuffer?
    /// The number of the last count begun.
    private var generation = 0

    init(device: MTLDevice, sphereCells: Int) throws {
        guard
            let buffer = device.makeBuffer(
                length: Self.partedOffset + Self.listBytes, options: .storageModeShared)
        else { throw VisualizerError(description: "The GPU couldn't hold the occupancy count.") }
        guard
            let screen = device.makeBuffer(
                length: Self.screenCells * MemoryLayout<UInt32>.size, options: .storageModeShared)
        else { throw VisualizerError(description: "The GPU couldn't hold the lit share's count.") }
        guard
            let radii = device.makeBuffer(
                length: Self.reachBins * MemoryLayout<UInt32>.size, options: .storageModeShared)
        else { throw VisualizerError(description: "The GPU couldn't hold the flock's reach.") }
        guard
            let depths = device.makeBuffer(
                length: FocalShell.depthBins * MemoryLayout<UInt32>.size,
                options: .storageModeShared)
        else { throw VisualizerError(description: "The GPU couldn't hold the flock's depths.") }
        self.depths = depths
        self.buffer = buffer
        self.screen = screen
        self.radii = radii
        self.sphereCells = sphereCells
    }

    /// Zeroes the count for a new one, carried by `commands`, and marks it on the GPU; false
    /// while the last is still there. A last count whose command buffer was dropped without
    /// being committed never finishes, so its buffer gone is taken as done: a committed one
    /// is kept by Metal until its completion handler has run. Returns the count's number, which
    /// `finish` takes, or nil.
    func begin(on commands: MTLCommandBuffer) -> Int? {
        lock.lock()
        defer { lock.unlock() }
        guard !pending || carrier == nil else { return nil }
        pending = true
        carrier = commands
        generation += 1
        memset(buffer.contents(), 0, buffer.length)
        memset(screen.contents(), 0, screen.length)
        memset(radii.contents(), 0, radii.length)
        memset(depths.contents(), 0, depths.length)
        return generation
    }

    /// Reads the count `number` the GPU finished; nothing for one a later `begin` took over
    /// from, whose buffers that `begin` zeroed. `view` is what the frame was seen by, for the
    /// knot (`CameraKnot`); with none there is none.
    func finish(_ number: Int, seen view: CameraKnot.View? = nil) {
        lock.lock()
        let current = number == generation
        lock.unlock()
        guard current else { return }
        let occupied = buffer.contents().load(as: UInt32.self)
        func listed(_ offset: Int) -> Float {
            let words = (buffer.contents() + offset).bindMemory(
                to: UInt32.self, capacity: PackedFlock.header)
            return (0..<PackedFlock.header).reduce(0) { $0 + Float(words[$1]) }
        }
        let parted = listed(Self.partedOffset)
        let partedShare = parted / max(listed(Self.bodyOffset) + parted, 1)
        let flags = screen.contents().bindMemory(to: UInt32.self, capacity: Self.screenCells)
        var total = 0
        for index in 0..<Self.screenCells { total += Int(flags[index]) }
        let least = UInt32(Float(total) / Float(Self.screenCells) * Self.litOfMean)
        var lit = 0
        var halves = SIMD2<Float>.zero
        let bright = Float(total) / Float(Self.screenCells) * WideCanvas.litOfMean
        for index in 0..<Self.screenCells where total > 0 && flags[index] >= max(least, 1) {
            lit += 1
            guard Float(flags[index]) >= bright else { continue }
            if index % Self.screenColumns < Self.screenColumns / 2 {
                halves.x += 1
            } else {
                halves.y += 1
            }
        }
        var middle = SIMD2<Float>.zero
        for index in 0..<Self.screenCells {
            middle +=
                Float(flags[index])
                * SIMD2(
                    (Float(index % Self.screenColumns) + 0.5) / Float(Self.screenColumns) * 2 - 1,
                    (Float(index / Self.screenColumns) + 0.5) / Float(Self.screenRows) * 2 - 1)
        }
        let cells = (0..<Self.screenCells).map { Float(flags[$0]) }
        let knot = view.flatMap {
            CameraKnot.find(cells, across: Self.screenColumns, view: $0, last: self.knot)
        }
        let figure = view.flatMap {
            CameraFigure.middle(cells, across: Self.screenColumns, view: $0)
        }
        let mass = view.flatMap {
            CameraKnot.mass(cells, across: Self.screenColumns, view: $0)
        }
        let dense = view.flatMap { _ in CameraKnot.dense(cells, across: Self.screenColumns) }
        // The contrast: the frame cells' spread over their mean.
        let mean = Float(total) / Float(Self.screenCells)
        var squares: Float = 0
        for index in 0..<Self.screenCells {
            let off = Float(flags[index]) - mean
            squares += off * off
        }
        let contrast = total > 0 ? (squares / Float(Self.screenCells)).squareRoot() / mean : 0
        // The fog (`CameraFloor.fog`): the cells' cube roots' spread over their mean.
        var roots = [Float](repeating: 0, count: Self.screenCells)
        for index in 0..<Self.screenCells { roots[index] = cbrt(Float(flags[index])) }
        let rootMean = roots.reduce(0, +) / Float(Self.screenCells)
        let rootSpread =
            rootMean > 0
            ? (roots.reduce(0) { $0 + ($1 - rootMean) * ($1 - rootMean) }
                / Float(Self.screenCells)).squareRoot() / rootMean : 0
        let shells = radii.contents().bindMemory(to: UInt32.self, capacity: Self.reachBins)
        let reach = CameraFloor.reach(
            of: Array(UnsafeBufferPointer(start: shells, count: Self.reachBins)),
            width: FlockSpace.gridHalfWidth / Float(Self.reachBins))
        let whole = (0..<Self.reachBins).reduce(0) { $0 + Int(shells[$1]) }
        let offFrame = whole > 0 ? 1 - Float(total) / Float(whole) : nil
        let slabs = depths.contents().bindMemory(to: UInt32.self, capacity: FocalShell.depthBins)
        let depthBins = (0..<FocalShell.depthBins).map { Float(slabs[$0]) }
        lock.lock()
        defer { lock.unlock() }
        guard number == generation else { return }
        (lastDepths, lastKnot, lastFigure, lastMass) = (depthBins, knot, figure, mass)
        (lastDense, lastOffFrame) = (dense, offFrame)
        (last, lastParted) = (Float(occupied) / Float(sphereCells), partedShare)
        lastLit = Float(lit) / Float(Self.screenCells)
        lastSides = 2 * halves / Float(Self.screenCells)
        lastMiddle =
            total > 0
            ? SIMD3(
                middle / Float(total),
                depthBins.indices.reduce(0) { $0 + depthBins[$1] * (Float($1) + 0.5) }
                    / Float(total) / Float(depthBins.count) * 2 * FocalShell.depthReach
                    - FocalShell.depthReach) : nil
        (lastContrast, lastCells) = (contrast, mean > 0 ? cells.map { $0 / mean } : nil)
        lastFog = CameraFloor.fog(lit: Float(lit) / Float(Self.screenCells), spread: rootSpread)
        lastReach = reach
        pending = false
    }

    /// The last count's share, or nil before the first is read.
    var share: Float? {
        lock.lock()
        defer { lock.unlock() }
        return last
    }

    /// The share of the flock that had left the body in flocks of its own at the last count
    /// (ADR 0629), 0 for none.
    var parted: Float {
        lock.lock()
        defer { lock.unlock() }
        return lastParted
    }

    /// The last count's share for the body as if none had left it, so that one is no clump for
    /// being smaller; or nil before the first is read.
    var bodyShare: Float? {
        lock.lock()
        defer { lock.unlock() }
        return last.map { min($0 / max(1 - lastParted, Self.leastBody), 1) }
    }

    /// The least of the flock the body is taken to have.
    private static let leastBody: Float = 0.1

    /// The last count's contrast: the spread of the frame cells' particles over their mean,
    /// which reads near 0 for a frame lit evenly, like static, and high for a clump; or nil
    /// before the first is read.
    var contrast: Float? {
        lock.lock()
        defer { lock.unlock() }
        return lastContrast
    }

    /// The last count's reach of the flock, the radius holding `CameraFloor.reachShare` of its
    /// light, or nil before the first is read or for an empty grid.
    var reach: Float? {
        lock.lock()
        defer { lock.unlock() }
        return lastReach
    }

    /// The last count's light by slab across the view (`depths`), or nil before the first is
    /// read.
    var depthBins: [Float]? {
        lock.lock()
        defer { lock.unlock() }
        return lastDepths
    }

    /// The last count's fog (`CameraFloor.fog`), or nil before the first is read.
    var fog: Float? {
        lock.lock()
        defer { lock.unlock() }
        return lastFog
    }

    /// The share of the left and of the right half of the frame in cells that hold at least
    /// `WideCanvas.litOfMean` of the mean, for the wide canvas (ADR 0538).
    var sides: SIMD2<Float>? {
        lock.lock()
        defer { lock.unlock() }
        return lastSides
    }

    /// The middle of the particles in the frame, right and up in frame halves from its own, and
    /// how much further from the eye than the world's middle it is; or nil before the first is
    /// read or for an empty frame.
    var middle: SIMD3<Float>? {
        lock.lock()
        defer { lock.unlock() }
        return lastMiddle
    }

    /// How many particles each cell of the frame held at the last count, over their mean, row by row
    /// from the bottom; or nil before the first is read or for an empty frame.
    var cells: [Float]? {
        lock.lock()
        defer { lock.unlock() }
        return lastCells
    }

    /// Where the last count found the flock denser on one side (`CameraKnot`), off the world's
    /// middle; nil for none.
    var knot: SIMD3<Float>? {
        lock.lock()
        defer { lock.unlock() }
        return lastKnot
    }

    /// The middle of the dense body in the frame (`CameraKnot.mass`), off the world's middle; nil
    /// before the first is read and for an empty frame.
    var mass: SIMD3<Float>? {
        lock.lock()
        defer { lock.unlock() }
        return lastMass
    }

    /// Where that is on the frame, -1 to 1 right and up; nil too with Camera Explore at 0.
    var dense: SIMD2<Float>? {
        lock.lock()
        defer { lock.unlock() }
        return lastDense
    }

    /// The share of the flock off the frame at the last count, or nil before the first is read or for
    /// an empty grid.
    var offFrame: Float? {
        lock.lock()
        defer { lock.unlock() }
        return lastOffFrame
    }

    /// The middle of the figure the flock made on the frame at the last count (`CameraFigure`), which
    /// a talk is looked at by; nil before the first is read, for an empty frame and with Camera
    /// Explore at 0.
    var figure: SIMD3<Float>? {
        lock.lock()
        defer { lock.unlock() }
        return lastFigure
    }

    /// The last count's lit share of the frame, or nil before the first is read.
    var litShare: Float? {
        lock.lock()
        defer { lock.unlock() }
        return lastLit
    }
}
