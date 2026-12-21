import Foundation

/// The melody's path (99v-c): a point inside the flock that a few percent of the particles
/// gather toward, by a force in the steer pass (rule 17). It follows the place's lead, the
/// piano, the synth's motif or the melody: its height is the lead's key among the notes it has
/// played lately (`LeadChannels.side`), a higher note higher, as `PitchMap` places pitch, and
/// it circles the flock's middle slowly, so a tune draws its notes out through the flock over
/// time. Its weight is the place's pull, so it gathers only while a voice leads the place and
/// eases out when none does. The particles gather in a loose cloud round it, not a line
/// (organic, not drawn). Values in, values out.
enum MelodyPath {
    /// How long the point takes to circle once, and how far out it circles and rises, in the
    /// flock's radii.
    static let turnSeconds: Float = 24
    static let reach: Float = 0.5
    static let rise: Float = 0.6

    /// The point and its weight, `seconds` into the track: xyz in the flock's radii, w the
    /// place's pull, 0 with no lead of the place.
    static func target(_ channels: LeadChannels, seconds: Float) -> SIMD4<Float> {
        let place = channels.place
        guard place.pull > 0 else { return .zero }
        return point(height: channels.side(of: place.value), weight: place.pull, seconds: seconds)
    }

    /// The point at `height`, -1 to 1, and its `weight`, `seconds` into the track.
    static func point(height: Float, weight: Float, seconds: Float) -> SIMD4<Float> {
        let angle = 2 * Float.pi * (seconds / turnSeconds).truncatingRemainder(dividingBy: 1)
        return SIMD4(reach * cos(angle), rise * height, reach * sin(angle), weight)
    }
}
