import Foundation

/// How dense the drums' hits are (ADR 0489), one reading for the director live and for the
/// map's course of it (ADR 0504): the hits the drums tracker hears a beat over the last bar or
/// two, a tom or a snare in a roll counting more, eased up over a beat and down over a bar, so
/// one fill doesn't flap it. Values in, values out.
package struct BreakDensity: Sendable {
    /// The weighted hits a beat under which the drums read as no break and over which as the
    /// densest: a backbeat over four on the floor is about 1, a break with ghost notes and
    /// rolls 2.5 and more.
    static let rates: ClosedRange<Float> = 1...3
    /// The beats the hits' average spans.
    static let windowBeats: Float = 6
    /// The beats the reading eases up over, and down over.
    static let riseBeats: Float = 1
    package static let fallBeats: Float = 4
    /// A kick counts half, so four on the floor alone is no break; a snare or a clap whole; a
    /// tom, or a snare within `rollBeats` of the last snare or tom, `rollWeight`.
    static let kickWeight: Float = 0.5
    static let rollWeight: Float = 1.5
    static let rollBeats: Float = 0.5

    /// The density, 0 to 1, eased.
    package private(set) var density: Float = 0
    /// The weighted hits, each fading over `windowBeats`.
    private var hits: Float = 0
    private var sinceKick = Float.infinity
    private var sinceSnare = Float.infinity
    private var sinceTom = Float.infinity
    private var sinceRoll = Float.infinity

    package init() {}

    /// Forgets the hits so far; the waits between hits stay.
    package mutating func clear() { (density, hits) = (0, 0) }

    /// Steps `dt` on the tracker's `drums` at a beat `beat` long.
    package mutating func step(_ drums: DrumReading, beat: Float, dt: Float) {
        if dt > 0 {
            (sinceKick, sinceSnare) = (sinceKick + dt, sinceSnare + dt)
            (sinceTom, sinceRoll) = (sinceTom + dt, sinceRoll + dt)
            hits *= exp(-dt / (Self.windowBeats * beat))
        }
        hits += count(drums, beat: beat)
        let target = SongCharacter.smooth(hits / Self.windowBeats, Self.rates)
        let beats = target > density ? Self.riseBeats : Self.fallBeats
        density += (target - density) * (1 - exp(-dt / (beats * beat)))
    }

    /// The weight of the new hits in `drums`. A frame with no new samples still holds the last
    /// call's hits, so each kind counts again only after the tracker's own wait.
    private mutating func count(_ drums: DrumReading, beat: Float) -> Float {
        var weight: Float = 0
        let again = Float(DrumTracker.refractorySeconds)
        if drums.isKick, sinceKick >= again { (weight, sinceKick) = (Self.kickWeight, 0) }
        // A clap reads as a snare, and a snare reported with it is the same hit.
        if drums.isSnare || drums.clap > 0, sinceSnare >= again {
            weight += sinceRoll <= Self.rollBeats * beat ? Self.rollWeight : 1
            (sinceSnare, sinceRoll) = (0, 0)
        }
        if drums.tom > 0, sinceTom >= TomClapTracker.againSeconds {
            weight += Self.rollWeight
            (sinceTom, sinceRoll) = (0, 0)
        }
        return weight
    }
}
