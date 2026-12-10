import Foundation

/// A flash in a rendered run (ADR 0273): a pair of opposing changes of relative luminance of
/// `FlashFinder.swing` or more, in at least `FlashFinder.cellShare` of the grid's cells at once.
/// The measure is WCAG 2.3.1's, used only to find flashes: whether one is a fault is
/// `FlickerTest`'s to say, from what the director meant.
struct Flash: Equatable {
    /// The first and last frame's seconds the cells' turns fell in, and the frame most turned in.
    var start: Double
    var end: Double
    var peak: Double
    /// The share of the grid's cells that flashed.
    var share: Double
    /// The cells' box, in columns and rows of `LightGrid`, from the top left.
    var left: Int
    var right: Int
    var top: Int
    var bottom: Int
    /// The cells' mean swing, the smaller of each pair's two changes.
    var swing: Float
    /// Whether most cells turned at a peak (a flash of light) rather than a trough (a blink).
    var bright: Bool

    var cells: String { "columns \(left)–\(right), rows \(top)–\(bottom)" }
}

/// Finds flashes in a run's frames, one `LightGrid` at a time, keeping per cell only where its
/// light last turned. A cell flashes when its light rises by `swing` and falls by `swing` again
/// (or falls and rises) within `flashSeconds`, the darker side of each change under
/// `darkerBelow`, as WCAG counts a general flash; the flash is at the turn between them. Cells
/// that flash within a frame of each other, `cellShare` of the grid or more, make one `Flash`.
struct FlashFinder {
    static let swing: Float = 0.10
    static let darkerBelow: Float = 0.80
    /// From the change's start to the second change passing `swing`: a slower pair is a swell,
    /// not a flash.
    static let flashSeconds = 0.5
    /// WCAG's area: a quarter of a 10° field, 341 by 256 of a 1024 by 768 screen, about 2.8% of
    /// a frame seen from the distance it assumes. The cells need not touch.
    static let cellShare = 0.03

    private struct Cell {
        /// 0 until a first change, then +1 rising or −1 falling.
        var direction: Int8 = 0
        var low: Float = .infinity
        var lowFrame = 0
        var high: Float = -.infinity
        var highFrame = 0
        /// Where the change under way started, and its extreme so far.
        var turn: Float = 0
        var turnFrame = 0
        var extreme: Float = 0
        var extremeFrame = 0
    }

    /// The cells that turned at a frame: how many, their box, their swing, and how many at a
    /// peak.
    private struct Turns {
        var count = 0
        var bright = 0
        var swing: Float = 0
        var left = Int.max, right = -1, top = Int.max, bottom = -1
    }

    private let flashFrames: Int
    private var cells = [Cell](repeating: Cell(), count: LightGrid.cells)
    private var turns: [Turns] = []
    private var seconds: [Double] = []

    init(framesPerSecond: Double) {
        flashFrames = max(Int((Self.flashSeconds * framesPerSecond).rounded()), 2)
    }

    /// The frame at `seconds`.
    mutating func add(_ grid: LightGrid, seconds now: Double) {
        let frame = seconds.count
        seconds.append(now)
        turns.append(Turns())
        for index in 0..<min(grid.luminance.count, cells.count) {
            step(index, grid.luminance[index], frame)
        }
    }

    private mutating func step(_ index: Int, _ value: Float, _ frame: Int) {
        var cell = cells[index]
        defer { cells[index] = cell }
        switch cell.direction {
        case 0:
            if value < cell.low { (cell.low, cell.lowFrame) = (value, frame) }
            if value > cell.high { (cell.high, cell.highFrame) = (value, frame) }
            if value - cell.low >= Self.swing {
                cell.direction = 1
                (cell.turn, cell.turnFrame) = (cell.low, cell.lowFrame)
                (cell.extreme, cell.extremeFrame) = (value, frame)
            } else if cell.high - value >= Self.swing {
                cell.direction = -1
                (cell.turn, cell.turnFrame) = (cell.high, cell.highFrame)
                (cell.extreme, cell.extremeFrame) = (value, frame)
            }
        default:
            let rising = cell.direction > 0
            if rising ? value > cell.extreme : value < cell.extreme {
                (cell.extreme, cell.extremeFrame) = (value, frame)
                return
            }
            guard abs(cell.extreme - value) >= Self.swing else { return }
            // The second change passed the swing: the pair turned at the extreme.
            let darker = rising ? max(cell.turn, value) : cell.extreme
            if frame - cell.turnFrame <= flashFrames, darker < Self.darkerBelow {
                let swing = min(abs(cell.extreme - cell.turn), abs(cell.extreme - value))
                note(index, at: cell.extremeFrame, bright: rising, swing: swing)
            }
            cell.direction = rising ? -1 : 1
            (cell.turn, cell.turnFrame) = (cell.extreme, cell.extremeFrame)
            (cell.extreme, cell.extremeFrame) = (value, frame)
        }
    }

    private mutating func note(_ index: Int, at frame: Int, bright: Bool, swing: Float) {
        let x = index % LightGrid.columns
        let y = index / LightGrid.columns
        var at = turns[frame]
        at.count += 1
        at.bright += bright ? 1 : 0
        at.swing += swing
        (at.left, at.right) = (min(at.left, x), max(at.right, x))
        (at.top, at.bottom) = (min(at.top, y), max(at.bottom, y))
        turns[frame] = at
    }

    /// The flashes found, in time order.
    func flashes() -> [Flash] {
        let least = Int((Self.cellShare * Double(LightGrid.cells)).rounded(.up))
        // A frame flashes when the cells turning at a peak, or at a trough, within a frame of it
        // are enough. Peaks and troughs are counted apart, so a cell's turn up and its turn back
        // down a frame later count once.
        func near(_ frame: Int) -> Int {
            let span = max(frame - 1, 0)...min(frame + 1, turns.count - 1)
            let bright = span.reduce(0) { $0 + turns[$1].bright }
            let dark = span.reduce(0) { $0 + turns[$1].count - turns[$1].bright }
            return max(bright, dark)
        }
        var flashes: [Flash] = []
        var frame = 0
        while frame < turns.count {
            guard near(frame) >= least else {
                frame += 1
                continue
            }
            var last = frame
            while last + 1 < turns.count, near(last + 1) >= least { last += 1 }
            let span = max(frame - 1, 0)...min(last + 1, turns.count - 1)
            var sum = Turns()
            var peak = frame
            for at in span {
                let t = turns[at]
                guard t.count > 0 else { continue }
                if t.count > turns[peak].count { peak = at }
                sum.count += t.count
                sum.bright += t.bright
                sum.swing += t.swing
                (sum.left, sum.right) = (min(sum.left, t.left), max(sum.right, t.right))
                (sum.top, sum.bottom) = (min(sum.top, t.top), max(sum.bottom, t.bottom))
            }
            flashes.append(
                Flash(
                    start: seconds[span.lowerBound], end: seconds[span.upperBound],
                    peak: seconds[peak],
                    share: min(
                        Double(max(sum.bright, sum.count - sum.bright)) / Double(LightGrid.cells), 1
                    ),
                    left: sum.left,
                    right: sum.right, top: sum.top, bottom: sum.bottom,
                    swing: sum.swing / Float(max(sum.count, 1)), bright: 2 * sum.bright >= sum.count
                ))
            frame = last + 2
        }
        return flashes
    }
}
