import Analysis
import Foundation

/// Space Answer (ADR 0471, plan entry 17): the room the music is in sets how long light
/// lingers. The deep map's reverb (`DeepMap.reverbSeconds`, about the seconds a hit takes to
/// fall 60 dB) is read once per track, since the map holds it only per track: a wet track
/// lengthens the streaks and the slow trails' fade and lets trails last at higher speeds, a
/// dry one shortens them. Each is a directed value the answer scales (rule 7), by up to
/// `reach` octaves each way at a whole lever, eased over a bar (rule 4), so a new track's room
/// comes in over its first bar. With no sure reading the answer eases back to none. At Space
/// Answer 0 nothing changes. Values in, values out.
struct SpaceAnswer {
    /// The reverb that reads as neither wet nor dry, and those that read as wholly dry and
    /// wholly wet, in seconds.
    static let middleSeconds: Float = 0.8
    static let drySeconds: Float = 0.3
    static let wetSeconds: Float = 2.5
    /// The reverb's confidence over which the reading counts, from none to whole.
    static let sure: ClosedRange<Float> = 0.2...0.6
    /// How far a whole wet or dry reading scales the decays at Space Answer 1, in octaves.
    static let reach: Float = 0.7

    /// The answer now, -1 (dry) to 1 (wet), times Space Answer, eased.
    private(set) var wetness: Float = 0

    /// How wet a reverb of `seconds` with `confidence` reads, -1 dry to 1 wet, 0 unsure.
    static func wetness(seconds: Float, confidence: Float) -> Float {
        guard seconds > 0, seconds.isFinite else { return 0 }
        let octaves = log2(seconds / middleSeconds)
        let whole =
            octaves > 0 ? log2(wetSeconds / middleSeconds) : log2(middleSeconds / drySeconds)
        return min(max(octaves / whole, -1), 1) * TrackCharacter.smooth(confidence, sure)
    }

    /// Steps `dt` toward the reading of `deep`, nil with no map, under Space Answer `lever`,
    /// easing over a bar `barSeconds` long.
    mutating func step(_ deep: DeepMap?, lever: Float, barSeconds: Float, dt: Float) {
        let read = deep.map {
            Self.wetness(seconds: $0.reverbSeconds, confidence: $0.reverbConfidence)
        }
        let target = lever * (read ?? 0)
        wetness += (target - wetness) * SongCues.share(dt, max(barSeconds, 0.5))
        if abs(wetness) < 1e-4 && target == 0 { wetness = 0 }
    }

    /// The decays' scale now: 1 at none, over 1 wet, under 1 dry.
    var scale: Float { exp2(Self.reach * wetness) }

    /// Lengthens or shortens `direction`'s streaks, slow trails and the speed its trails end
    /// at by the answer; sets the marker.
    func apply(to direction: inout Direction) {
        direction.space = wetness
        guard wetness != 0 else { return }
        let scale = scale
        direction.streakFrames = Self.kept(direction.streakFrames * scale, in: .streakFrames)
        direction.ambience.trailSeconds = Self.kept(
            direction.ambience.trailSeconds * scale, in: .slowTrailSeconds)
        direction.trailSpeed = Self.kept(direction.trailSpeed * scale, in: .trailSpeed)
    }

    private static func kept(_ value: Float, in tune: Tune) -> Float {
        min(max(value, Float(tune.range.lowerBound)), Float(tune.range.upperBound))
    }
}
