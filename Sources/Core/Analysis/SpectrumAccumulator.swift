import Accelerate

/// The short-time FFT: each window of `points` frames per channel, Hann-windowed, its power
/// averaged over the channels, kept as the spectrogram's cell maxima and summed for the
/// average spectrum.
final class SpectrumAccumulator {
    static let points = 8192
    /// 50% overlap.
    static let hopFrames = points / 2
    /// The bins kept, DC up to just under Nyquist, `binsPerRow` to each row.
    private static let bins = points / 2
    private static let binsPerRow = bins / Spectrogram.rows

    let channels: Int
    /// The windows each column holds the maxima of: enough for the windows the file's stated
    /// length makes to fit the most columns, and doubled whenever more come, as from a VBR
    /// MP3 whose length is an estimate, so the columns always span the whole file.
    private var windowsPerColumn: Int
    /// Scaled so 0 dB is a full-scale sine.
    private let fft = PowerSpectrum(points: points)
    private var binPower = [Float](repeating: 0, count: bins)
    private var framePower = [Float](repeating: 0, count: bins)
    private var rowPower = [Float](repeating: 0, count: Spectrogram.rows)
    private var powerSum = [Float](repeating: 0, count: bins)
    private var cellPower: [Float]
    /// Whether the windows go into `cellPower`, for `spectrogram`. Without it only
    /// `averageRowDB` is kept.
    let keepsSpectrogram: Bool
    private(set) var windows = 0

    init(channels: Int, expectedWindows: Int, keepsSpectrogram: Bool = true) {
        self.channels = channels
        self.keepsSpectrogram = keepsSpectrogram
        let columns = Spectrogram.maximumColumns
        windowsPerColumn = max(1, (expectedWindows + columns - 1) / columns)
        cellPower = [Float](
            repeating: 0, count: keepsSpectrogram ? columns * Spectrogram.rows : 0)
    }

    /// The windows a file of `frames` frames makes: one, zero-padded, when it's shorter than one.
    static func windowCount(frames: Int64) -> Int {
        frames <= Int64(points) ? 1 : Int((frames - Int64(points)) / Int64(hopFrames)) + 1
    }

    /// Adds one window: `samples[channel]` holds `points` frames of each channel.
    func add(_ samples: [[Float]]) {
        vDSP_vclr(&framePower, 1, vDSP_Length(Self.bins))
        for (index, channel) in samples.enumerated() {
            // A channel the same as the one before has its power, still in `binPower`.
            if index > 0 && sameSamples(channel, samples[index - 1]) {
                vDSP_vadd(binPower, 1, framePower, 1, &framePower, 1, vDSP_Length(Self.bins))
                continue
            }
            channel.withUnsafeBufferPointer { samples in
                binPower.withUnsafeMutableBufferPointer { power in
                    fft.power(of: samples.baseAddress!, into: power.baseAddress!)
                }
            }
            vDSP_vadd(binPower, 1, framePower, 1, &framePower, 1, vDSP_Length(Self.bins))
        }
        var scale = 1 / (Float(channels) * fft.fullScalePower)
        vDSP_vsmul(framePower, 1, &scale, &framePower, 1, vDSP_Length(Self.bins))
        vDSP_vadd(framePower, 1, powerSum, 1, &powerSum, 1, vDSP_Length(Self.bins))
        guard keepsSpectrogram else {
            windows += 1
            return
        }
        framePower.withUnsafeBufferPointer { power in
            rowPower.withUnsafeMutableBufferPointer { rows in
                Self.rowMaxima(power.baseAddress!, into: rows.baseAddress!)
            }
        }
        if windows / windowsPerColumn == Spectrogram.maximumColumns { fold() }
        let column = windows / windowsPerColumn
        cellPower.withUnsafeMutableBufferPointer { cells in
            let cell = cells.baseAddress! + column * Spectrogram.rows
            vDSP_vmax(rowPower, 1, cell, 1, cell, 1, vDSP_Length(Spectrogram.rows))
        }
        windows += 1
    }

    /// Each row's maximum of the `binsPerRow` bins of `power` it holds, into `rows`: a strided
    /// pass per bin of a row, as a pass per row is `rows` short calls. A maximum is exact
    /// whatever the order.
    static func rowMaxima(_ power: UnsafePointer<Float>, into rows: UnsafeMutablePointer<Float>) {
        let stride = vDSP_Stride(binsPerRow)
        let count = vDSP_Length(Spectrogram.rows)
        vDSP_vmax(power, stride, power + 1, stride, rows, 1, count)
        for bin in 2..<binsPerRow {
            vDSP_vmax(power + bin, stride, rows, 1, rows, 1, count)
        }
    }

    /// Halves the columns, each new one the maxima of two, for twice the windows a column.
    private func fold() {
        let rows = Spectrogram.rows
        cellPower.withUnsafeMutableBufferPointer { cells in
            let base = cells.baseAddress!
            for column in 0..<Spectrogram.maximumColumns / 2 {
                vDSP_vmax(
                    base + 2 * column * rows, 1, base + (2 * column + 1) * rows, 1,
                    base + column * rows, 1, vDSP_Length(rows))
            }
            let kept = Spectrogram.maximumColumns / 2 * rows
            vDSP_vclr(base + kept, 1, vDSP_Length(cells.count - kept))
        }
        windowsPerColumn *= 2
    }

    /// Each row's average power in dB, from the lowest row up.
    var averageRowDB: [Double] {
        let count = Float(max(1, windows))
        return (0..<Spectrogram.rows).map { row in
            let start = row * Self.binsPerRow
            let mean =
                powerSum[start..<start + Self.binsPerRow].reduce(0, +)
                / Float(Self.binsPerRow) / count
            return decibels(Double(mean))
        }
    }

    /// The spectrogram, as far as the windows reached.
    func spectrogram(nyquistHz: Double, durationSeconds: Double) -> Spectrogram {
        precondition(keepsSpectrogram, "a spectrogram comes only from the windows kept for it")
        let reached = max(1, (windows + windowsPerColumn - 1) / windowsPerColumn)
        let cells = cellPower.prefix(reached * Spectrogram.rows).map {
            Spectrogram.cell(decibels(Double($0)))
        }
        return Spectrogram(
            columns: reached, cells: cells, averageDB: averageRowDB.map(Float.init),
            nyquistHz: nyquistHz, durationSeconds: durationSeconds)
    }
}

/// Whether two windows hold the same bits.
private func sameSamples(_ one: [Float], _ other: [Float]) -> Bool {
    one.withUnsafeBytes { one in
        other.withUnsafeBytes { other in
            one.count == other.count && memcmp(one.baseAddress!, other.baseAddress!, one.count) == 0
        }
    }
}

/// A power ratio in dB, with silence as a level far under any the scale shows.
func decibels(_ power: Double) -> Double {
    10 * log10(max(power, 1e-30))
}
