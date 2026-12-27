import Accelerate

/// How a voice's sound is made, as two readings that run from one end to the other (ADR 0660): how open
/// it is and how noisy. No vowel or consonant is named.
///
/// **Open** is the balance of two ranges: a wide mouth lifts the voice's first resonance from about
/// 300 Hz to 700 Hz and over, so an "ah" is loudest where a hum or an "oo" has little.
/// **Noisy** is the share of the sound over 4 kHz, as far as that is even across its bins, as a hiss is, and
/// no pitch stands out under it: a hat over a sung note leaves the note's harmonics standing.
///
/// Whatever sounds in the band is read, so a reader asks elsewhere whether anyone sings. Buffers are
/// allocated once.
final class VoiceSound {
    static let closedHz = 180.0...520.0
    static let openHz = 600.0...1_500.0
    static let noiseHz = 4_000.0...11_000.0
    /// The open range's share of the two from closed to open, the high share from tone to noise, and
    /// how even its bins are from harmonics to noise, whose own evenness is 0.56 in one frame.
    static let opens: ClosedRange<Float> = 0.15...0.7
    static let hisses: ClosedRange<Float> = 0.08...0.45
    static let evens: ClosedRange<Float> = 0.12...0.4

    private var closedBins = 1..<1
    private var openBins = 1..<1
    private var noiseBins = 1..<1
    private var logs: [Float] = []
    private var openFollow: Float = 0
    private var noiseAttack: Float = 0
    private var noiseRelease: Float = 0

    private(set) var openness: Float = 0
    private(set) var noise: Float = 0

    func configure(binHz: Double, bins: Int, hopSeconds: Double) {
        func within(_ range: ClosedRange<Double>) -> Range<Int> {
            let first = min(max(1, Int((range.lowerBound / binHz).rounded(.up))), bins)
            return first..<max(first, min(bins, Int(range.upperBound / binHz) + 1))
        }
        (closedBins, openBins, noiseBins) = (
            within(Self.closedHz), within(Self.openHz), within(Self.noiseHz)
        )
        logs = [Float](repeating: 0, count: noiseBins.count)
        func follow(_ seconds: Double) -> Float { Float(exp(-hopSeconds / seconds)) }
        (openFollow, noiseAttack, noiseRelease) = (follow(0.05), follow(0.012), follow(0.04))
        reset()
    }

    func reset() { (openness, noise) = (0, 0) }

    /// Hears one hop's `power`, whose voice band holds `voice` and has a pitch as far as `tonality`.
    func update(
        _ power: UnsafeBufferPointer<Float>, voice: Float, tonality: Float, isHeard: Bool
    ) {
        func sum(_ bins: Range<Int>) -> Float {
            var sum: Float = 0
            vDSP_sve(power.baseAddress! + bins.lowerBound, 1, &sum, vDSP_Length(bins.count))
            return sum
        }
        let (low, high, hiss) = (sum(closedBins), sum(openBins), sum(noiseBins))
        // A hiss alone may leave the voice's own band nearly empty.
        guard isHeard || hiss > voice, low + high > 1e-20 else {
            openness *= openFollow
            noise *= noiseRelease
            return
        }
        let open = smoothstep(Self.opens.lowerBound, Self.opens.upperBound, high / (low + high))
        openness = open + (openness - open) * openFollow
        let share = hiss / max(hiss + voice, 1e-20)
        let heard =
            smoothstep(Self.hisses.lowerBound, Self.hisses.upperBound, share)
            * smoothstep(Self.evens.lowerBound, Self.evens.upperBound, evenness(power, hiss))
            * (1 - min(max(tonality, 0), 1))
        noise = heard + (noise - heard) * (heard > noise ? noiseAttack : noiseRelease)
    }

    /// The geometric mean of the high bins over their mean: 1 for even ones, near 0 for harmonics.
    private func evenness(_ power: UnsafeBufferPointer<Float>, _ sum: Float) -> Float {
        guard !logs.isEmpty, sum > 1e-20 else { return 0 }
        let count = vDSP_Length(logs.count)
        var tiny: Float = 1e-20
        vDSP_vsadd(power.baseAddress! + noiseBins.lowerBound, 1, &tiny, &logs, 1, count)
        var length = Int32(logs.count)
        logs.withUnsafeMutableBufferPointer { vvlogf($0.baseAddress!, $0.baseAddress!, &length) }
        var mean: Float = 0
        vDSP_meanv(logs, 1, &mean, count)
        return exp(mean) / (sum / Float(logs.count))
    }
}
