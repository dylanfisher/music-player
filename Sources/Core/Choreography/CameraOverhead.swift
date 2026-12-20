/// A look that rises over the top lets the formation's framing go as it rises (ADR 0466). The
/// framing pulls the way toward a view off the shape's pole by the shape's angle, and fades to
/// nothing within `CameraFraming.singularityBand` of the pole. A look's `above` eases the eye
/// up toward the top: past the framing's view the framing pulled it back, until near the pole
/// it let go within the band, so the view's turning speed rose slowly and then jumped four
/// times over in half a second (0.4 to 1.6 rad/s, the look 0.4 in), which reads as a stop and
/// a jump: the owner's "akwward and jerky" at a track's start. Scaled by the square of what is
/// left of the rise, the framing has mostly let go before the eye passes its view, and the
/// view turns in one motion. At the top the framing is off: the look looks down.
enum CameraOverhead {
    /// The share of the framing's biases kept at `above`, 0 to 1, with `release` of the
    /// letting go: 1 for none. Squared, as the linear share still held 0.6 of the framing
    /// where the eye passes a shape's view and halved the jump only.
    static func hold(above: Float, release: Float) -> Float {
        let left = 1 - min(max(above, 0), 1) * min(max(release, 0), 1)
        return left * left
    }
}
