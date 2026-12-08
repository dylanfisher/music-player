import Analysis
import Foundation

/// Features as the live analysis would give them for a steady track at 120 BPM: a kick on
/// every beat (the low onset), a snare on two and four (the mid), hats on the eighths (the
/// high), the low bands following the kick and the others moving slowly. The tuning panel's
/// test pattern and the clip test both use it (ADR 0245).
enum TestPattern {
    static let beatSeconds = 0.5
    static let pulseSeconds = 0.15

    static func at(_ seconds: Double) -> LiveFeatures {
        func pulse(every period: Double, offset: Double = 0) -> Float {
            let since = (seconds - offset).truncatingRemainder(dividingBy: period)
            return since < 0 ? 0 : Float(exp(-since / pulseSeconds))
        }
        let kick = pulse(every: beatSeconds)
        let snare = pulse(every: 2 * beatSeconds, offset: beatSeconds)
        let hat = pulse(every: beatSeconds / 2, offset: beatSeconds / 4)
        var bands = SIMD16<Float>.zero
        for index in 0..<16 {
            let band = Float(index)
            let drift = 0.5 + 0.3 * Float(sin(seconds * 0.4 + Double(index) * 0.7))
            switch index {
            case 0..<5: bands[index] = min(1, 0.45 + 0.5 * kick - 0.03 * band)
            case 5..<11: bands[index] = min(1, drift * 0.8 + 0.3 * snare)
            default: bands[index] = min(1, drift * 0.6 + 0.3 * hat)
            }
        }
        return LiveFeatures(
            bands: bands, level: 0.55 + 0.25 * kick, onsets: SIMD3(kick, snare, hat),
            isTapped: true)
    }
}
