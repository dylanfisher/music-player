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
    /// x, y: its center on the target in pixels, z: its radius in pixels, which the renderer
    /// fills in from the camera; w: the onset pulse eased in over the attack, which the forces
    /// read, so the shape and the kick don't jump in one frame while the burst still does.
    var screen: SIMD4<Float>

    /// Its center in world units.
    var position: SIMD3<Float> { SIMD3(center.x, center.y, center.z) }
}

/// The orbs that push the flock (ADR 0244): one per band group, each on a slow path inside the
/// bounds with an axis that drifts, its radius and strength following its bands and jumping
/// with its group's onset. Values in, values out: the time is given, so a run repeats. With
/// nothing tapped the orbs idle at a low strength, so the flock still moves. There are from 2 to
/// `most` of them, as the Orbs parameter asks (ADR 0247).
struct Orbs {
    static let most = 8
    static let fewest = 2
    /// The analyzer's three groups of the 16 `LiveFeatures` bands (ADR 0243), low first; the
    /// low one is also what the director reads as the bass.
    static let groups = [0..<5, 5..<11, 11..<16]
    static var lowBands: Range<Int> { groups[0] }
    /// How far each orb moves in and out along its own slow swing, as a share of the path's
    /// radius.
    static let pathSwing: Float = 0.3
    /// How fast the orbs' corners turn, about an axis that drifts.
    static let turnRadiansPerSecond: Float = 0.09

    /// The active orbs, the low ones first. Their `screen`'s x, y and z are the renderer's to
    /// fill in.
    private(set) var orbs: [Orb]
    /// The bands each orb follows, and which onset kicks it (0 low, 1 mid, 2 high).
    private(set) var bands: [Range<Int>]
    private(set) var onsets: [Int]
    /// Where each orb sits before its path moves it.
    private var corners: [SIMD3<Float>]
    /// Each orb's band energy and onset pulse, eased toward the features' (ADR 0245).
    private var energies: [Float]
    private var pulses: [Float]

    init(count: Int = Int(Tune.orbCount.defaultValue)) {
        orbs = []
        bands = []
        onsets = []
        corners = []
        energies = []
        pulses = []
        arrange(count)
    }

    /// The renderer writes each orb's place on the target.
    mutating func setScreen(_ index: Int, _ place: SIMD3<Float>) {
        orbs[index].screen = SIMD4(place, orbs[index].screen.w)
    }

    /// Lays out `count` orbs: the low group gets a quarter of them, at least one; the high
    /// group a quarter, at least one from three orbs up; the mid group the rest, and with two
    /// orbs the mid and high bands together. A group's bands are split evenly over its orbs.
    private mutating func arrange(_ count: Int) {
        precondition((Self.fewest...Self.most).contains(count), "\(count) orbs")
        let low = max(1, count / 4)
        let high = count >= 3 ? max(1, count / 4) : 0
        let mid = count - low - high
        bands = []
        onsets = []
        let midBands =
            high > 0 ? Self.groups[1] : Self.groups[1].lowerBound..<Self.groups[2].upperBound
        for (group, (range, orbs)) in [
            (Self.groups[0], low), (midBands, mid), (Self.groups[2], high),
        ].enumerated() where orbs > 0 {
            for index in 0..<orbs {
                let start = range.lowerBound + range.count * index / orbs
                let end = range.lowerBound + range.count * (index + 1) / orbs
                bands.append(start..<max(end, start + 1))
                onsets.append(group)
            }
        }
        corners = Self.corners(count)
        orbs = Array(
            repeating: Orb(center: .zero, axis: .zero, color: .zero, screen: .zero), count: count)
        energies = Array(repeating: 0, count: count)
        pulses = Array(repeating: 0, count: count)
    }

    /// `count` points on the unit sphere as far from each other as they go, by repelling them
    /// from a spiral of starting points: opposite for two, a triangle for three, a tetrahedron
    /// for four. Their mean is the center, so the orbs keep the flock balanced.
    static func corners(_ count: Int) -> [SIMD3<Float>] {
        var points = (0..<count).map { index -> SIMD3<Float> in
            let z = 1 - (2 * Float(index) + 1) / Float(count)
            let r = (1 - z * z).squareRoot()
            let angle = Float(index) * 2.39996
            return SIMD3(r * cos(angle), r * sin(angle), z)
        }
        for _ in 0..<400 {
            var pushed = points
            for i in points.indices {
                var push = SIMD3<Float>.zero
                for j in points.indices where j != i {
                    let away = points[i] - points[j]
                    let distance = max(simd_length(away), 1e-3)
                    push += away / (distance * distance * distance)
                }
                pushed[i] = simd_normalize(points[i] + 0.05 * push)
            }
            points = pushed
        }
        // Turned so the first two sit where a tetrahedron's first two corners did, toward
        // (1, 1, 1) and (1, −1, −1), so four orbs start where they always have.
        let first = simd_normalize(SIMD3<Float>(1, 1, 1))
        let second = simd_normalize(SIMD3<Float>(1, -1, -1))
        let onto = simd_quatf(from: points[0], to: first)
        points = points.map { onto.act($0) }
        func across(_ p: SIMD3<Float>) -> SIMD3<Float> { p - simd_dot(p, first) * first }
        // Two orbs sit opposite, with nothing to turn about the first.
        guard simd_length(across(points[1])) > 1e-3 else { return points }
        let from = simd_normalize(across(points[1]))
        let to = simd_normalize(across(second))
        let angle = atan2(simd_dot(simd_cross(from, to), first), simd_dot(from, to))
        let around = simd_quatf(angle: angle, axis: first)
        return points.map { around.act($0) }
    }

    /// Moves the orbs to where they are `seconds` along their paths, sized and lit by
    /// `features`, their hues `huePhase` turns into the hue's swing. The renderer keeps both
    /// clocks, so a change of path speed or drift period doesn't make them jump. The band
    /// energy and the pulse that size and strengthen an orb ease toward the features' over
    /// `dt`, so the force field around it changes over the attack instead of in one frame.
    mutating func update(
        _ features: LiveFeatures, seconds: Float, huePhase: Float, dt: Float,
        tuning: some TuningReading
    ) {
        // With no time to ease over, the value follows at once, except in a step of zero,
        // which changes nothing.
        func eased(_ seconds: Float) -> Float {
            seconds > 0 ? 1 - exp(-dt / seconds) : (dt > 0 ? 1 : 0)
        }
        let energyShare = eased(tuning.float(.orbEase))
        let pulseShare = eased(tuning.float(.orbAttack))
        let hue =
            tuning.float(.baseHue) + tuning.float(.hueBand) * sin(2 * .pi * huePhase)
        let idleStrength = tuning.float(.idleStrength)
        let bandStrength = tuning.float(.bandStrength)
        let onsetStrength = tuning.float(.onsetStrength)
        let restRadius = tuning.float(.orbRadius)
        let bandSwell = tuning.float(.bandSwell)
        let onsetSwell = tuning.float(.onsetSwell)
        let pathRadius = tuning.float(.pathRadius)
        let hueStep = tuning.float(.hueStep)
        let saturation = tuning.float(.saturation)
        let wanted = Int(tuning.float(.orbCount).rounded())
        if wanted != orbs.count { arrange(wanted) }
        let turnAxis = simd_normalize(
            SIMD3(sin(0.031 * seconds), 1, cos(0.023 * seconds) * 0.5))
        let turn = simd_quatf(angle: Self.turnRadiansPerSecond * seconds, axis: turnAxis)
        for index in orbs.indices {
            let phase = Float(index) * 2.39996
            let energy: Float
            let pulse: Float
            if features.isTapped {
                let group = bands[index]
                var sum: Float = 0
                for band in group { sum += features.bands[band] }
                energy = min(max(sum / Float(group.count), 0), 1)
                pulse = min(max(features.onsets[onsets[index]], 0), 1)
            } else {
                energy = 0
                pulse = 0
            }
            energies[index] += (energy - energies[index]) * energyShare
            pulses[index] += (pulse - pulses[index]) * pulseShare
            let shaped = energies[index]
            let kick = pulses[index]
            let strength = idleStrength + bandStrength * shaped * shaped + onsetStrength * kick
            let radius = restRadius * (1 + bandSwell * shaped + onsetSwell * kick)
            // Frequencies a few hundredths of a radian a second, different for each orb, so
            // the paths never line up or repeat soon.
            let swing = 1 + Self.pathSwing * sin(0.13 * (1 + 0.29 * Float(index)) * seconds + phase)
            let center = turn.act(corners[index]) * (pathRadius * swing)
            let g = SIMD3<Float>(0.037, 0.029, 0.043) * (1 + 0.31 * Float(index))
            let axis = simd_normalize(
                SIMD3(
                    sin(g.x * seconds + phase), cos(g.y * seconds + 2 * phase),
                    0.6 + sin(g.z * seconds + phase + 1)))
            orbs[index].center = SIMD4(center, radius)
            orbs[index].axis = SIMD4(axis, strength)
            orbs[index].color = SIMD4(
                Self.linearColor(hue: hue + hueStep * Float(index), saturation: saturation),
                pulse)
            orbs[index].screen.w = kick
        }
    }

    /// What `orb` does to a particle at `p`, the force `steerParticles` applies, stated in
    /// Swift so the tests can check it.
    static func acceleration(at p: SIMD3<Float>, from orb: Orb, tuning: TuningValues)
        -> SIMD3<Float>
    {
        let shell = tuning.float(.orbShell)
        let reach = tuning.float(.orbReach)
        let offset = p - SIMD3(orb.center.x, orb.center.y, orb.center.z)
        let distance = simd_length(offset)
        guard distance > 1e-6 else { return .zero }
        let outward = offset / distance
        let x = distance / orb.center.w
        let falloff = exp(-(x / reach) * (x / reach))
        let strength = orb.axis.w
        let radial =
            strength
            * (tuning.float(.orbRepulsion) * max(shell - x, 0)
                - tuning.float(.orbAttraction) * max(x - shell, 0)) * falloff
            + tuning.float(.onsetKick) * orb.screen.w * exp(-(x / (2 * shell)) * (x / (2 * shell)))
        let axis = SIMD3(orb.axis.x, orb.axis.y, orb.axis.z)
        let around = strength * tuning.float(.orbSpin) * min(x / shell, 1) * falloff
        return radial * outward + around * simd_cross(axis, outward)
    }

    /// A hue, 0 to 1 around the wheel, at `saturation` and full value, in linear light by a
    /// cubic close to the sRGB curve.
    static func linearColor(hue: Float, saturation: Float) -> SIMD3<Float> {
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
