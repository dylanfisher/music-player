import Analysis
import Foundation

/// The floor that drums heard in a part set under the director's kick, which the snare is sized
/// by too, however quiet the mix. The kick follows the drive, the mix against the track's own
/// range, so a drum break or a new track's first bars, which read quiet, were drawn at a quarter
/// of a loud part's or at nothing (round 13: "not seeing any reaction from the drums here"). A
/// loud part's own kick is over the floor, so it stays the largest.
struct DrumPresence {
    /// The floor, as a share of the hardest kick a track of its hardness gets.
    static let most: Float = 0.65
    /// The beats after the last drum heard that the drums still count as playing, and the beats
    /// the floor then falls by e over.
    static let heldBeats: Float = 4
    static let fallBeats: Float = 2
    /// The share of the floor kept in a slow build held whole (`QuietBuild`), so its drums stay
    /// in sight, smaller than in the part it builds to.
    static let buildShare: Float = 0.65
    /// The least share of their size the budget of answers leaves the drums heard.
    static let budgetShare: Float = 0.7
    /// The least of its look's size a snare's throw keeps where the drums lead the part, and the
    /// intensity it takes its share of the body by there (`SnareParts.levels`).
    static let snareScale: Float = 0.8
    static let snareLevel: Float = 0.4

    private var sinceDrum = Float.infinity
    /// How far drums are playing now, 0 to 1.
    private(set) var heard: Float = 0
    /// How near the drums are to their usual strength in the part (`PartReading.drums`), as the
    /// last frame's budget read it: 1 with no map.
    var part: Float = 1

    /// One step over `drums`, whole from the first drum the tracker is sure of.
    mutating func step(drums: DrumReading, beat: Float, dt: Float) {
        if dt > 0 { sinceDrum += dt }
        let hit =
            (drums.kick > 0 && drums.kickConfidence >= DrumReading.heard)
            || (drums.snare > 0 && drums.snareConfidence >= DrumReading.heard)
        if hit { sinceDrum = 0 }
        let beat = max(beat, 0.1)
        if sinceDrum <= Self.heldBeats * beat {
            heard = 1
        } else if dt > 0 {
            heard *= exp(-dt / (Self.fallBeats * beat))
        }
    }
}

extension Director {
    /// Raises `direction.kick` to the drums' floor: by how near the drums are to their usual
    /// strength in the part, less in calm music (rule 6), before a drop that holds the kick back
    /// and in a slow build.
    mutating func stepDrumPresence(
        _ direction: inout Direction, features: LiveFeatures, beat: Float, dt: Float,
        base: TuningValues
    ) {
        heardKick.presence.step(
            drums: features.isTapped ? features.drums : .none, beat: beat, dt: dt)
        let lever = base.float(.drumPresence)
        guard lever > 0, heardKick.presence.heard > 0 else { return }
        // A hit that stands out is a drum heard and held by no slow build.
        let big = answerBudget.big.lift
        let playing = heardKick.presence.heard * max(heardKick.presence.part, big)
        let track: Float = (0.6 + 0.6 * shown.hardness) * (1 - 0.8 * shown.calm)
        let held: Float =
            (heldBack ? Self.heldKick : 1)
            * (1 - (1 - DrumPresence.buildShare) * answerBudget.quiet.hold * (1 - big))
        direction.kick = max(direction.kick, DrumPresence.most * lever * playing * track * held)
    }

    /// How far the drums lead the part under Drum Presence, 0 to 1: a snare there is thrown at a
    /// size of its own, however small the look's spray and however quiet the mix (round 13,
    /// "that drum snare type of hit should really feel impactful here").
    func drumsLeading(_ base: TuningValues) -> Float {
        base.float(.drumPresence) * answerBudget.drumsLead
    }
}
