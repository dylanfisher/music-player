import Accelerate

/// The 12 pitch classes of a whole file for the deep map's harmony (ADR 0274), from a
/// 4096-point FFT every 2048 samples: at 44.1 kHz a bin is 11 Hz, under a semitone from about
/// 190 Hz, where the live analysis's 1024-point FFT, at 43 Hz a bin, smears a note over the
/// classes beside it. Each spectral peak from `rangeHz` goes to its nearest class, weighed by
/// its magnitude, so a loud bass note doesn't drown the chord.
final class ChromaReader {
    static let points = 4096
    static let stepSamples = 2048
    static let rangeHz = 110.0...2000.0
    /// A peak under this share of the window's largest is noise.
    static let leastPeakShare: Float = 0.01

    private let fft = PowerSpectrum(points: points)
    private var window = [Float](repeating: 0, count: points)
    private var power = [Float](repeating: 0, count: points / 2)
    private var sinceStep = 0
    private let bins: Range<Int>
    private let binHz: Double
    /// With a split, the peaks are read from the harmonic part (ADR 0463), `delaySamples`
    /// late.
    private let split: SpectrumSplit?
    private var magnitudes = [Float](repeating: 0, count: points / 2)

    /// The classes of the last window, each its share of their sum; zeros for silence.
    private(set) var chroma = [Float](repeating: 0, count: 12)

    init(rateHz: Double, splits: Bool = false) {
        binHz = rateHz / Double(Self.points)
        split =
            splits
            ? SpectrumSplit(
                bins: Self.points / 2, binHz: binHz,
                hopSeconds: Double(Self.stepSamples) / rateHz) : nil
        let first = max(1, Int((Self.rangeHz.lowerBound / binHz).rounded(.up)))
        bins = first..<max(first, min(Self.points / 2 - 1, Int(Self.rangeHz.upperBound / binHz)))
    }

    /// How much earlier than its window the chroma's audio is: none without a split.
    var delaySamples: Int { (split?.delayFrames ?? 0) * Self.stepSamples }

    /// Adds the samples that follow the last ones; true when a new window was read.
    func add(_ samples: UnsafeBufferPointer<Float>) -> Bool {
        let count = samples.count
        if count >= Self.points {
            window.withUnsafeMutableBufferPointer {
                $0.baseAddress!.update(
                    from: samples.baseAddress! + count - Self.points, count: Self.points)
            }
        } else {
            window.withUnsafeMutableBufferPointer { window in
                let base = window.baseAddress!
                base.update(from: base + count, count: Self.points - count)
                (base + Self.points - count).update(from: samples.baseAddress!, count: count)
            }
        }
        sinceStep += count
        guard sinceStep >= Self.stepSamples else { return false }
        sinceStep -= Self.stepSamples
        read()
        return true
    }

    private func read() {
        window.withUnsafeBufferPointer { window in
            power.withUnsafeMutableBufferPointer { power in
                fft.power(of: window.baseAddress!, into: power.baseAddress!)
            }
        }
        if let split {
            var count = Int32(power.count)
            vvsqrtf(&magnitudes, power, &count)
            magnitudes.withUnsafeBufferPointer { split.add($0) }
            vDSP_vsq(split.harmonic, 1, &power, 1, vDSP_Length(power.count))
        }
        var largest: Float = 0
        for bin in bins { largest = max(largest, power[bin]) }
        for pitch in 0..<12 { chroma[pitch] = 0 }
        guard largest / fft.fullScalePower > 1e-8 else { return }
        var total: Float = 0
        for bin in bins
        where power[bin] > power[bin - 1] && power[bin] >= power[bin + 1]
            && power[bin] >= Self.leastPeakShare * largest
        {
            let (a, b, c) = (
                log(max(power[bin - 1], 1e-20)), log(max(power[bin], 1e-20)),
                log(max(power[bin + 1], 1e-20))
            )
            let curve = a - 2 * b + c
            let offset = curve < 0 ? min(max(0.5 * (a - c) / curve, -0.5), 0.5) : 0
            let semitones =
                12 * log2((Double(bin) + Double(offset)) * binHz / LiveAnalyzer.middleCHz)
            var pitch = Int(semitones.rounded()) % 12
            if pitch < 0 { pitch += 12 }
            let magnitude = power[bin].squareRoot()
            chroma[pitch] += magnitude
            total += magnitude
        }
        if total > 0 { for pitch in 0..<12 { chroma[pitch] /= total } }
    }
}
