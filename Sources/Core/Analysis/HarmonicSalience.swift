import Accelerate
import Foundation

/// Pitch salience by harmonic summation (Salamon and Gómez 2011, ADR 0261): from one hop's
/// power spectrum, the strongest spectral peaks, each placed between bins by a parabola, add
/// to every pitch they could be a harmonic of, in 10-cent bins. A pitch whose harmonics are
/// all there collects them all, so it outranks each partial alone. The melody reads it with
/// an equal-loudness weighting, which keeps the bass under the tune, and the acid sweep reads
/// the bass's range without one. Its buffers are made once, so a hop allocates nothing.
struct HarmonicSalience {
    /// Bins an octave: 10 cents each.
    static let binsPerOctave = 120
    /// A peak adds to the bins within a semitone of each pitch it could be a harmonic of,
    /// falling off as a squared cosine.
    static let reachBins = 10
    /// Each harmonic counts this much of the one under it.
    static let harmonicWeight: Float = 0.8
    /// The peaks summed: the strongest this many, no further than `peakRangeDB` under the
    /// strongest and over `floorDB`.
    static let mostPeaks = 30
    static let peakRangeDB: Float = 40
    static let floorDB: Float = -90
    /// A peak stands this far over the bins three to six away on either side, as a held
    /// partial does through a 4096-point window and noise's peaks don't.
    static let prominenceDB: Float = 10

    /// The lowest pitch, the first bin's, and how many bins.
    let lowestHz: Double
    let binCount: Int
    let harmonics: Int
    /// Each FFT bin's level in dB under a full-scale sine this hop, up to `lastBin`.
    private(set) var levels: [Float]
    /// The salience of each pitch bin this hop.
    private(set) var values: [Float]
    let binHz: Double
    let lastBin: Int
    private let firstBin: Int
    /// The weighting each FFT bin's level takes, in dB: 0 for none.
    private let weightDB: [Float]
    private var peakBins: [Float]
    private var peakLevels: [Float]
    private var peakCount = 0

    /// `loudnessWeighted` applies the A-weighting, the standard inverse of the 40-phon
    /// equal-loudness contour: about −30 dB at 55 Hz, −11 dB at 220 Hz, 0 at 1 kHz.
    init(
        rateHz: Double, points: Int, lowestHz: Double, binCount: Int, harmonics: Int,
        highestPeakHz: Double, loudnessWeighted: Bool
    ) {
        self.lowestHz = lowestHz
        self.binCount = binCount
        self.harmonics = harmonics
        binHz = rateHz / Double(points)
        firstBin = max(6, Int(lowestHz * 0.97 / binHz))
        lastBin = max(firstBin + 1, min(Int(highestPeakHz / binHz), points / 2 - 7))
        levels = [Float](repeating: -120, count: points / 2)
        values = [Float](repeating: 0, count: binCount)
        weightDB = (0..<(points / 2)).map { bin in
            loudnessWeighted ? Self.aWeightingDB(Double(bin) * rateHz / Double(points)) : 0
        }
        peakBins = [Float](repeating: 0, count: Self.mostPeaks)
        peakLevels = [Float](repeating: 0, count: Self.mostPeaks)
    }

    /// The A-weighting at `hz`, in dB (IEC 61672).
    static func aWeightingDB(_ hz: Double) -> Float {
        guard hz > 0 else { return -200 }
        let f2 = hz * hz
        let numerator = 12194.0 * 12194.0 * f2 * f2
        let denominator =
            (f2 + 20.6 * 20.6) * ((f2 + 107.7 * 107.7) * (f2 + 737.9 * 737.9)).squareRoot()
            * (f2 + 12194.0 * 12194.0)
        return Float(20 * log10(numerator / denominator) + 2.0)
    }

    /// The fractional pitch bin of `hz`.
    func bin(ofHz hz: Double) -> Double {
        Double(Self.binsPerOctave) * log2(hz / lowestHz)
    }

    /// The Hz of fractional pitch bin `bin`.
    func hz(ofBin bin: Double) -> Double {
        lowestHz * pow(2, bin / Double(Self.binsPerOctave))
    }

    /// The level in dB of the strongest of the three FFT bins around `hz`.
    func level(atHz hz: Double) -> Float {
        let bin = Int((hz / binHz).rounded())
        guard bin >= 1, bin < levels.count - 1 else { return -120 }
        return max(levels[bin - 1], levels[bin], levels[bin + 1])
    }

    /// Reads one hop's `power`, as `PowerSpectrum` gives it, into `levels` and `values`.
    mutating func compute(power: UnsafeBufferPointer<Float>, fullScalePower: Float) {
        let count = lastBin + 7
        var scale = 1 / fullScalePower
        var tiny: Float = 1e-12
        var ten: Float = 10
        var count32 = Int32(count)
        levels.withUnsafeMutableBufferPointer { levels in
            let base = levels.baseAddress!
            vDSP_vsmsa(power.baseAddress!, 1, &scale, &tiny, base, 1, vDSP_Length(count))
            vvlog10f(base, base, &count32)
            vDSP_vsmul(base, 1, &ten, base, 1, vDSP_Length(count))
        }
        findPeaks()
        values.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }
        let reach = Float(Self.reachBins)
        for index in 0..<peakCount {
            let amplitude = pow(10, peakLevels[index] / 20)
            let peakHz = Double(peakBins[index]) * binHz
            var weight = amplitude
            for harmonic in 1...harmonics {
                defer { weight *= Self.harmonicWeight }
                let center = Float(bin(ofHz: peakHz / Double(harmonic)))
                guard center > -reach, center < Float(binCount) + reach else { continue }
                let low = max(0, Int((center - reach).rounded(.up)))
                let high = min(binCount - 1, Int((center + reach).rounded(.down)))
                guard low <= high else { continue }
                for target in low...high {
                    let distance = abs(Float(target) - center) / reach
                    let fall = cos(distance * .pi / 2)
                    values[target] += weight * fall * fall
                }
            }
        }
    }

    /// The strongest `mostPeaks` local maxima of the weighted levels, each placed by a
    /// parabola, kept strongest first.
    private mutating func findPeaks() {
        peakCount = 0
        var top: Float = -200
        for bin in firstBin...lastBin { top = max(top, levels[bin] + weightDB[bin]) }
        let least = max(top - Self.peakRangeDB, Self.floorDB)
        for bin in firstBin...lastBin
        where levels[bin] > levels[bin - 1]
            && levels[bin] >= levels[bin + 1]
        {
            let weighted = levels[bin] + weightDB[bin]
            guard weighted >= least, levels[bin] >= Self.floorDB else { continue }
            if peakCount == Self.mostPeaks && weighted <= peakLevels[peakCount - 1] { continue }
            var floor: Float = 0
            for side in 3...6 { floor += levels[bin - side] + levels[bin + side] }
            guard levels[bin] - floor / 8 >= Self.prominenceDB else { continue }
            let (a, b, c) = (levels[bin - 1], levels[bin], levels[bin + 1])
            let curve = a - 2 * b + c
            let offset = curve < 0 ? min(max(0.5 * (a - c) / curve, -0.5), 0.5) : 0
            let peak = weighted - 0.25 * (a - c) * offset
            // Insert in order, dropping the weakest when full.
            var place = min(peakCount, Self.mostPeaks - 1)
            if peakCount < Self.mostPeaks { peakCount += 1 }
            while place > 0 && peakLevels[place - 1] < peak {
                peakLevels[place] = peakLevels[place - 1]
                peakBins[place] = peakBins[place - 1]
                place -= 1
            }
            peakLevels[place] = peak
            peakBins[place] = Float(bin) + offset
        }
    }
}
