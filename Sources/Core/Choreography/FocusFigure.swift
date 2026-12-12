import Foundation

/// Where the frame's light is, as three numbers over the frame's 32 by 18 cells (99u2's focal
/// point, ADR 0271): the light's Gini index, the share of cells that are dark, and how compact
/// the light is. The live figure reads it from the luminance of the pixels the last pass counts
/// (`WhiteCount`), the corpus from each cell's mean luminance (`LightGrid`), so one picture
/// gives one figure from either. All three are ratios of the cells to each other, so the same picture
/// twice as bright scores the same. A frame with no light has no figure.
package struct FocusFigure: Equatable, Sendable {
    /// The frame's cells: square at 16:9.
    package static let columns = 32
    package static let rows = 18
    package static var cells: Int { columns * rows }
    /// A cell under this share of the mean cell is dark: the live lit share's line too.
    package static let darkOfMean: Float = 0.25
    /// The radius, in cells, about the brightest place that `compact` sums: a quarter of the
    /// frame's height, a disc of about a ninth of the frame.
    package static let radius: Float = 4.5
    /// The Gini index of a picture with somewhere to look: over an even field's 0 and under
    /// one small object alone's, near 1. Measured on three corpus tracks, a wall of sphere
    /// surface and a wash of grain scored 0.21 to 0.25, since the frame's black edge makes even
    /// a wall unequal, and one small crescent alone 0.97 (ADR 0271).
    package static let band: ClosedRange<Float> = 0.4...0.95

    /// How unequal the cells' light is: 0 for an even field, (cells − 1) / cells for one lit
    /// cell. It doesn't change with the light's scale or the number of cells (Hurley and
    /// Rickard's Scaling and Cloning), but it doesn't know where the light is.
    package var gini: Float
    /// The share of cells under `darkOfMean` of the mean cell.
    package var dark: Float
    /// The share of the light within `radius` of the brightest place, the cell whose 3 by 3
    /// block holds the most: what tells one mass from the same cells scattered.
    package var compact: Float

    /// "gini 0.52 dark 0.30 compact 0.41", for the panel and the log.
    package var text: String {
        String(format: "gini %.2f dark %.2f compact %.2f", gini, dark, compact)
    }

    /// The figure of the cells `value` gives, rows from the top, `columns` a row; nil for no
    /// light. It keeps one sorted copy of the cells, as the live figure is worked out on each
    /// count the tone pass reads back.
    package static func of(_ value: (Int) -> Float) -> FocusFigure? {
        let n = cells
        var total: Float = 0
        for index in 0..<n { total += value(index) }
        guard total > 0 else { return nil }
        // The Gini index as the mean absolute difference over twice the mean. Over the cells
        // sorted, the differences of all pairs sum to the sum of (2i − n + 1) times the i-th.
        let sorted = (0..<n).map(value).sorted()
        var differences: Float = 0
        for (index, cell) in sorted.enumerated() { differences += Float(2 * index - n + 1) * cell }
        let gini = differences / (Float(n) * total)
        let least = darkOfMean * total / Float(n)
        var dark = 0
        for index in 0..<n where value(index) < least { dark += 1 }
        var peak = 0
        var most: Float = -1
        for row in 0..<rows {
            for column in 0..<columns {
                var block: Float = 0
                for y in max(row - 1, 0)...min(row + 1, rows - 1) {
                    for x in max(column - 1, 0)...min(column + 1, columns - 1) {
                        block += value(y * columns + x)
                    }
                }
                if block > most { (most, peak) = (block, row * columns + column) }
            }
        }
        let (peakRow, peakColumn) = (peak / columns, peak % columns)
        var near: Float = 0
        for row in 0..<rows {
            for column in 0..<columns {
                let dy = Float(row - peakRow)
                let dx = Float(column - peakColumn)
                if dx * dx + dy * dy <= radius * radius { near += value(row * columns + column) }
            }
        }
        return FocusFigure(gini: gini, dark: Float(dark) / Float(n), compact: near / total)
    }

    /// The figure of the GPU's counters, `cells` of them.
    package static func of(counts: UnsafePointer<UInt32>) -> FocusFigure? {
        of { Float(counts[$0]) }
    }

    /// The figure of a finer grid, `columns` by `rows`, each a whole multiple of the frame's
    /// cells: each frame cell is the sum of the finer cells inside it.
    package static func of(pooling grid: [Float], columns: Int, rows: Int) -> FocusFigure? {
        precondition(
            columns % Self.columns == 0 && rows % Self.rows == 0
                && grid.count == columns * rows,
            "A \(columns) by \(rows) grid doesn't divide into the frame's cells.")
        let (across, down) = (columns / Self.columns, rows / Self.rows)
        var pooled = [Float](repeating: 0, count: cells)
        for row in 0..<rows {
            for column in 0..<columns {
                pooled[row / down * Self.columns + column / across] += grid[row * columns + column]
            }
        }
        return of { pooled[$0] }
    }
}
