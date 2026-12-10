import Foundation

/// The shape library's drive for `Director` (ADR 0260), apart so the director's step stays
/// short.
extension Director {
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
                busy: direction.burst > 0 || direction.comet > 0 || macro.isActive
                    || build.value >= CameraCuts.preparing
                    || sinceBurst < CameraCuts.afterBurstBeats * beat,
                cameraAlong: cameraAlong),
            look: look)
        (direction.shapeParams, look) = (driven.params, driven.mix)
    }
}
