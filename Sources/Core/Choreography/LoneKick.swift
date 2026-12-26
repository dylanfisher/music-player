import Analysis
import Foundation

/// A heavy kick heard over little else, as in a breakdown where the kick plays alone. The owner,
/// on "Love Hurts" at 71.4 s: "in a moment where the song breaks down and theres just a single
/// heavy kick drum that should have more force". The director's kick follows the drive, which
/// is near 0 in a breakdown, so a kick heard there threw a wave of a few hundredths. A kick
/// the drums tracker hears sets a floor under the kick by how heavy it is and how little
/// else plays, which falls over half a beat, so the kick's wave and thump it starts are sized
/// by it. Lone Kick scales the floor; at 0 there is none.
struct LoneKick {
    /// The floor of the heaviest kick over silence at Lone Kick 1, about a loud main part's
    /// kick on a house track.
    static let most: Float = 0.6
    /// The tracker's kick strength from a light kick to a heavy one.
    static let heavy: ClosedRange<Float> = 0.2...0.5
    /// The drive over which the floor gives way: whole under its start, none past its end,
    /// where the drive's own kick carries the beat.
    static let quiet: ClosedRange<Float> = 0.15...0.5
    /// The beats the floor falls by e over.
    static let fallBeats: Float = 0.5

    private(set) var floor: Float = 0

    /// One step: a kick heard now of `strength`, at `drive`, Lone Kick `lever`.
    mutating func step(
        heard: Bool, strength: Float, drive: Float, lever: Float, beat: Float,
        dt: Float
    ) {
        if dt > 0 { floor *= exp(-dt / (Self.fallBeats * max(beat, 0.1))) }
        guard heard else { return }
        let lone =
            Self.most * max(lever, 0) * TrackCharacter.smooth(strength, Self.heavy)
            * (1 - TrackCharacter.smooth(drive, Self.quiet))
        floor = max(floor, lone)
    }
}

extension Director {
    /// The lone kick's floor under `direction.kick`, after the layers' answers and before the
    /// swimmers' scale: a kick the tracker hears now while kicks are heard (`kickFires` with
    /// `HeardKick.hearing`).
    mutating func stepLoneKick(
        _ direction: inout Direction, kickFires: Bool, features: LiveFeatures, beat: Float,
        dt: Float, base: TuningValues
    ) {
        let lever = direction.value(of: .loneKick) ?? base.float(.loneKick)
        hearBrutalKick(
            &direction, heard: kickFires && heardKick.hearing, features: features, lever: lever,
            beat: beat, dt: dt)
        heardKick.lone.step(
            heard: kickFires && heardKick.hearing,
            strength: features.isTapped ? features.drums.kick : 0, drive: drive, lever: lever,
            beat: beat, dt: dt)
        direction.kick = max(direction.kick, heardKick.lone.floor)
    }
}
