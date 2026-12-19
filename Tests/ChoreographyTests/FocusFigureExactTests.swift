import Testing

@testable import Choreography

/// The focus figure's buffer loops give the figure of the closure-and-range form they replaced
/// to the bit, on counts as the GPU gives them, ties and sums past 2^24 included. Mutation: a
/// block summed in another order, or the first of two equal blocks not kept as the peak.
struct FocusFigureExactTests {
    /// The figure as it was worked out before the buffer loops, the reference.
    static func reference(_ value: (Int) -> Float) -> FocusFigure? {
        let (n, columns, rows) = (FocusFigure.cells, FocusFigure.columns, FocusFigure.rows)
        var total: Float = 0
        for index in 0..<n { total += value(index) }
        guard total > 0 else { return nil }
        let sorted = (0..<n).map(value).sorted()
        var differences: Float = 0
        for (index, cell) in sorted.enumerated() { differences += Float(2 * index - n + 1) * cell }
        let gini = differences / (Float(n) * total)
        let least = FocusFigure.darkOfMean * total / Float(n)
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
        let radius = FocusFigure.radius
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

    @Test func theFigureIsTheReferencesToTheBit() {
        var random = SeededRandom(seed: 41)
        for trial in 0..<300 {
            // Sparse counts with many equal cells, then dense ones whose 3 by 3 sums pass 2^24,
            // where a sum's order changes its rounding.
            let scale: Float = trial % 2 == 0 ? 6 : 8_000_000
            let counts = (0..<FocusFigure.cells).map { _ -> UInt32 in
                let draw = random.next()
                return draw < 0.5 ? 0 : UInt32((draw * scale).rounded(.down))
            }
            let figure = counts.withUnsafeBufferPointer { FocusFigure.of(counts: $0.baseAddress!) }
            let expected = Self.reference { Float(counts[$0]) }
            #expect(figure == expected, "trial \(trial)")
        }
        #expect(FocusFigure.of { _ in 0 } == nil)
    }
}
