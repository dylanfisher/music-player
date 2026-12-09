import Foundation

/// The track's character: how calm it is, absolutely, 0 to 1, and how much that slows the
/// picture (ADR 0247):
/// few onsets, no tempo lock, a low level and little bass, held over tens of seconds, so a long
/// ambient track moves slower whatever its tags say. Held while nothing plays, since silence
/// says nothing of the music; `startOver` starts the measure again for a new track or sound
/// after silence, while the pace it gave eases back. Unlike `Intensity` it isn't scaled to the
/// track, since a calm track's own loudest part is still calm. The pace eases down over seconds
/// and comes back within a beat when the fast intensity rises. Values in, values out.
struct TrackCharacter {
    /// How long the calm takes to follow the music.
    static let holdSeconds: Float = 20
    /// How long the pace takes to slow, and, in beats, to come back.
    static let slowSeconds: Float = 4
    static let returnBeats: Float = 1
    /// The onsets a second at which the music isn't calm at all.
    static let busyOnsets: Float = 4
    /// Between these the level and the low bands go from calm to not.
    static let quietLevel: ClosedRange<Float> = 0.55...0.8
    static let quietLow: ClosedRange<Float> = 0.35...0.7
    /// The calm from which the motion starts to slow, and where it is fully slowed.
    static let slowing: ClosedRange<Float> = 0.5...0.9
    /// The fast intensity over which the calm stops slowing the motion: the music came back.
    static let waking: ClosedRange<Float> = 0.4...0.7

    private(set) var calm: Float = 0
    /// What the pace is multiplied by, 1 down to 1 less the slowing.
    private(set) var pace: Float = 1

    /// Starts the measure again: what the pace is now eases to what the new measure gives.
    mutating func startOver() {
        calm = 0
    }

    /// Steps `dt` with the onsets a second, whether the tempo is locked, the level, the low
    /// bands' mean and the fast intensity, at a beat `beatSeconds` long, slowing the motion by
    /// up to `slowing` of its pace. While `isIdle` the measure holds.
    mutating func advance(
        onsetRate: Float, isLocked: Bool, level: Float, low: Float, fast: Float,
        slowing: Float, beatSeconds: Float, isIdle: Bool = false, dt: Float
    ) {
        guard dt > 0 else { return }
        let sparse = 1 - min(onsetRate / Self.busyOnsets, 1)
        let score =
            0.35 * sparse + 0.2 * (isLocked ? 0 : 1)
            + 0.2 * (1 - Self.smooth(level, Self.quietLevel))
            + 0.25 * (1 - Self.smooth(low, Self.quietLow))
        if !isIdle { calm += (score - calm) * SongCues.share(dt, Self.holdSeconds) }
        let awake = 1 - Self.smooth(fast, Self.waking)
        let target = 1 - slowing * Self.smooth(calm, Self.slowing) * awake
        let seconds = target > pace ? Self.returnBeats * beatSeconds : Self.slowSeconds
        pace += (target - pace) * SongCues.share(dt, seconds)
    }

    /// 0 at the range's bottom, 1 at its top, smooth between.
    static func smooth(_ x: Float, _ range: ClosedRange<Float>) -> Float {
        let t = min(max((x - range.lowerBound) / (range.upperBound - range.lowerBound), 0), 1)
        return t * t * (3 - 2 * t)
    }
}
