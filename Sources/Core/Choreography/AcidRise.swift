import Analysis
import Foundation

/// Acid Rise (ADR 0465, plan item 32): as an acid line's filter opens, the flock brightens and
/// its hot white edge hardens with it, and both loosen as the filter closes. The rise follows
/// where the resonance is (`SynthFeatures.acidFrequency`, 0 to 1 from 200 Hz to 4.5 kHz),
/// pushed on by its sweep (`acidSweepVelocity`), while the resonance stands out enough to be
/// an acid line (`acidResonance` over `heard`), times Acid Rise, eased over `easeSeconds`
/// (rule 4). It multiplies the light the director gives and lowers its white-hot threshold, so
/// no value is derived again (rule 7). At Acid Rise 0 nothing changes. Values in, values out.
struct AcidRise {
    /// The resonance over which the line is an acid line, from none to whole.
    static let heard: ClosedRange<Float> = 0.15...0.4
    /// How far a whole sweep up or down moves the rise past where the resonance is.
    static let sweepShare: Float = 0.5
    /// The seconds the rise eases over: about a 16th at 128 BPM, so it follows the sweep, not
    /// each note.
    static let easeSeconds: Float = 0.25
    /// The light's gain at a whole rise, and how far the white-hot threshold falls.
    static let light: Float = 0.4
    static let whiteHot: Float = 0.15

    /// The rise now, 0 to Acid Rise.
    private(set) var rise: Float = 0

    /// What `synth` says the rise is heading for under Acid Rise `lever`.
    static func target(_ synth: SynthFeatures, lever: Float) -> Float {
        let open = min(max(synth.acidFrequency + sweepShare * synth.acidSweepVelocity, 0), 1)
        return lever * TrackCharacter.smooth(synth.acidResonance, heard) * open
    }

    mutating func step(_ synth: SynthFeatures, lever: Float, dt: Float) {
        rise += (Self.target(synth, lever: lever) - rise) * SongCues.share(dt, Self.easeSeconds)
    }

    /// Raises `direction`'s light and hardens its white edge by the rise or by the synth
    /// swell's `swell` (ADR 0468), whichever is larger, never both (rule 12); sets the marker.
    func apply(to direction: inout Direction, swell: Float = 0) {
        direction.answers.y = rise
        let lead = max(rise, swell)
        guard lead > 0 else { return }
        direction.light *= 1 + Self.light * lead
        direction.whiteHot = max(direction.whiteHot - Self.whiteHot * lead, 0)
    }
}
