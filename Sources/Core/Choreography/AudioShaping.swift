import Analysis
import Foundation

/// The features the flock follows, from the source the Audio parameter picks, with the level
/// and bands smoothed over the smoothing time (ADR 0245): a level that changes every frame
/// changes the whole flock's top speed every frame. The onsets pass unsmoothed, since they're
/// the beat. Every feature the director and the renderer hear comes through here, so this is
/// where a value with no number is stopped: one kept in a follower of theirs would stay there
/// for good, and the picture black.
package struct AudioShaping {
    private var mode: AudioMode?
    /// The features frozen ones hold.
    private var held: LiveFeatures?
    private var patternSeconds = 0.0
    /// What the tones mode plays.
    package var tone = ToneSettings()
    private var tones: ToneSource?
    private var smoothed: LiveFeatures?
    /// The last features heard, each value finite.
    private var finite = LiveFeatures.untapped
    /// The names of the values the last frame had to replace, none for an ordinary one.
    package private(set) var mended: [String] = []

    package init() {}

    /// The features for a frame that steps `dt` seconds, given what the live analysis has now.
    package mutating func features(
        live: LiveFeatures, mode: AudioMode, smoothingSeconds: Double, dt: Double
    ) -> LiveFeatures {
        var live = live
        mended = live.mend(from: finite)
        finite = live
        if mode != self.mode {
            self.mode = mode
            held = nil
            smoothed = nil
            patternSeconds = 0
            tones = mode == .tones ? ToneSource() : nil
        }
        let source: LiveFeatures
        switch mode {
        case .live: source = live
        case .frozen:
            let kept = held ?? live
            held = kept
            source = kept
        case .none: source = .untapped
        case .pattern:
            patternSeconds += dt
            source = TestPattern.at(patternSeconds)
        case .tones: source = tones!.advance(dt, tone)
        }
        guard smoothingSeconds > 0, let before = smoothed else {
            smoothed = source
            return source
        }
        let share = Float(1 - exp(-dt / smoothingSeconds))
        var next = source
        next.bands = before.bands + (source.bands - before.bands) * share
        next.level = before.level + (source.level - before.level) * share
        smoothed = next
        return next
    }
}
