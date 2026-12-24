import Metal

/// Which frames draw the HDR accents (ADR 0257, 99t6): only those whose screen has room for
/// them past the flock's cap. Every other frame runs the pipelines made without the accents'
/// code, and the accents' are compiled only when a frame first has room for them
/// (`FlockAccentPipelines`), so an SDR screen, or an HDR one at high brightness, pays nothing
/// for them.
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

    /// How far the flock's cap rises over its usual one in a tone pass with the uniforms `u`
    /// (ADR 0532), under the accents' peak there: 0 on an SDR screen. The white count's pass
    /// has none, so the room never moves the count it follows.
    func extraRoom(_ u: FlockUniforms) -> Float {
        let cap = min(u.tone.x, u.tone.y + Self.highlightRoom)
        let peak = cap + Self.accentRoom(knee: u.tone.y, headroom: u.tone.x, margin: u.raster.z)
        let reach = tuning.float(.hdrHighlights) * (direction == nil ? 1 : director.highlightReach)
        return lightCeiling.room.extra(
            reach: reach, usual: Self.highlightRoom, cap: cap, peak: peak)
    }

    /// `tone` for the second tone at `headroom`, its knee the one a screen at that headroom
    /// draws with at the knee `share`. Not from `tone`'s own knee, which stops at SDR white:
    /// its share of an HDR screen's headroom put the SDR picture's knee near black.
    static func secondTone(_ tone: SIMD4<Float>, headroom: Float, share: Float) -> SIMD4<Float> {
        let room = max(headroom, 1)
        return SIMD4(room, knee(headroom: room, share: share), tone.z, tone.w)
    }

    /// Whether the frame with the uniforms `u` draws the accents into the scene's alpha: the
    /// screen's tone pass or the second tone has room for them.
    func drawsAccents(_ u: FlockUniforms) -> Bool {
        guard let secondTone else { return Self.hasAccentRoom(u) }
        var second = u
        second.tone = Self.secondTone(
            u.tone, headroom: secondTone.headroom, share: tuning.float(.knee))
        return Self.hasAccentRoom(u) || Self.hasAccentRoom(second)
    }

    /// The accents' pipelines for a frame with the uniforms `u`: nil unless it draws the accents
    /// and they're built. The first frame that would draw them starts their compile, and draws
    /// with the plain pipelines, as every frame does till it's done.
    func accentPipelines(_ u: FlockUniforms) -> FlockAccentPipelines.Built? {
        drawsAccents(u) ? (canvas.narrow ?? pipelines).accents.ready(wanted: true) : nil
    }

    /// The accents' tone pipeline for a tone pass with the uniforms `u`, in a frame drawn with
    /// `accented`, where the pass has room for them; else nil, for the plain one.
    static func accentTone(
        _ u: FlockUniforms, _ accented: FlockAccentPipelines.Built?, tiled: Bool
    ) -> MTLRenderPipelineState? {
        hasAccentRoom(u) ? (tiled ? accented?.tiledTone : accented?.tone) : nil
    }
}
