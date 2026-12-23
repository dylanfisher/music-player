import Accelerate
import Foundation

/// How distorted the sound is, and the course of it the map keeps (ADR 0512): distortion fills
/// the mids with harmonics between those of the notes and squashes the peaks, so a reading is
/// the product of three, each 0 to 1:
/// - how full the mids are: their spectral flatness in dB, their power weighted by frequency,
///   which levels out the fall of music's spectrum. A clean chord is a few peaks over nothing;
/// - how squashed the peaks are, by the crest factor of the analysis's window;
/// - how far the mids hold the power over the bass, not hiss, which is as flat as distortion
///   but has most of its power in the highs.
/// Loudness is in none of them: a loud clean chord is as empty as a quiet one. A bright sawtooth
/// line reads as partly distorted, as it is as full as one. It reads the spectrum and window the
/// pass has made already, at every second hop. Values in, values out.
struct DistortionReader {
    /// The mids, in Hz, from over the bass's fundamentals to under the cymbals.
    static let midsHz = 100.0...3500.0
    /// The flatness, in dB, from which the mids count as filled, from not at all to wholly.
    static let flatnessDB: ClosedRange<Float> = -20 ... -8
    /// The crest, in dB, at which the peaks count as squashed whole, and as not at all: a hard
    /// clipped tone's is about 1, noise's and a dense clean mix's about 10.
    static let crestDB: ClosedRange<Float> = 4.5...10
    /// The mids' share of the power over `midsHz`' low end from which it is music's, not hiss,
    /// whose is 0.15.
    static let midsShare: ClosedRange<Float> = 0.25...0.55
    /// The hops from one reading to the next: the windows overlap by three quarters.
    static let everyHops = 2
    /// The share of a second's hops that must be heard for the second to be.
    static let leastHeard: Float = 0.5
    /// The share of the spectrum's power taken as each bin's least, so an empty bin has a log.
    private static let least: Float = 1e-9

    private let bins: Range<Int>
    /// Each bin's number, its frequency's weight, and the mean of their logs.
    private let weights: [Float]
    private let meanLogWeight: Float
    private var scratch: [Float]
    private var hops = 0
    private var values = CourseCollector.Means()
    private var heard = CourseCollector.Means()

    init(rateHz: Double) {
        let binHz = rateHz / Double(LiveAnalyzer.points)
        let first = Int((Self.midsHz.lowerBound / binHz).rounded(.up))
        bins = first..<(Int(Self.midsHz.upperBound / binHz) + 1)
        weights = bins.map(Float.init)
        meanLogWeight = DeepMath.mean(weights.map { log10($0) })
        scratch = [Float](repeating: 0, count: bins.count)
    }

    /// Hears a hop whose `window` of samples has the power spectrum `power`, its middle at
    /// `seconds`; `isHeard` false for silence.
    mutating func add(window: [Float], power: [Float], isHeard: Bool, at seconds: Double) {
        hops += 1
        guard hops % Self.everyHops == 0 else { return }
        heard.add(isHeard ? 1 : 0, at: seconds)
        if isHeard { values.add(distortion(window: window, power: power), at: seconds) }
    }

    /// How distorted one window is, 0 to 1.
    mutating func distortion(window: [Float], power: [Float]) -> Float {
        let count = vDSP_Length(bins.count)
        var (all, over, mids, weighted): (Float, Float, Float, Float) = (0, 0, 0, 0)
        var meanLog: Float = 0
        power.withUnsafeBufferPointer { power in
            let base = power.baseAddress!
            let low = base + bins.lowerBound
            vDSP_sve(base, 1, &all, vDSP_Length(power.count))
            vDSP_sve(low, 1, &over, vDSP_Length(power.count - bins.lowerBound))
            vDSP_sve(low, 1, &mids, count)
            guard over > 0 else { return }
            var floor = all * Self.least
            vDSP_vsadd(low, 1, &floor, &scratch, 1, count)
            vDSP_dotpr(scratch, 1, weights, 1, &weighted, count)
            var length = Int32(bins.count)
            scratch.withUnsafeMutableBufferPointer {
                vvlog10f($0.baseAddress!, $0.baseAddress!, &length)
            }
            vDSP_meanv(scratch, 1, &meanLog, count)
        }
        guard over > 0 else { return 0 }
        let flatness = 10 * (meanLog + meanLogWeight - log10(weighted / Float(bins.count)))
        var (peak, meanSquare): (Float, Float) = (0, 0)
        vDSP_maxmgv(window, 1, &peak, vDSP_Length(window.count))
        vDSP_measqv(window, 1, &meanSquare, vDSP_Length(window.count))
        guard meanSquare > 0 else { return 0 }
        let crest = 10 * log10(peak * peak / meanSquare)
        return SongCharacter.smooth(flatness, Self.flatnessDB)
            * (1 - SongCharacter.smooth(crest, Self.crestDB))
            * SongCharacter.smooth(mids / over, Self.midsShare)
    }

    /// The course of the distortion over a track `durationSeconds` long; nil where nothing is
    /// heard for long.
    func course(durationSeconds: Double) -> Course? {
        let count = SoundLayers.secondCount(durationSeconds: durationSeconds)
        return Course(
            values: values.means(count), heard: heard.means(count).map { $0 >= Self.leastHeard },
            heldSeconds: CourseCollector.heldSeconds, durationSeconds: durationSeconds)
    }
}
