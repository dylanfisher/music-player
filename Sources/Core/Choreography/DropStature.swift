import Analysis
import Foundation

/// How intense a drop is in itself, 0 to 1 (ADR 0593), beside how far it stands over what is round
/// it, which its rank sizes. The owner, on a solo piano: "it's just a bit of a louder or slightly
/// more intense piano part, not like a dubstep drop". How hard the track is or how strong its drums
/// are there, whichever is more, makes a drop whole; how loud and dense the music is on an absolute
/// scale makes up part of what they leave. Values in, values out.
enum DropStature {
    /// The most that loud music neither hard nor drummed (`BigHits.driven`) gives it.
    static let byLoudness: Float = 0.4
    /// The size of a drop with no stature, against its size by its rank.
    static let least: Float = 0.25
    /// The seconds from the drop its music is read over.
    static let seconds = 4.0
    private static let salt: UInt32 = 0x0593_D201

    static func of(mix: Float, hardness: Float, drums: Float) -> Float {
        let driven = BigHits.driven(hardness: hardness, drums: drums)
        return driven + (1 - driven) * byLoudness * IntensityMix.absolute(mix)
    }

    /// The stature of a drop at `position` of `map`.
    static func of(_ map: SongMap, at position: Double) -> Float {
        var (mix, drums): (Float, Float) = (0, 0)
        for second in stride(from: 0, through: seconds, by: 1) {
            let at = min(position + second, map.durationSeconds)
            let frame = map.frame(at: at)
            mix += IntensityMix.mix(level: frame.level, low: frame.low, onsetRate: frame.onsetRate)
            drums = max(drums, map.layers?.drums?.strength(at: at) ?? 0)
        }
        return of(
            mix: mix / Float(seconds + 1), hardness: map.character.hardness, drums: drums)
    }

    /// `event` sized by its `stature`, and a takeover by the chance of its square,
    /// so soft music seldom has one.
    static func sized(_ event: SongPlan.Event, by stature: Float, seed: UInt32) -> SongPlan.Event {
        guard stature < 1 else { return event }
        var event = event
        event.stature = stature
        event.size *= least + (1 - least) * stature
        var random = SeededRandom(
            seed: seed ^ salt ^ (UInt32(truncatingIfNeeded: event.key) &* 0x9E37_79B1))
        if random.next() >= stature * stature { event.takesOver = false }
        return event
    }
}

extension Director {
    /// `event`, which fires at the map's `position`, sized by its own intensity too.
    func sized(_ event: SongPlan.Event, at position: Double?) -> SongPlan.Event {
        guard let plan else { return event }
        let stature = DropStature.of(plan.map, at: position ?? event.seconds)
        return DropStature.sized(event, by: stature, seed: trackSeed)
    }

    /// How gently `drop` is answered: as the track is, or more the less it is one in itself.
    func mildness(_ drop: SongPlan.Event) -> Float { max(gentle, 1 - drop.stature) }
}
