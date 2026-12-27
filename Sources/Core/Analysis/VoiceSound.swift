import Accelerate

/// How a voice's sound is made, as two readings that run from one end to the other (ADR 0660): how open
/// it is and how noisy. No vowel or consonant is named.
///
/// **Open** is the balance of two ranges: a wide mouth lifts the voice's first resonance from about
/// 300 Hz to 700 Hz and over, so an "ah" is loudest where a hum or an "oo" has little. Where the middle
/// lies is the singer's and the mix's, so it follows what sounded over the last seconds, part of the way.
/// **Noisy** is the share of the sound over 4 kHz, as far as that is even from bin to bin, as a hiss is. An
/// "s" leaves the voice's band almost empty, where a snare or a hat over a sung note doesn't.
///
/// Whatever sounds in the band is read, so a reader asks elsewhere whether anyone sings. Buffers are
/// allocated once.
final class VoiceSound {
    static let closedHz = 180.0...520.0
    static let openHz = 600.0...1_500.0
    static let noiseHz = 4_000.0...11_000.0
    /// The log of the open range's power over the closed one's at which a sound is half open: where it
    /// starts, how far it may follow the sound, over how long, and how far each side is wholly closed or open.
    static let middle: Float = -0.44
    static let middleReach: Float = 1.3
    static let middleSeconds = 6.0
    static let openWidth: Float = 1.7
    /// The high share from tone to noise, and how even its bins are from harmonics to noise, whose own
    /// evenness is 0.56 in one frame. Read in stretches this wide, since a real hiss has a slope.
    static let hisses: ClosedRange<Float> = 0.5...0.9
    static let evens: ClosedRange<Float> = 0.2...0.42
    static let evenHz = 500.0

    private var closedBins = 1..<1
    private var openBins = 1..<1
    private var noiseBins = 1..<1
    private var logs: [Float] = []
    private var evenBins = 1
    private var middle = VoiceSound.middle
    private var middleFollow: Float = 0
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
        evenBins = max(2, Int((Self.evenHz / binHz).rounded()))
        func follow(_ seconds: Double) -> Float { Float(exp(-hopSeconds / seconds)) }
        (openFollow, noiseAttack, noiseRelease) = (follow(0.05), follow(0.012), follow(0.04))
        middleFollow = follow(Self.middleSeconds)
        reset()
    }

    func reset() { (openness, noise, middle) = (0, 0, Self.middle) }

    /// Hears one hop's `power`, whose voice band holds `voice`.
    func update(_ power: UnsafeBufferPointer<Float>, voice: Float, isHeard: Bool) {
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
        let balance = log(max(high, 1e-20) / max(low, 1e-20))
        if isHeard {
            middle = min(
                max(balance + (middle - balance) * middleFollow, Self.middle - Self.middleReach),
                Self.middle + Self.middleReach)
        }
        let open = smoothstep(middle - Self.openWidth, middle + Self.openWidth, balance)
        openness = open + (openness - open) * openFollow
        let share = hiss / max(hiss + voice, 1e-20)
        let heard =
            smoothstep(Self.hisses.lowerBound, Self.hisses.upperBound, share)
            * smoothstep(Self.evens.lowerBound, Self.evens.upperBound, evenness(power, hiss))
        noise = heard + (noise - heard) * (heard > noise ? noiseAttack : noiseRelease)
    }

    /// The geometric mean of each stretch of the high bins over their mean, weighed by its power: 0.56 for
    /// a hiss, near 0 for harmonics.
    private func evenness(_ power: UnsafeBufferPointer<Float>, _ sum: Float) -> Float {
        guard !logs.isEmpty, sum > 1e-20 else { return 0 }
        var tiny: Float = 1e-20
        vDSP_vsadd(
            power.baseAddress! + noiseBins.lowerBound, 1, &tiny, &logs, 1, vDSP_Length(logs.count))
        var length = Int32(logs.count)
        var even: Float = 0
        logs.withUnsafeMutableBufferPointer { logs in
            vvlogf(logs.baseAddress!, logs.baseAddress!, &length)
            for start in stride(from: 0, to: logs.count, by: evenBins) {
                let count = min(evenBins, logs.count - start)
                var mean: Float = 0
                vDSP_meanv(logs.baseAddress! + start, 1, &mean, vDSP_Length(count))
                even += exp(mean) * Float(count)
            }
        }
        return even / sum
    }
}
