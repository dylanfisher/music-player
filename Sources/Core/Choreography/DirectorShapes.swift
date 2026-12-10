import Foundation

/// The shape library's drive for `Director` (ADR 0260), apart so the director's step stays
/// short.
extension Director {
    /// The beats a shape holds once its look starts, so its showing lasts the 8 beats it needs
    /// to count as shown, and a beat for its look's ease (99u's Time on shape).
    static let shapeFloorBeats: Float = 9

    /// Whether a shape's showing is younger than `shapeFloorBeats`: live bursts, comets,
    /// macro-events, takeovers, camera cuts and changes of look wait for it or pick another
    /// moment. A planned drop, a hand's pick and a new track still come at once (rule 3).
    var holdsShape: Bool {
        looks.look.formation.shapeKind != .none
            && sinceLook < Self.shapeFloorBeats * clock.beatSeconds
    }

    /// Steps `shapes` a frame on what the director heard and planned, writes the shapes'
    /// phase, twist, pump and spin to `direction`, and `look` with the variants it drew.
    mutating func driveShapes(
        _ direction: inout Direction, _ look: inout ShapeMix, dt: Float, beat: Float,
        began: Bool, lowOnset: Float
    ) {
        let driven = shapes.advance(
            ShapeDrive.Moment(
                dt: dt, bpm: clock.bpm, isLocked: clock.isLocked, beatSeconds: beat,
                phraseDownbeat: began && clock.beats % phraseBeats == 0, lowOnset: lowOnset,
                mids: mids.target, drive: drive, build: build.value, calm: shown.calm,
                formation: looks.look.formation,
                // Rule 8: no retie on a burst or comet, after a burst, in a macro-event or
                // while the flock gathers for a planned event.
                busy: holdsCadence(direction) || macro.isActive,
                cameraAlong: cameraAlong),
            look: look)
        (direction.shapeParams, look) = (driven.params, driven.mix)
    }
}
