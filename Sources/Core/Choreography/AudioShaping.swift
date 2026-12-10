import Analysis
import Foundation

/// The features the flock follows, from the source the Audio parameter picks, with the level
/// and bands smoothed over the smoothing time (ADR 0245): a level that changes every frame
/// changes the whole flock's top speed every frame. The onsets pass unsmoothed, since they're
/// the beat.
package struct AudioShaping {
    private var mode: AudioMode?
    /// The features frozen ones hold.
    private var held: LiveFeatures?
    private var patternSeconds = 0.0
    private var smoothed: LiveFeatures?

    package init() {}

    /// The features for a frame that steps `dt` seconds, given what the live analysis has now.
    package mutating func features(
        live: LiveFeatures, mode: AudioMode, smoothingSeconds: Double, dt: Double
    ) -> LiveFeatures {
        if mode != self.mode {
            self.mode = mode
            held = nil
            smoothed = nil
            patternSeconds = 0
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
