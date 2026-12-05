import AppKit
import Testing

@testable import Analysis
@testable import Spectrum

private func spectrogram(columns: Int) -> Spectrogram {
    var generator = SystemRandomNumberGenerator()
    return Spectrogram(
        columns: columns,
        cells: (0..<columns * Spectrogram.rows).map { _ in
            UInt8.random(in: 0...255, using: &generator)
        },
        averageDB: [Float](repeating: -50, count: Spectrogram.rows), nyquistHz: 22_050,
        durationSeconds: 60)
}

@Test func theSpectrogramImageHoldsEachCellsColorBytes() throws {
    let spectrogram = spectrogram(columns: 37)
    let image = try #require(SpectrumColors.image(spectrogram))
    let drawn = try #require(image.dataProvider?.data) as Data
    // A cell's four table bytes at its pixel, the lowest row at the bottom.
    let height = Spectrogram.rows
    var expected = [UInt8](repeating: 0, count: 37 * height * 4)
    for column in 0..<37 {
        for row in 0..<height {
            let cell = Int(spectrogram.cells[column * height + row]) * 4
            let pixel = ((height - 1 - row) * 37 + column) * 4
            expected[pixel..<pixel + 4] = SpectrumColors.table[cell..<cell + 4]
        }
    }
    #expect(Array(drawn) == expected)
}

/// Counts the redraws asked for, which a view out of a window doesn't keep.
private final class AxisProbe: FrequencyAxisView {
    var redraws = 0
    override var needsDisplay: Bool {
        get { super.needsDisplay }
        set {
            if newValue { redraws += 1 }
            super.needsDisplay = newValue
        }
    }
}

@MainActor @Test func theAxisRedrawsOnlyWhenWhatItShowsChanges() {
    let view = AxisProbe()
    view.topHz = 48_000
    view.referenceHz = [16_000]
    #expect(view.redraws == 2)
    view.topHz = 48_000
    view.referenceHz = [16_000]
    #expect(view.redraws == 2)
    view.topHz = 96_000
    view.referenceHz = [19_000]
    #expect(view.redraws == 4)
}
