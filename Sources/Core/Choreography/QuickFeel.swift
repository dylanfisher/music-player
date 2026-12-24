import Foundation

/// How fast hard music feels where the beat found is half its own (ADR 0574). Drum and bass at 185
/// BPM keeps its kick at half that, so the clock counts 93, and what is timed by the beat ran at
/// half its pace: the owner, on Underfire vs. Negative's Bios-Fear: "overall movement and vibe so
/// far on this track feels way too slow and soft for a drum n bass with high bpm". The clock keeps
/// its count, which places the kicks; this says by how much what moves goes faster. And a fall in
/// speed takes its time (`SpeedFall`). Values in, values out.
enum QuickFeel {
    /// The beats a minute counted that a double fits, coming in over the first range and going out
    /// over the second, and the hardness and the onsets a second that say the music is that fast.
    static let slowest: ClosedRange<Float> = 76...83
    static let fastest: ClosedRange<Float> = 97...104
    static let hards: ClosedRange<Float> = 0.55...0.8
    static let onsets: ClosedRange<Float> = 3...6
    /// The seconds it is eased over.
    static let seconds: Float = 4
    /// At its whole: how much faster the flock goes, how much harder a kick is, and the share of a
    /// change of look's length it takes away.
    static let faster: Float = 0.7
    static let harder: Float = 0.4
    static let shorter: Float = 0.45

    /// How much music at `bpm`, as counted, feels twice as fast, 0 to 1.
    static func amount(bpm: Float, hardness: Float, onsetRate: Float) -> Float {
        TrackCharacter.smooth(bpm, slowest) * (1 - TrackCharacter.smooth(bpm, fastest))
            * TrackCharacter.smooth(hardness, hards) * TrackCharacter.smooth(onsetRate, onsets)
    }
}

/// How loud the flock's speed takes the music to be: up as the music goes, and down over seconds,
/// so a break a few seconds long, as One More Time's filter closing before its drop, slows the flock
/// as something heavy slows. The owner there: "we went from some big hits to slowing way down all of
/// a sudden". A track that calms for good is slow as soon after.
struct SpeedFall {
    static let seconds: Float = 3.5
    private(set) var value: Float?

    mutating func step(_ drive: Float, dt: Float) -> Float {
        let from = value ?? drive
        let next = drive >= from ? drive : from + (drive - from) * SongCues.share(dt, Self.seconds)
        value = next
        return next
    }
}

extension Director {
    /// Steps how fast the music feels: 0 with no hard half-time beat, which changes nothing.
    mutating func stepQuick(dt: Float) {
        let target =
            clock.isLocked
            ? QuickFeel.amount(
                bpm: clock.bpm, hardness: character.traits.hardness,
                onsetRate: intensity.onsetRate) : 0
        quick += (target - quick) * SongCues.share(dt, QuickFeel.seconds)
        if target == 0, quick < 1e-3 { quick = 0 }
    }
}
