import Foundation
import Testing

@testable import Choreography
@testable import VisualizerCorpus

/// The focus figure (99u2, ADR 0271): an even field at one end, one small object alone at the
/// other, a mass with a centre in the band between, the same at any brightness, and the same
/// from the live count's cells as from the corpus's light grid.
struct FocusFigureTests {
    static let (columns, rows) = (FocusFigure.columns, FocusFigure.rows)

    /// The frame's cells with `value` at each column and row.
    static func cells(_ value: (Int, Int) -> Float) -> [Float] {
        (0..<rows).flatMap { row in (0..<columns).map { value($0, row) } }
    }

    static func figure(_ cells: [Float]) throws -> FocusFigure {
        try #require(FocusFigure.of { cells[$0] })
    }

    /// A mass about a centre off the frame's middle, a third of the frame's height across, over
    /// a dim haze of a fiftieth of its peak.
    static let mass = cells { column, row in
        let (dx, dy) = (Float(column) - 20, Float(row) - 7)
        return exp(-(dx * dx + dy * dy) / (2 * 3 * 3)) + 0.02
    }

    @Test func anEvenFieldScoresAtTheLowEnd() throws {
        let even = try Self.figure(Self.cells { _, _ in 5 })
        #expect(even.gini == 0)
        #expect(even.dark == 0)
        #expect(even.gini < FocusFigure.band.lowerBound)
        // The disc about the first cell holds only its share of an even frame.
        #expect(even.compact < 0.15, "\(even)")
        #expect(FocusFigure.of { _ in 0 } == nil)
    }

    @Test func oneSmallBrightObjectAloneScoresAtTheHighEnd() throws {
        let object = try Self.figure(
            Self.cells { column, row in (10...11).contains(column) && (4...5).contains(row) ? 9 : 0
            }
        )
        #expect(object.gini > FocusFigure.band.upperBound, "\(object)")
        #expect(object.dark > 0.99)
        #expect(object.compact == 1)
    }

    @Test func aMassWithACentreScoresInTheBand() throws {
        let mass = try Self.figure(Self.mass)
        #expect(FocusFigure.band.contains(mass.gini), "\(mass)")
        #expect(mass.compact > 0.5, "\(mass)")
        #expect(mass.dark > 0.3 && mass.dark < 0.95, "\(mass)")
    }

    @Test func brightnessChangesNothing() throws {
        let dim = try Self.figure(Self.mass)
        let bright = try Self.figure(Self.mass.map { $0 * 1000 })
        #expect(abs(dim.gini - bright.gini) < 1e-4)
        #expect(dim.dark == bright.dark)
        #expect(abs(dim.compact - bright.compact) < 1e-4)
    }

    /// One histogram, clumped and scattered: only the compactness tells them apart.
    @Test func clumpedAndScatteredDifferOnlyInCompactness() throws {
        let lit = Set((0..<16).map { 6 * Self.columns + 14 + $0 % 4 + $0 / 4 * Self.columns })
        let clumped = try Self.figure(
            Self.cells { column, row in lit.contains(row * Self.columns + column) ? 4 : 0.1 })
        // The same sixteen bright cells spread over the frame.
        let spread = Set((0..<16).map { $0 * 37 % FocusFigure.cells })
        let scattered = try Self.figure(
            Self.cells { column, row in spread.contains(row * Self.columns + column) ? 4 : 0.1 })
        #expect(abs(clumped.gini - scattered.gini) < 1e-4)
        #expect(clumped.dark == scattered.dark)
        #expect(clumped.compact > scattered.compact + 0.3, "\(clumped) \(scattered)")
    }

    /// A picture of particle counts at the corpus's 64 by 36, summed into the frame's cells as
    /// the GPU sums them, gives the live figure; read as the corpus's light grid it gives the
    /// same.
    @Test func theLiveCountAndTheCorpusGridAgree() throws {
        let (columns, rows) = (LightGrid.columns, LightGrid.rows)
        let fine: [UInt32] = (0..<(columns * rows)).map { index in
            let (dx, dy) = (Float(index % columns) - 40, Float(index / columns) - 12)
            return UInt32(400 * exp(-(dx * dx + dy * dy) / 50)) + UInt32(index * 7 % 5)
        }
        var counts = [UInt32](repeating: 0, count: FocusFigure.cells)
        for (index, count) in fine.enumerated() {
            let (column, row) = (index % columns, index / columns)
            counts[row / 2 * FocusFigure.columns + column / 2] += count
        }
        let live = try #require(
            counts.withUnsafeBufferPointer { FocusFigure.of(counts: $0.baseAddress!) })
        let grid = LightGrid(luminance: fine.map { Float($0) }, lit: 0, white: 0)
        #expect(grid.focusFigure == live)
        #expect(FocusFigure.band.contains(live.gini), "\(live)")
    }
}
