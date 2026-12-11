import Accelerate
import Analysis
import Foundation
import HALOutput

/// A whole track's spectrogram for the reading sheet (ADR 0274): the channels' mean, a Hann
/// window of `windowSeconds` at any rate, zero-padded for its FFT (`WindowedPower`),
/// every `1 / columnsPerSecond` s, so sheets of files at different rates compare; each column's
/// power in
/// `rows` bands spaced evenly in log frequency from `lowestHz` to `highestHz`, as dB against a
/// full-scale sine. Each row holds the loudest bin in it, or the nearest bin to its middle
/// where it is narrower than one.
struct ReadingSpectrogram {
    static let columnsPerSecond = 50.0
    static let rows = 200
    static let lowestHz = 30.0
    static let highestHz = 16_000.0
    /// The window, in seconds: 4,096 samples at 44.1 kHz, so a bass note's partials part.
    static let windowSeconds = 4096 / 44_100.0
    static let readFrames = 8192

    let columns: Int
    /// `columns × rows` levels in dB, column after column, each from the lowest row up.
    let decibels: [Float]
    let durationSeconds: Double

    func level(column: Int, row: Int) -> Float { decibels[column * Self.rows + row] }

    /// The frequency at the bottom of `row`, and at the top of the last at `rows`.
    static func frequencyHz(row: Double) -> Double {
        lowestHz * pow(highestHz / lowestHz, row / Double(rows))
    }

    /// The row `hz` falls in, unclamped.
    static func row(of hz: Double) -> Double {
        Double(rows) * log(hz / lowestHz) / log(highestHz / lowestHz)
    }

    /// The spectrogram of the file at `url`.
    static func make(of url: URL) throws -> ReadingSpectrogram {
        let decoder = try FileDecoder(url: url)
        let rateHz = decoder.fileFormat.mSampleRate
        let channels = Int(decoder.fileFormat.mChannelsPerFrame)
        guard rateHz > 0, channels > 0 else { throw CorpusError.unreadable(url.path) }
        try decoder.setOutputFormat(
            clientFormat(rateHz: rateHz, channels: channels, integer: false))
        let fft = WindowedPower(samples: Int((windowSeconds * rateHz).rounded()))
        let window = fft.samples
        let hop = rateHz / columnsPerSecond
        let bands = Self.bands(points: fft.points, rateHz: rateHz)
        var interleaved = [Float](repeating: 0, count: readFrames * channels)
        var mono = [Float](repeating: 0, count: readFrames)
        // The samples not yet past every window that reads them; the first window is centered
        // on 0 s, so it starts with half a window of silence.
        var pending = [Float](repeating: 0, count: window / 2)
        var consumed = -window / 2
        var power = [Float](repeating: 0, count: fft.points / 2)
        var decibels: [Float] = []
        let expected = Int((Double(decoder.lengthFrames) / rateHz * columnsPerSecond).rounded(.up))
        decibels.reserveCapacity(max(expected, 0) * rows)
        var column = 0
        var read = 0
        var ended = false
        while true {
            if ended, Double(column) >= (Double(read) / rateHz * columnsPerSecond).rounded(.up) {
                break
            }
            let start = Int((Double(column) * hop).rounded()) - window / 2
            if start + window > consumed + pending.count {
                let got = try interleaved.withUnsafeMutableBytes {
                    try Int(decoder.read(into: $0.baseAddress!, frames: UInt32(readFrames)))
                }
                if got == 0 {
                    guard !ended else { throw CorpusError.unreadable(url.path) }
                    ended = true
                    // Silence after the end, so the last columns' windows are whole.
                    pending += [Float](repeating: 0, count: window)
                    continue
                }
                TrackFeatures.mixDown(interleaved, channels: channels, frames: got, into: &mono)
                pending += mono[..<got]
                read += got
                continue
            }
            let offset = start - consumed
            pending.withUnsafeBufferPointer { samples in
                power.withUnsafeMutableBufferPointer {
                    fft.power(of: samples.baseAddress! + offset, into: $0.baseAddress!)
                }
            }
            for band in bands {
                var loudest: Float = 0
                power.withUnsafeBufferPointer {
                    vDSP_maxv(
                        $0.baseAddress! + band.lowerBound, 1, &loudest, vDSP_Length(band.count))
                }
                decibels.append(10 * log10(max(loudest, 1e-12)))
            }
            column += 1
            // Drop what no later window reads.
            let next = Int((Double(column) * hop).rounded()) - window / 2
            if next - consumed > 4 * readFrames {
                pending.removeFirst(next - consumed)
                consumed = next
            }
        }
        guard column > 0 else { throw CorpusError.unreadable(url.path) }
        return ReadingSpectrogram(
            columns: column, decibels: decibels, durationSeconds: Double(read) / rateHz)
    }

    /// The bins each row takes its level from: those whose middles fall in it, or the one
    /// nearest its middle.
    static func bands(points: Int, rateHz: Double) -> [Range<Int>] {
        let binHz = rateHz / Double(points)
        let bins = points / 2
        return (0..<rows).map { row in
            let low = frequencyHz(row: Double(row))
            let high = frequencyHz(row: Double(row + 1))
            let first = Int((low / binHz).rounded(.up))
            let last = min(Int((high / binHz).rounded(.down)), bins - 1)
            if first <= last { return first..<(last + 1) }
            let middle = min(Int((sqrt(low * high) / binHz).rounded()), bins - 1)
            return middle..<(middle + 1)
        }
    }

    /// A Hann window of `samples` samples, zero-padded to `points`, the next power of two at
    /// least twice as long, so the bins are 5.4 Hz apart or closer at any rate and a low note's
    /// lobe is drawn the same at each; and its FFT's power per bin, scaled so a
    /// full-scale sine's peak is 1. Its buffers are made once.
    final class WindowedPower {
        let samples: Int
        let points: Int
        private let log2Points: vDSP_Length
        private let setup: FFTSetup
        private let window: [Float]
        /// The window's sum squared: `vDSP_fft_zrip` returns twice the DFT, and a sine of
        /// amplitude A peaks at A times half the window's sum in the DFT.
        private let fullScalePower: Float
        private var padded: [Float]
        private var real: [Float]
        private var imaginary: [Float]

        init(samples: Int) {
            self.samples = samples
            var points = 2
            while points < 2 * samples { points *= 2 }
            self.points = points
            log2Points = vDSP_Length(points.trailingZeroBitCount)
            guard let setup = vDSP_create_fftsetup(log2Points, FFTRadix(kFFTRadix2)) else {
                preconditionFailure("vDSP couldn't set up an FFT of \(points) points")
            }
            self.setup = setup
            var window = [Float](repeating: 0, count: samples)
            vDSP_hann_window(&window, vDSP_Length(samples), Int32(vDSP_HANN_DENORM))
            self.window = window
            let sum = window.reduce(0, +)
            fullScalePower = sum * sum
            padded = [Float](repeating: 0, count: points)
            real = [Float](repeating: 0, count: points / 2)
            imaginary = [Float](repeating: 0, count: points / 2)
        }

        deinit { vDSP_destroy_fftsetup(setup) }

        /// The power of each of the `points / 2` bins of `samples`' first `self.samples`
        /// samples, windowed and zero-padded, into `power`.
        func power(of samples: UnsafePointer<Float>, into power: UnsafeMutablePointer<Float>) {
            let count = self.samples
            vDSP_vmul(samples, 1, window, 1, &padded, 1, vDSP_Length(count))
            let bins = points / 2
            real.withUnsafeMutableBufferPointer { real in
                imaginary.withUnsafeMutableBufferPointer { imaginary in
                    var split = DSPSplitComplex(
                        realp: real.baseAddress!, imagp: imaginary.baseAddress!)
                    padded.withUnsafeBytes { bytes in
                        vDSP_ctoz(
                            bytes.bindMemory(to: DSPComplex.self).baseAddress!, 2, &split, 1,
                            vDSP_Length(bins))
                    }
                    vDSP_fft_zrip(setup, &split, 1, log2Points, FFTDirection(FFT_FORWARD))
                    // The packed Nyquist bin, which isn't kept.
                    imaginary[0] = 0
                    vDSP_zvmags(&split, 1, power, 1, vDSP_Length(bins))
                }
            }
            var scale = 1 / fullScalePower
            vDSP_vsmul(power, 1, &scale, power, 1, vDSP_Length(bins))
        }
    }
}
