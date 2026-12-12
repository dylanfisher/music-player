import Analysis
import Foundation
import simd

/// A piano's struck notes as glints in the flock (ADR 0253, ADR 0266): each of the analysis's
/// last four notes lights and gently pushes the particles around its key's place on the frame
/// (`PitchMap`), low keys left and low, high keys right and high, as bright as the note was
/// struck and fading as it decays. They come in only once the analysis has held the track
/// piano-like for `enterSeconds`, and go once it hasn't for `leaveSeconds`, easing over
/// `fadeSeconds`, and lift smoothly during loud or solo-piano phrases. Values in, values out.
struct PianoKeys {
    /// The piano confidence over which the track counts as piano-like, and under which it
    /// doesn't.
    static let sure: Float = 0.5
    static let unsure: Float = 0.3
    static let enterSeconds: Float = 2
    static let leaveSeconds: Float = 2
    static let fadeSeconds: Float = 1
    static let liftSeconds: Float = 1.5
    /// Peak extra glint multiplier during loud or solo piano passages.
    static let maxLift: Float = 1.8

    /// How far the glints are in, 0 to 1, eased.
    private(set) var weight: Float = 0
    /// How sure the track is piano-like, 0 to 1: the detector held over `enterSeconds` and
    /// `leaveSeconds` and eased as the weight is, whatever Piano Notes' amount.
    private(set) var confidence: Float = 0
    /// The hue of the strongest note struck, 0 to 1 around the wheel (`PitchMap`), gliding
    /// to a new note as `Melody`'s hue does; and whether a note was struck since the track
    /// started, before which the hue is no note's.
    private(set) var hue: Float = 0
    private(set) var struck = false
    /// The strongest note struck last, a MIDI key, kept until the next.
    private(set) var key: Float = 0
    /// Dynamic brightness lift during loud or solo piano passages, 1 to `maxLift`, eased.
    private(set) var lift: Float = 1
    private var on = false
    private var sureFor: Float = 0
    private var unsureFor: Float = 0

    /// A change of track or a seek: the notes struck say nothing of what comes, so the hue
    /// waits for the next. The glints ease on.
    mutating func restart() { struck = false }

    /// The glints for a frame of `dt` with `features`, at `amount`, Piano Notes' value: four
    /// of x, y, from -1 to 1 across and up the frame, and light, 0 for none, then 0.
    mutating func step(_ features: LiveFeatures, dt: Float, amount: Float) -> SIMD16<Float> {
        sureFor = features.piano >= Self.sure ? sureFor + dt : 0
        unsureFor = features.piano < Self.unsure ? unsureFor + dt : 0
        if !on && sureFor >= Self.enterSeconds { on = true }
        if on && unsureFor >= Self.leaveSeconds { on = false }
        let target: Float = on && amount > 0 ? 1 : 0
        weight += (target - weight) * SongCues.share(dt, Self.fadeSeconds)
        confidence += ((on ? 1 : 0) - confidence) * SongCues.share(dt, Self.fadeSeconds)
        // Lift piano glints further on loud passages or sparse solo-piano phrases, easing back.
        let loudLift = TrackCharacter.smooth(features.level, 0.5...0.9)
        let soloLift =
            on && features.piano >= 0.7 && features.onsets.x < 0.25 ? Float(1) : Float(0)
        let liftTarget = 1 + (Self.maxLift - 1) * max(loudLift, soloLift)
        lift += (liftTarget - lift) * SongCues.share(dt, Self.liftSeconds)
        if features.isTapped,
            let strongest = (0..<4).max(by: {
                features.notes[2 * $0 + 1] < features.notes[2 * $1 + 1]
            }), features.notes[2 * strongest + 1] > 0
        {
            key = features.notes[2 * strongest]
            let note = PitchMap.hue(ofKey: key)
            hue =
                struck
                ? KeyHue.glide(hue, toward: note, share: SongCues.share(dt, Melody.glideSeconds))
                : note
            struck = true
        }
        var glints = SIMD16<Float>.zero
        guard weight > 0.001, features.isTapped else { return glints }
        for lane in 0..<4 {
            let strength = features.notes[2 * lane + 1]
            guard strength > 0 else { continue }
            let place = PitchMap.place(of: features.notes[2 * lane])
            glints[4 * lane] = place.x
            glints[4 * lane + 1] = place.y
            // Squared, so a soft note is a faint glint and a hard one stands out.
            glints[4 * lane + 2] = amount * weight * lift * strength * strength
        }
        return glints
    }
}
