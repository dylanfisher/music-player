import Analysis
import Choreography
import simd

/// The color expansion's uniforms (ADR 0258): what turns the wash to white into color, the
/// depth hue and the density ramp from the panel, the layers' richness and accents and the
/// chord's bend from the director's `Colorist`, and the chain lightning's arcs.
extension FlockRenderer {
    /// Fills in the color values of `uniforms` for a step of `dt` seconds, `t` the panel's
    /// values with the director's over them, on a target `height` pixels high.
    func encodeColor(
        _ uniforms: inout FlockUniforms, t: DirectedTuning, features: LiveFeatures, dt: Float,
        height: Int
    ) {
        let color = direction?.color ?? colors
        uniforms.stir.z += color.chordBend
        uniforms.tint = SIMD4(
            t.float(.heatColor), t.float(.depthHue), t.float(.densityRamp), color.richness)
        let accented = color.accents != .zero
        uniforms.layerShare = SIMD4(color.accents, accented ? 1 : 0)
        var hues = uniforms.stir.z + Colorist.accentHues
        encodeScheme(&uniforms, layerHues: &hues)
        uniforms.layerHue = SIMD4(hues, 0)
        let seeks = songPosition?.seeks ?? 0
        if seeks != lastLightningSeeks {
            lastLightningSeeks = seeks
            lightning.reset()
        }
        lightning.step(
            dt: dt, weight: t.float(.chainLightning), burst: direction?.burst ?? 0,
            accent: features.accents.accentStrength, pulse: features.accents.hiHatPulse,
            orbs: orbs.orbs, accentsAllowed: direction.map { director.lightsAccents($0) } ?? true)
        // A raise in count empties the grid, and a running strike's front with it.
        if swarmGrid.isClear { lightning.seedAgain() }
        uniforms.lightning = SIMD4(
            lightning.strength, ChainLightning.frontCellsPerSecond, lightning.branchSeed,
            lightning.seedStage)
        uniforms.lightningOrigin = SIMD4(lightning.origin, lightning.duration)
    }

    /// How far the hue band swings a scheme, against the palettes' own hue.
    private static let schemeSwing: Float = 0.3
    /// The light a body's shaded side keeps: blue and orange tell the sides apart by hue alone, two
    /// tones of a scheme may be close.
    private static let schemeShade: Float = 0.45

    /// Steps the scheme's colors a frame of `dt` and gives the orbs theirs. The hue band and the
    /// chord turn the scheme as they turn the palettes' own hue.
    func stepScheme(_ t: DirectedTuning, dt: Float) {
        guard let direction, let scheme = direction.scheme else { return }
        let hue =
            t.float(.baseHue) + Self.schemeSwing * t.float(.hueBand) * sin(2 * .pi * huePhase)
            + direction.color.chordBend
        schemeShow.step(scheme, hue: hue, saturation: t.float(.saturation), dt: dt)
        orbs.recolor(schemeShow.colors, share: direction.schemeShare)
    }

    /// The scheme in `uniforms`, and the accents of the layers that come in in its colors, by the
    /// share it has.
    private func encodeScheme(_ uniforms: inout FlockUniforms, layerHues: inout SIMD3<Float>) {
        guard let direction, direction.scheme != nil else { return }
        let share = direction.schemeShare
        let colors = schemeShow.colors
        let hues = [colors.dominant, colors.support, colors.accent, colors.way]
            .map(ColorScheme.wheelHue)
        func end(_ own: SIMD4<Float>, _ color: SIMD3<Float>, _ last: Float) -> SIMD4<Float> {
            let from = SIMD3(own.x, own.y, own.z)
            return SIMD4(from + (color - from) * share, last)
        }
        func turned(_ own: Float, _ hue: Float) -> Float {
            let gap = hue - own
            return own + (gap - gap.rounded()) * share
        }
        let own = uniforms.scheme
        uniforms.scheme = (
            SIMD4(colors.dominant, share), SIMD4(colors.support, colors.shares.x),
            SIMD4(colors.accent, colors.shares.y), SIMD4(colors.deep, hues[0]),
            SIMD4(colors.way, hues[1]),
            end(own.5, ColorScheme.tone(colors.deep, least: 0.3), hues[2]),
            end(own.6, ColorScheme.tone(colors.lit, least: 0.42), hues[3]),
            end(
                own.7, ColorScheme.tone(colors.dominant, least: 0.2),
                1 + (Self.schemeShade - 1) * share),
            end(own.8, ColorScheme.tone(colors.lit, least: 0.35), colors.shows * share),
            SIMD4(colors.rainbow, 0, 0, 0)
        )
        uniforms.stir.z = turned(uniforms.stir.z, hues[0])
        layerHues = SIMD3(
            turned(layerHues.x, hues[2]), turned(layerHues.y, hues[3]),
            turned(layerHues.z, hues[1]))
    }

    /// Each channel of the slow trails' fade time as a share of the longest, `amount` of the way
    /// from alike, for music of `warmth`: cooling into violet or embers, or into a scheme's ends.
    func trailScales(amount: Float, warmth: Float) -> SIMD3<Float> {
        let own = TrailCooling.scales(amount: amount, warmth: warmth)
        guard let direction, direction.scheme != nil else { return own }
        let schemed = TrailCooling.scales(
            amount: amount, warmth: warmth,
            cool: TrailCooling.cooling(into: schemeShow.colors.deep),
            warm: TrailCooling.cooling(into: schemeShow.colors.lit))
        return own + (schemed - own) * direction.schemeShare
    }
}
