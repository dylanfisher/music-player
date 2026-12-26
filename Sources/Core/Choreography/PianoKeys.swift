import Analysis
import Foundation
import simd

/// A piano's struck notes as glints in the flock (ADR 0253, ADR 0266): each of the analysis's
/// last four notes lights and gently pushes the particles around its key's place on the frame
/// (`PitchMap`), low keys left and low, high keys right and high, as bright as the note was
/// struck, within `sizes`, and fading as it decays. They come in once the analysis has held the
/// track piano-like for `enterSeconds`, or while one voice carries it (ADR 0432), and go once
/// neither holds, the first for `leaveSeconds`, easing over `fadeSeconds`, and lift smoothly
/// during loud or solo-piano phrases. Values in, values out.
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
    /// A glint's size by its note's strength as it was struck (ADR 0432): a narrow range, so
    /// notes of like strength glint alike and a soft one still shows. A note struck under
    /// `faintest` is a ringing note's partial, not a note, and doesn't glint.
    static let sizes: ClosedRange<Float> = 0.7...1
    static let faintest: Float = 0.1
    /// How far a glint's size follows the passage's level (ADR 0432, amended 2026-12-17): the
    /// director's intensity, from `passageFloor` of the full size where it is under
    /// `passageLevels.lowerBound` to the whole where it is over the upper, eased over
    /// `passageSeconds`, so a soft, washed-out passage glints small and gently and a strong
    /// one at full size, and notes of like strength in one passage still glint alike. Where
    /// the analysis holds the track piano-like (`confidence`) the notes' own strengths carry
    /// the dynamics and the glints keep their size: only a track a lead carries is sized by
    /// the passage.
    static let passageFloor: Float = 0.35
    static let passageLevels: ClosedRange<Float> = 0.05...0.5
    static let passageSeconds: Float = 2
    /// How far a lane's strength must rise in a frame for its key to count as struck again.
    static let restrike: Float = 0.05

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
    /// The share of the full size the passage's level allows, `passageFloor` to 1, eased,
    /// before a held piano's confidence lifts it to the whole.
    private(set) var passage: Float = 1
    private var passageHeard = false
    private var on = false
    private var sureFor: Float = 0
    private var unsureFor: Float = 0
    /// Whether one voice carries the track (ADR 0432): its lead sure, no kick heard.
    private(set) var carried = false
    /// The four lanes as the last frame heard them: each key, its strength then, and its
    /// strength when it was struck; and the last four strikes, the newest first.
    private var heard: [(key: Float, now: Float, struck: Float)] = []
    private var strikes: [(key: Float, strength: Float)] = []
    /// How many notes have been struck since the keys were made, which `form` counts on.
    private(set) var strikeCount = 0
    /// Each lane's key and the strength it was struck at, 0 where none sounds, as the last
    /// frame heard them, which the form's answers are shaped by (`PianoForm.shape`).
    private(set) var laneKeys = SIMD4<Float>.zero
    private(set) var laneStruck = SIMD4<Float>.zero
    /// How far the piano is all the music has (ADR 0593).
    var lead = NoteLead()
    /// What each note does to the form (ADR 0441).
    var form = PianoForm()

    /// A change of track or a seek: the notes struck say nothing of what comes, so the hue
    /// waits for the next, and a lane's key is struck anew. The glints ease on.
    mutating func restart() {
        struck = false
        passageHeard = false
        heard.removeAll()
        strikes.removeAll()
    }

    /// Whether one voice carries the track, from its lead's confidence, `lead` (the piano's,
    /// the melody's or the reading's solo instrument, whichever is surest), and whether kicks
    /// are heard: in over `sure`, out under `unsure` or at a kick. A carried track keeps the
    /// glints on through a fast run that drops the piano's own confidence.
    mutating func hear(lead: Float, drums: Bool) {
        if drums {
            carried = false
        } else if lead >= Self.sure {
            carried = true
        } else if lead < Self.unsure {
            carried = false
        }
    }

    /// The glints for a frame of `dt` with `features`, at `amount`, Piano Notes' value: four
    /// of x, y, from -1 to 1 across and up the frame, and light, 0 for none, then 0. `level` is
    /// the passage's, the director's intensity (`passageLevels`).
    mutating func step(
        _ features: LiveFeatures, dt: Float, amount: Float, level: Float = 1
    ) -> SIMD16<Float> {
        sureFor = features.piano >= Self.sure ? sureFor + dt : 0
        unsureFor = features.piano < Self.unsure ? unsureFor + dt : 0
        if !on && sureFor >= Self.enterSeconds { on = true }
        if on && unsureFor >= Self.leaveSeconds { on = false }
        let target: Float = (on || carried) && amount > 0 ? 1 : 0
        weight += (target - weight) * SongCues.share(dt, Self.fadeSeconds)
        confidence += ((on ? 1 : 0) - confidence) * SongCues.share(dt, Self.fadeSeconds)
        // Lift piano glints further on loud passages or sparse solo-piano phrases, easing back.
        let loudLift = TrackCharacter.smooth(features.level, 0.5...0.9)
        let soloLift =
            on && features.piano >= 0.7 && features.onsets.x < 0.25 ? Float(1) : Float(0)
        let liftTarget = 1 + (Self.maxLift - 1) * max(loudLift, soloLift)
        lift += (liftTarget - lift) * SongCues.share(dt, Self.liftSeconds)
        let passageAim =
            Self.passageFloor
            + (1 - Self.passageFloor) * TrackCharacter.smooth(level, Self.passageLevels)
        passage =
            passageHeard
            ? passage + (passageAim - passage) * SongCues.share(dt, Self.passageSeconds)
            : passageAim
        passageHeard = true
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
        let lanes = hearLanes(features)
        for (lane, heard) in lanes.enumerated() {
            laneKeys[lane] = heard.key
            laneStruck[lane] = heard.now > 0 ? heard.struck : 0
        }
        var glints = SIMD16<Float>.zero
        guard weight > 0.001, features.isTapped else { return glints }
        let share = passage + (1 - passage) * confidence
        for (lane, heard) in lanes.enumerated() {
            guard heard.now > 0, heard.struck >= Self.faintest else { continue }
            let place = PitchMap.place(of: heard.key)
            glints[4 * lane] = place.x
            glints[4 * lane + 1] = place.y
            // Its size by how hard it was struck, and fading as the note decays, squared.
            let size =
                Self.sizes.lowerBound + (Self.sizes.upperBound - Self.sizes.lowerBound)
                * min(heard.struck, 1)
            let fade = min(heard.now / heard.struck, 1)
            glints[4 * lane + 2] = amount * weight * lift * size * share * fade * fade
        }
        return glints
    }

    /// The four lanes of `features`, each with the strength its key was struck at. A note is
    /// struck when the first lane's key changes, its strength rises by `restrike`, or the
    /// second lane takes the first's key from another (the lanes shifted for a note of the
    /// same key); the strikes then shift down the lanes as the notes do.
    private mutating func hearLanes(_ features: LiveFeatures) -> [(
        key: Float, now: Float, struck: Float
    )] {
        let lanes = (0..<4).map { (key: features.notes[2 * $0], now: features.notes[2 * $0 + 1]) }
        let before = heard
        let first = before.first
        let shifted =
            before.count > 1 && lanes[1].key == before[0].key && before[1].key != before[0].key
        if lanes[0].now > 0,
            first == nil || lanes[0].key != first!.key
                || lanes[0].now > first!.now + Self.restrike || shifted
        {
            strikes.insert((lanes[0].key, lanes[0].now), at: 0)
            strikeCount += 1
            if strikes.count > 4 { strikes.removeLast() }
        }
        let made = lanes.enumerated().map { lane, heard in
            let strike =
                lane < strikes.count && strikes[lane].key == heard.key
                ? strikes[lane].strength : heard.now
            return (key: heard.key, now: heard.now, struck: max(strike, heard.now))
        }
        heard = features.isTapped ? made : []
        if !features.isTapped { strikes.removeAll() }
        return made
    }
}
