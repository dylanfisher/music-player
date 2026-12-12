/// Which frames draw the HDR accents (ADR 0257, 99t6): only those whose screen has room for
/// them past the flock's cap. Every other frame runs the pipelines made without the accents'
/// code (`FlockPipelines.accented`), so an SDR screen, or an HDR one at high brightness, pays
/// nothing for them.
extension FlockRenderer {
    /// Over how much room past the flock's cap the accents ease onto their own curve, in
    /// units of the headroom (the shaders' `accentSplit`). At no room the accents' pipelines
    /// draw what the others do, so the switch between them shows no jump.
    static let accentEase: Float = 0.1

    /// How far the accents' peak (`accentPeak` in the shaders) is over the flock's cap at
    /// `headroom` and `knee`, with `margin` under the headroom: 0 while the headroom is under
    /// the knee plus `highlightRoom` plus the margin, about 3.1.
    static func accentRoom(knee: Float, headroom: Float, margin: Float) -> Float {
        let cap = min(headroom, knee + highlightRoom)
        return min(headroom, max(knee + highlightRoom, headroom - margin)) - cap
    }

    /// Whether a tone pass with the uniforms `u` has room for the accents past the flock's cap,
    /// at `tone`'s headroom and knee with the margin in `raster.z`.
    static func hasAccentRoom(_ u: FlockUniforms) -> Bool {
        accentRoom(knee: u.tone.y, headroom: u.tone.x, margin: u.raster.z) > 0
    }

    /// `tone` for the second tone at `headroom`: the knee keeps its share of the headroom.
    static func secondTone(_ tone: SIMD4<Float>, headroom: Float) -> SIMD4<Float> {
        let room = max(headroom, 1)
        return SIMD4(room, knee(headroom: room, share: tone.y / tone.x), tone.z, tone.w)
    }

    /// Whether the frame with the uniforms `u` draws the accents into the scene's alpha: the
    /// screen's tone pass or the second tone has room for them.
    func drawsAccents(_ u: FlockUniforms) -> Bool {
        guard let secondTone else { return Self.hasAccentRoom(u) }
        var second = u
        second.tone = Self.secondTone(u.tone, headroom: secondTone.headroom)
        return Self.hasAccentRoom(u) || Self.hasAccentRoom(second)
    }
}
