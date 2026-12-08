import Analysis
import simd

/// One orb as the shaders read it, all float4s like `FlockUniforms`.
struct Orb: Equatable {
    /// xyz: the center, w: the radius, in world units.
    var center: SIMD4<Float>
    /// xyz: the unit axis it spins about, w: its strength.
    var axis: SIMD4<Float>
    /// rgb: its color in linear light, w: its onset pulse, 1 at an onset and decaying.
    var color: SIMD4<Float>
    /// x, y: its center on the target in pixels, z: its radius in pixels; the renderer fills it
    /// in from the camera.
    var screen: SIMD4<Float>
}

/// The orbs that push the flock (ADR 0244): one per band group, each on a slow path inside the
/// bounds with an axis that drifts, its radius and strength following its bands and jumping
/// with its group's onset. Values in, values out: the time is given, so a run repeats. With
/// nothing tapped the orbs idle at a low strength, so the flock still moves.
struct Orbs {
    /// The bands each orb follows, of the 16 `LiveFeatures` has: the analyzer's low group, its
    /// mid group split in two, and its high group (ADR 0243).
    static let bands = [0..<5, 5..<8, 8..<11, 11..<16]
    /// Which onset kicks each orb: low, mid, mid, high.
    static let onsets = [0, 1, 1, 2]
    static var count: Int { bands.count }

    // The force each orb puts on a particle, in world units per second squared at full
    // strength, and its shape in orb radii. One definition: the shaders get these as uniforms.
    /// Inward pull per radius outside the shell.
    static let attraction: Float = 0.5
    /// Outward push per radius inside the shell.
    static let repulsion: Float = 6
    /// Push along the orb's spin, around its axis, at the shell.
    static let spin: Float = 3
    /// Outward push at full onset pulse.
    static let kick: Float = 5
    /// The radius, in orb radii, where repulsion gives way to attraction: particles gather in
    /// a shell there rather than collapse onto the orb.
    static let shell: Float = 2.2
    /// How far the force reaches, in orb radii: it falls off as e^(−(d/reach)²).
    static let reach: Float = 7

    /// Strength with nothing tapped, and how strength follows the bands and the onset.
    static let idleStrength: Float = 0.3
    static let bandStrength: Float = 0.9
    static let onsetStrength: Float = 0.8
    /// The radius at rest, in world units, and how much the bands and the onset swell it.
    static let restRadius: Float = 0.07
    static let bandSwell: Float = 0.6
    static let onsetSwell: Float = 0.5
    /// Where each orb sits before its path moves it: the corners of a tetrahedron, so the
    /// orbs stay spread out and balanced about the center and the flock with them.
    static let corners: [SIMD3<Float>] = [
        SIMD3(1, 1, 1), SIMD3(1, -1, -1), SIMD3(-1, 1, -1), SIMD3(-1, -1, 1),
    ].map { simd_normalize($0) }
    /// How far from the center the orbs sit, inside the unit bounding sphere, and how far each
    /// moves in and out along its own slow swing.
    static let pathRadius: Float = 0.55
    static let pathSwing: Float = 0.3
    /// How fast the tetrahedron turns, about an axis that drifts.
    static let turnRadiansPerSecond: Float = 0.09

    /// The palette: each orb's hue a step from the last around a base hue that swings slowly
    /// between cyan and violet, so the colors stay related and change over minutes.
    static let baseHue: Float = 0.6
    static let hueSwing: Float = 0.08
    static let hueSwingSeconds: Float = 300
    static let hueStep: Float = 0.045
    static let saturation: Float = 0.7

    /// Their `screen` is the renderer's to fill in.
    var orbs: [Orb]

    init() {
        orbs = Array(
            repeating: Orb(center: .zero, axis: .zero, color: .zero, screen: .zero),
            count: Self.count)
    }

    /// Moves the orbs to where they are `seconds` into the run, sized and lit by `features`.
    mutating func update(_ features: LiveFeatures, seconds: Float) {
        let hue = Self.baseHue + Self.hueSwing * sin(2 * .pi * seconds / Self.hueSwingSeconds)
        let turnAxis = simd_normalize(
            SIMD3(sin(0.031 * seconds), 1, cos(0.023 * seconds) * 0.5))
        let turn = simd_quatf(angle: Self.turnRadiansPerSecond * seconds, axis: turnAxis)
        for index in orbs.indices {
            let phase = Float(index) * 2.39996
            let energy: Float
            let pulse: Float
            if features.isTapped {
                let group = Self.bands[index]
                var sum: Float = 0
                for band in group { sum += features.bands[band] }
                energy = min(max(sum / Float(group.count), 0), 1)
                pulse = min(max(features.onsets[Self.onsets[index]], 0), 1)
            } else {
                energy = 0
                pulse = 0
            }
            let strength =
                Self.idleStrength + Self.bandStrength * energy * energy + Self.onsetStrength * pulse
            let radius = Self.restRadius * (1 + Self.bandSwell * energy + Self.onsetSwell * pulse)
            // Frequencies a few hundredths of a radian a second, different for each orb, so
            // the paths never line up or repeat soon.
            let swing = 1 + Self.pathSwing * sin(0.13 * (1 + 0.29 * Float(index)) * seconds + phase)
            let center = turn.act(Self.corners[index]) * (Self.pathRadius * swing)
            let g = SIMD3<Float>(0.037, 0.029, 0.043) * (1 + 0.31 * Float(index))
            let axis = simd_normalize(
                SIMD3(
                    sin(g.x * seconds + phase), cos(g.y * seconds + 2 * phase),
                    0.6 + sin(g.z * seconds + phase + 1)))
            orbs[index].center = SIMD4(center, radius)
            orbs[index].axis = SIMD4(axis, strength)
            orbs[index].color = SIMD4(
                Self.linearColor(hue: hue + Self.hueStep * Float(index)), pulse)
        }
    }

    /// The force constants as the shaders read them: x attraction, y repulsion, z spin, w kick.
    static var forces: SIMD4<Float> { SIMD4(attraction, repulsion, spin, kick) }

    /// What `orb` does to a particle at `p`, the force `steerParticles` applies, stated in
    /// Swift so the tests can check it.
    static func acceleration(at p: SIMD3<Float>, from orb: Orb) -> SIMD3<Float> {
        let offset = p - SIMD3(orb.center.x, orb.center.y, orb.center.z)
        let distance = simd_length(offset)
        guard distance > 1e-6 else { return .zero }
        let outward = offset / distance
        let x = distance / orb.center.w
        let falloff = exp(-(x / reach) * (x / reach))
        let strength = orb.axis.w
        let radial =
            strength * (repulsion * max(shell - x, 0) - attraction * max(x - shell, 0)) * falloff
            + kick * orb.color.w * exp(-(x / (2 * shell)) * (x / (2 * shell)))
        let axis = SIMD3(orb.axis.x, orb.axis.y, orb.axis.z)
        let around = strength * spin * min(x / shell, 1) * falloff
        return radial * outward + around * simd_cross(axis, outward)
    }

    /// A hue, 0 to 1 around the wheel, at `saturation` and full value, in linear light by a
    /// cubic close to the sRGB curve.
    static func linearColor(hue: Float) -> SIMD3<Float> {
        let h = (hue - hue.rounded(.down)) * 6
        let c = saturation
        let x = c * (1 - abs(h.truncatingRemainder(dividingBy: 2) - 1))
        let rgb: SIMD3<Float>
        switch h {
        case ..<1: rgb = SIMD3(c, x, 0)
        case ..<2: rgb = SIMD3(x, c, 0)
        case ..<3: rgb = SIMD3(0, c, x)
        case ..<4: rgb = SIMD3(0, x, c)
        case ..<5: rgb = SIMD3(x, 0, c)
        default: rgb = SIMD3(c, 0, x)
        }
        let gamma = rgb + (1 - c)
        return gamma * gamma * (0.5 + 0.5 * gamma)
    }
}
