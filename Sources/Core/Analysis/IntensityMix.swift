/// How intense a moment of a song is, 0 to 1, as the visualizer's intensity measures it live
/// (ADR 0247): the level, the low bands and how dense the onsets are, mixed, scaled between the
/// track's lowest and highest mix, and capped by the mix itself, so the loudest part of a quiet
/// ambient track stays low. The song's map holds it for the whole track (ADR 0249).
enum IntensityMix {
    /// The time the level, the low bands and the onset rate are averaged over.
    static let smoothingSeconds = 3.0
    /// The onsets a second, of all three groups, that count as dense.
    static let denseOnsets: Float = 8
    static let levelShare: Float = 0.45
    static let lowShare: Float = 0.35
    static let onsetShare: Float = 0.2
    /// The mix at which the absolute cap starts to lift, and where it is gone.
    static let quietMix: Float = 0.38
    static let loudMix: Float = 0.62
    /// The cap on the quietest mix: there the track's loudest part reads this much.
    static let quietCeiling: Float = 0.3
    /// The span between the track's lowest and highest at which the range is trusted fully;
    /// below it the value leans on the absolute mix.
    static let trustedSpan: Float = 0.08
    /// Under this level is silence, which the range leaves out.
    static let silentLevel: Float = 0.08

    /// The mix of a level and a low bands' mean on the analysis's 0-to-1 dB scale, and of
    /// onsets a second.
    static func mix(level: Float, low: Float, onsetRate: Float) -> Float {
        levelShare * level + lowShare * low + onsetShare * min(onsetRate / denseOnsets, 1)
    }

    /// `mix` between `lowest` and `highest`, leaning on the absolute mix while the range is
    /// narrow, then capped by the absolute mix.
    static func scaled(_ mix: Float, lowest: Float, highest: Float) -> Float {
        let absolute = min(max((mix - quietMix) / (loudMix - quietMix), 0), 1)
        let ceiling = quietCeiling + (1 - quietCeiling) * absolute
        let span = highest - lowest
        let relative = span > 1e-6 ? min(max((mix - lowest) / span, 0), 1) : absolute
        let trust = min(span / trustedSpan, 1)
        return (relative * trust + absolute * (1 - trust)) * ceiling
    }
}
