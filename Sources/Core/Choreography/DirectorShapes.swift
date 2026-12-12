import Analysis
import Foundation

/// The shape library's drive for `Director` (ADR 0260), apart so the director's step stays
/// short.
extension Director {
    /// The beats a look holds once it starts, so its showing lasts the 8 beats it needs to
    /// count as shown, and a beat for its ease (99u's Time on shape).
    static let shapeFloorBeats: Float = 9

    /// Whether a look's showing, a shape's or an older formation's, is younger than
    /// `shapeFloorBeats`: live bursts, comets, macro-events, takeovers, camera cuts and changes
    /// of look wait for it or pick another moment. A planned drop, a hand's pick and a new
    /// track still come at once (rule 3).
    var holdsLook: Bool {
        sinceLook < Self.shapeFloorBeats * clock.beatSeconds
    }

    /// The weight past which a macro-event or a field takeover hides the picture, and so
    /// breaks a look's showing.
    package static let hidingWeight: Float = 0.5

    /// Whether a macro-event or a field takeover holds the picture, in or fading out past
    /// `hidingWeight`: a look that started now would be broken as it starts.
    var takenOver: Bool {
        macro.isActive || field.isActive || macro.frame.weight > Self.hidingWeight
            || field.frame.weight > Self.hidingWeight
    }

    /// Steps `shapes` a frame on what the director heard and planned, writes the shapes'
    /// phase, twist, pump and spin and the audio-reactive shapes' music to `direction`, and
    /// `look` with the variants it drew, then the frame's mingle (ADR 0281), whose new shape
    /// is one of those, with a loud part's share of each look's forces taken toward none.
    mutating func driveShapes(
        _ direction: inout Direction, _ look: inout ShapeMix, features: LiveFeatures, dt: Float,
        beat: Float, began: Bool, kicked: Bool, phrase: Bool, section: Bool, lowOnset: Float,
        loud: Float, base: TuningValues
    ) {
        let tapped = features.isTapped
        let presence = colorist.layers.presence
        let onsets = min(intensity.onsetRate / ShapeMusic.streamOnsets, 1)
        let driven = shapes.advance(
            ShapeDrive.Moment(
                dt: dt, bpm: clock.bpm, isLocked: clock.isLocked, beatSeconds: beat,
                phraseDownbeat: phrase, lowOnset: lowOnset,
                mids: mids.target, drive: drive, build: build.value, calm: shown.calm,
                formation: looks.look.formation,
                // Rule 8: no retie or nova on a burst or comet, after a burst, in a
                // macro-event or while the flock gathers for a planned event.
                busy: holdsCadence(direction) || macro.isActive,
                cameraAlong: cameraAlong, bands: tapped ? features.bands : .zero,
                kicked: kicked, onsetRate: intensity.onsetRate, intensity: intensity.value,
                arrangement: 0.5 * onsets + 0.5 * (presence.sum() / 4),
                barBegan: began && clock.beats % Self.barBeats == 0,
                sectionStart: section || began && clock.beats % Self.sectionBeats == 0,
                note: leadNote(features)),
            look: look)
        (direction.shapeParams, direction.shapeMusic, direction.shapeOrganic, look) =
            (driven.params, driven.music, driven.organic, driven.mix)
        direction.body = driven.body
        direction.body.aim *= direction.ambience.aim
        mingle(&direction, look, dt: dt, beat: beat, loud: loud, base: base)
    }

    /// The lead pitched voice's pitch class for cymatics (rule 12): the newest struck note
    /// while the piano's glints are in, the synth motif's while it is clear, the melody's
    /// last; nil with none of them clear. The octave isn't used: the twelve modes are indexed
    /// by the class alone.
    func leadNote(_ features: LiveFeatures) -> Int? {
        guard features.isTapped else { return nil }
        if piano.weight > PianoKeys.sure, features.notes[1] > 0 {
            return Int(features.notes[0].rounded()) % 12
        }
        let synth = features.synth
        if synth.motifConfidence > Melody.clear {
            // Its frequency is log-scaled from 150 Hz to 5 kHz.
            let hertz = 150 * pow(5000 / 150, synth.motifFrequency)
            let key = Int((69 + 12 * log2(hertz / 440)).rounded())
            return (key % 12 + 12) % 12
        }
        return melody.confidence > Melody.clear ? melody.note : nil
    }
}
