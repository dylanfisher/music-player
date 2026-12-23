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
        let hues = uniforms.stir.z + Colorist.accentHues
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
}
