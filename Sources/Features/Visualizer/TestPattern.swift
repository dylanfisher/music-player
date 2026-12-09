import Analysis
import Foundation

/// Features as the live analysis would give them for a track at 120 BPM: a kick on every beat
/// (the low onset), a snare on two and four (the mid), hats on the eighths (the high), the low
/// bands following the kick and the others moving slowly. It runs in phrases of 32 beats whose
/// last 8 are a breakdown, with no kick and the low bands and level down, and whose first beat
/// is the drop, louder (ADR 0246). Its levels are those of the owner's techno, as the live
/// analysis reads it (ADR 0248): the level about 0.8 and the low bands 0.6 to 0.9, falling to
/// about 0.6 and 0.15 in the breakdown, as the swelling reference track's quiet parts do. The tuning panel's test
/// pattern and the clip test both use it (ADR 0245).
enum TestPattern {
    static let beatSeconds = 0.5
    static let pulseSeconds = 0.15
    static let phraseBeats = 32
    static let breakdownBeats = 8

    static func at(_ seconds: Double) -> LiveFeatures {
        func pulse(every period: Double, offset: Double = 0) -> Float {
            let since = (seconds - offset).truncatingRemainder(dividingBy: period)
            return since < 0 ? 0 : Float(exp(-since / pulseSeconds))
        }
        let beat = Int((seconds / beatSeconds).rounded(.down)) % phraseBeats
        let isBreakdown = beat >= phraseBeats - breakdownBeats
        let drop: Float = beat == 0 ? 0.2 : 0
        let kick = isBreakdown ? 0 : pulse(every: beatSeconds)
        let snare = pulse(every: 2 * beatSeconds, offset: beatSeconds)
        let hat = pulse(every: beatSeconds / 2, offset: beatSeconds / 4)
        var bands = SIMD16<Float>.zero
        for index in 0..<16 {
            let band = Float(index)
            let drift = 0.5 + 0.3 * Float(sin(seconds * 0.4 + Double(index) * 0.7))
            switch index {
            case 0..<5:
                bands[index] =
                    isBreakdown ? 0.15 : min(1, 0.6 + drop + 0.3 * kick - 0.03 * band)
            case 5..<11: bands[index] = min(1, drift * 0.8 + 0.3 * snare)
            default: bands[index] = min(1, drift * 0.6 + 0.3 * hat)
            }
        }
        return LiveFeatures(
            bands: bands, level: isBreakdown ? 0.6 : min(1, 0.75 + drop + 0.15 * kick),
            onsets: SIMD3(kick, snare, hat),
            isTapped: true)
    }
}
