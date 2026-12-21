/// How intense a moment of a song is, 0 to 1, as the visualizer's intensity measures it live
/// (ADR 0247): the level, the low bands and how dense the onsets are, mixed, scaled between the
/// track's lowest and highest mix, and capped by the mix itself, so the loudest part of a quiet
/// ambient track stays low. The song's map holds it for the whole track (ADR 0249).
package enum IntensityMix {
    /// The time the level, the low bands and the onset rate are averaged over.
    package static let smoothingSeconds: Float = 3
    /// The onsets a second, of all three groups, that count as dense.
    static let denseOnsets: Float = 8
    /// The onsets weigh as much as the level: the owner's ambient tracks are as loud as the
    /// rest and only their onsets tell them apart (ADR 0248).
    static let levelShare: Float = 0.35
    static let lowShare: Float = 0.3
    static let onsetShare: Float = 0.35
    /// The mix at which the absolute cap starts to lift, and where it is gone: the owner's
    /// ambient tracks mix about 0.5 and 0.62, the swelling one 0.47 in its quiet parts to 0.75, and
    /// hard techno about 0.94.
    static let quietMix: Float = 0.55
    static let loudMix: Float = 0.75
    /// The cap on the quietest mix: there the track's loudest part reads this much.
    static let quietCeiling: Float = 0.3
    /// The span between the track's lowest and highest at which the range is trusted fully;
    /// below it the value leans on the absolute mix.
    static let trustedSpan: Float = 0.08
    /// Under this level is silence, which the range leaves out and the live cues wait out.
    package static let silentLevel: Float = 0.08

    /// The mix of a level and a low bands' mean on the analysis's 0-to-1 dB scale, and of
    /// onsets a second.
    package static func mix(level: Float, low: Float, onsetRate: Float) -> Float {
        levelShare * level + lowShare * low + onsetShare * min(onsetRate / denseOnsets, 1)
    }

    /// How loud `mix` is absolutely, 0 to 1: 0 to `quietMix`, 1 from `loudMix`, whatever the
    /// track's own range.
    package static func absolute(_ mix: Float) -> Float {
        min(max((mix - quietMix) / (loudMix - quietMix), 0), 1)
    }

    /// `mix` between `lowest` and `highest`, leaning on the absolute mix while the range is
    /// narrow, then capped by the absolute mix.
    package static func scaled(_ mix: Float, lowest: Float, highest: Float) -> Float {
        let absolute = absolute(mix)
        let ceiling = quietCeiling + (1 - quietCeiling) * absolute
        let span = highest - lowest
        let relative = span > 1e-6 ? min(max((mix - lowest) / span, 0), 1) : absolute
        let trust = min(span / trustedSpan, 1)
        return (relative * trust + absolute * (1 - trust)) * ceiling
    }
}
