import Analysis
import simd

/// One orb as the shaders read it, all float4s like `FlockUniforms`.
package struct Orb: Equatable {
    /// xyz: the center, w: the radius, in world units.
    package var center: SIMD4<Float>
    /// xyz: the unit axis it spins about, w: its strength.
    package var axis: SIMD4<Float>
    /// rgb: its color in linear light, w: its onset pulse, 1 at an onset and decaying.
    package var color: SIMD4<Float>
    /// x, y: its center on the target in pixels, z: its radius in pixels, which the renderer
    /// fills in from the camera; w: the onset pulse eased in over the attack, which the forces
    /// read, so the shape and the kick don't jump in one frame while the burst still does.
    package var screen: SIMD4<Float>
    /// x: the seconds since its onset last rose, y: how far it rose, which the kick's ripple
    /// is delayed by distance from (ADR 0259); zw: unused.
    var ripple = SIMD4<Float>.zero

    /// Its center in world units.
    package var position: SIMD3<Float> { SIMD3(center.x, center.y, center.z) }
}

/// The orbs that push the flock (ADR 0244): one per band group, each on a slow path inside the
/// bounds with an axis that drifts, its radius and strength following its bands and jumping
/// with its group's onset. Values in, values out: the time is given, so a run repeats. With
/// nothing tapped the orbs idle at a low strength, so the flock still moves. There are from 2 to
/// `most` of them, as the Orbs parameter or the look asks (ADR 0247), and the look arranges them
/// (ADR 0248). A change of count or arrangement doesn't jolt: an orb leaving shrinks and loses
/// its pull and light over the Orb Fade Time before it's dropped, a new one grows from nothing,
/// and the corners and the bands each orb follows cross-fade; only a burst changes them at once.
package struct Orbs {
    package static let most = 8
    static let fewest = 2
    /// The analyzer's three groups of the 16 `LiveFeatures` bands (ADR 0243), low first; the
    /// low one is also what the director reads as the bass.
    package static let groups = [0..<5, 5..<11, 11..<16]
    static var lowBands: Range<Int> { groups[0] }

    /// The mean of `bands`' low group, 0 to 1: the bass.
    static func lowMean(_ bands: SIMD16<Float>) -> Float {
        var level: Float = 0
        for band in lowBands { level += bands[band] }
        return level / Float(lowBands.count)
    }
    /// How far each orb moves in and out along its own slow swing, as a share of the path's
    /// radius, on its paths.
    static let pathSwing: Float = 0.3
    /// How fast the orbs' corners turn, about an axis that drifts.
    static let turnRadiansPerSecond: Float = 0.09
    /// The longest an onset's age is kept, in seconds: past it no ripple is still on its way.
    static let longestRipple: Float = 30
    /// How fast paired orbs circle each other, and how far together they come.
    static let pairRadiansPerSecond: Float = 0.8
    static let pairCloser: Float = 0.7

    /// Where `count` orbs sit in an arrangement, the bands each follows and which onset kicks
    /// it (0 low, 1 mid, 2 high), for all `most` slots: those past `count` keep what they had,
    /// so a leaving orb shrinks where it was.
    package struct Layout: Equatable {
        package var count: Int
        package var arrangement: OrbArrangement
        var corners: [SIMD3<Float>]
        package var bands: [Range<Int>]
        package var onsets: [Int]
        /// How far the orbs swing in and out, and how fast the whole arrangement turns, as a
        /// share of `turnRadiansPerSecond`.
        var swing: Float
        var turn: Float

        /// The low group gets a quarter of the orbs, at least one; the high group a quarter, at
        /// least one from three orbs up; the mid group the rest, and with two orbs the mid and
        /// high bands together. A group's bands are split evenly over its orbs.
        package static func make(_ count: Int, _ arrangement: OrbArrangement, keeping: Layout?)
            -> Layout
        {
            precondition((fewest...most).contains(count), "\(count) orbs")
            let low = max(1, count / 4)
            let high = count >= 3 ? max(1, count / 4) : 0
            let mid = count - low - high
            var bands: [Range<Int>] = []
            var onsets: [Int] = []
            let midBands = high > 0 ? groups[1] : groups[1].lowerBound..<groups[2].upperBound
            for (group, (range, orbs)) in [(groups[0], low), (midBands, mid), (groups[2], high)]
                .enumerated() where orbs > 0
            {
                for index in 0..<orbs {
                    let start = range.lowerBound + range.count * index / orbs
                    let end = range.lowerBound + range.count * (index + 1) / orbs
                    bands.append(start..<max(end, start + 1))
                    onsets.append(group)
                }
            }
            var corners: [SIMD3<Float>]
            let swing: Float
            let turn: Float
            switch arrangement {
            case .director, .paths:
                corners = Orbs.corners(count)
                (swing, turn) = (pathSwing, 1)
            case .ring:
                corners = (0..<count).map { index in
                    let angle = 2 * Float.pi * Float(index) / Float(count)
                    return SIMD3(cos(angle), 0, sin(angle))
                }
                (swing, turn) = (0, 2)
            case .line:
                corners = (0..<count).map { index in
                    SIMD3(-1 + 2 * Float(index) / Float(count - 1), 0, 0)
                }
                (swing, turn) = (0.15, 0.6)
            case .solid:
                corners =
                    count == 8
                    ? (0..<8).map { index -> SIMD3<Float> in
                        let x: Float = index & 1 == 0 ? -1 : 1
                        let y: Float = index & 2 == 0 ? -1 : 1
                        let z: Float = index & 4 == 0 ? -1 : 1
                        return SIMD3(x, y, z) / Float(3).squareRoot()
                    } : Orbs.corners(count)
                (swing, turn) = (0, 1.5)
            }
            let kept = keeping ?? Layout.filler
            for index in count..<most {
                corners.append(kept.corners[index])
                bands.append(kept.bands[index])
                onsets.append(kept.onsets[index])
            }
            return Layout(
                count: count, arrangement: arrangement, corners: corners, bands: bands,
                onsets: onsets, swing: swing, turn: turn)
        }

        /// What slots no layout has filled yet hold: the corners of `most` on the sphere and
        /// the top band.
        private static let filler = Layout(
            count: 0, arrangement: .paths, corners: Orbs.corners(most),
            bands: Array(repeating: groups[2].upperBound - 1..<groups[2].upperBound, count: most),
            onsets: Array(repeating: 2, count: most), swing: pathSwing, turn: 1)
    }

    /// The active orbs, the low ones first: those the layout holds and those still fading out.
    /// Their `screen`'s x, y and z are the renderer's to fill in.
    package private(set) var orbs: [Orb]
    /// The bands each active orb follows and which onset kicks it, as the layout it is going to
    /// has them.
    package private(set) var bands: [Range<Int>]
    package private(set) var onsets: [Int]
    /// The layout the orbs come from and the one they go to, and how far between, 0 to 1.
    private var from: Layout
    package private(set) var layout: Layout
    private var share: Float = 1
    /// How far each slot is in the picture, 0 to 1.
    private(set) var presence: [Float]
    /// Each slot's band energy and onset pulse, eased toward the features' (ADR 0245).
    private var energies: [Float]
    private var pulses: [Float]
    /// Each slot's raw onset pulse at the last step, and the seconds since it rose and how far.
    private var rawPulses: [Float]
    private var onsetAges: [Float]
    private var onsetSizes: [Float]
    private var turnAngle: Float = 0
    private var pairAngle: Float = 0
    private var updated = false
    /// Where each active orb is this step, kept so a frame allocates nothing.
    private var centers: [SIMD3<Float>] = []

    package init(count: Int = Int(Tune.orbCount.defaultValue)) {
        layout = Layout.make(count, .paths, keeping: nil)
        from = layout
        presence = (0..<Self.most).map { $0 < count ? 1 : 0 }
        energies = Array(repeating: 0, count: Self.most)
        pulses = Array(repeating: 0, count: Self.most)
        rawPulses = Array(repeating: 0, count: Self.most)
        onsetAges = Array(repeating: Self.longestRipple, count: Self.most)
        onsetSizes = Array(repeating: 0, count: Self.most)
        orbs = []
        bands = []
        onsets = []
        resizeActive()
    }

    /// Moves each orb out along the unit `axis` to `stretch` times its distance along it, so the
    /// orbs lie across a wide canvas as they do across the ball.
    package mutating func widen(along axis: SIMD3<Float>, by stretch: Float) {
        guard stretch != 1 else { return }
        for index in orbs.indices {
            let place = orbs[index].position
            let moved = place + (stretch - 1) * simd_dot(place, axis) * axis
            orbs[index].center = SIMD4(moved, orbs[index].center.w)
        }
    }

    /// The renderer writes each orb's place on the target.
    package mutating func setScreen(_ index: Int, _ place: SIMD3<Float>) {
        orbs[index].screen = SIMD4(place, orbs[index].screen.w)
    }

    /// The orbs' colors `share` of the way to a scheme's (ADR 0567).
    package mutating func recolor(_ colors: ColorScheme.Colors, share: Float) {
        for index in orbs.indices {
            let own = orbs[index].color
            let color = SIMD3(own.x, own.y, own.z)
            orbs[index].color = SIMD4(color + (colors.orb(index) - color) * share, own.w)
        }
    }

    /// Clears the onset ripple ages on a track change so no ripple carries over.
    package mutating func resetRipples() {
        rawPulses = Array(repeating: 0, count: Self.most)
        onsetAges = Array(repeating: Self.longestRipple, count: Self.most)
        onsetSizes = Array(repeating: 0, count: Self.most)
        for index in orbs.indices { orbs[index].ripple = SIMD4(Self.longestRipple, 0, 0, 0) }
    }

    /// Makes the active arrays as long as the slots in the picture, only when that changes.
    private mutating func resizeActive() {
        let lit = presence.lastIndex { $0 > 0 }.map { $0 + 1 } ?? 0
        let active = max(layout.count, lit)
        // A frame allocates nothing: the arrays are made again only when they differ.
        if !bands.elementsEqual(layout.bands[0..<active]) {
            bands = Array(layout.bands[0..<active])
        }
        if !onsets.elementsEqual(layout.onsets[0..<active]) {
            onsets = Array(layout.onsets[0..<active])
        }
        guard active != orbs.count else { return }
        if active < orbs.count {
            orbs.removeLast(orbs.count - active)
        } else {
            orbs += Array(
                repeating: Orb(center: .zero, axis: .zero, color: .zero, screen: .zero),
                count: active - orbs.count)
        }
    }

    /// Moves the orbs to where they are `seconds` along their paths, sized and lit by
    /// `features`, their hues `huePhase` turns into the hue's swing. The renderer keeps both
    /// clocks, so a change of path speed or drift period doesn't make them jump. The band
    /// energy and the pulse that size and strengthen an orb ease toward the features' over
    /// `dt`, so the force field around it changes over the attack instead of in one frame.
    /// `count` orbs, or the Orbs parameter's, in `arrangement`, `pairing` of the way to pairs
    /// that circle each other; `atOnce` takes a new count or arrangement in this step. Each
    /// orb leans `along` a way by its band group's `lean`, a share of `StereoVisuals.lean` of
    /// its path's radius: the camera's right, toward the side the group is panned to.
    package mutating func update(
        _ features: LiveFeatures, seconds: Float, huePhase: Float, dt: Float,
        tuning: some TuningReading, count: Int? = nil, arrangement: OrbArrangement = .paths,
        pairing: Float = 0, atOnce: Bool = false, lean: SIMD3<Float> = .zero,
        along: SIMD3<Float> = .zero
    ) {
        // With no time to ease over, the value follows at once, except in a step of zero,
        // which changes nothing.
        func eased(_ seconds: Float) -> Float {
            seconds > 0 ? 1 - exp(-dt / seconds) : (dt > 0 ? 1 : 0)
        }
        let wanted = count ?? Int(tuning.float(.orbCount).rounded())
        if wanted != layout.count || arrangement != layout.arrangement {
            from = mixedLayout
            layout = Layout.make(wanted, arrangement, keeping: from)
            share = 0
        }
        // The first update takes its layout at once, since nothing has been drawn.
        let fadeSeconds = atOnce || !updated ? 0 : tuning.float(.orbFade)
        updated = true
        let fade = fadeSeconds > 0 ? dt / fadeSeconds : 1
        share = min(share + fade, 1)
        for index in presence.indices {
            let target: Float = index < layout.count ? 1 : 0
            presence[index] += min(max(target - presence[index], -fade), fade)
        }
        resizeActive()
        let s = share * share * (3 - 2 * share)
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
        let swingShare = from.swing + (layout.swing - from.swing) * s
        turnAngle += dt * Self.turnRadiansPerSecond * (from.turn + (layout.turn - from.turn) * s)
        pairAngle += dt * Self.pairRadiansPerSecond * pairing
        let turnAxis = simd_normalize(
            SIMD3(sin(0.031 * seconds), 1, cos(0.023 * seconds) * 0.5))
        let turn = simd_quatf(angle: turnAngle, axis: turnAxis)
        func energy(_ range: Range<Int>) -> Float {
            var sum: Float = 0
            for band in range { sum += features.bands[band] }
            return min(max(sum / Float(range.count), 0), 1)
        }
        func pulse(_ group: Int) -> Float { min(max(features.onsets[group], 0), 1) }
        centers.removeAll(keepingCapacity: true)
        centers.append(contentsOf: repeatElement(.zero, count: orbs.count))
        for index in orbs.indices {
            let phase = Float(index) * 2.39996
            let targetEnergy: Float
            let targetPulse: Float
            if features.isTapped {
                let before = energy(from.bands[index])
                targetEnergy = before + (energy(layout.bands[index]) - before) * s
                let was = pulse(from.onsets[index])
                targetPulse = was + (pulse(layout.onsets[index]) - was) * s
            } else {
                targetEnergy = 0
                targetPulse = 0
            }
            energies[index] += (targetEnergy - energies[index]) * energyShare
            pulses[index] += (targetPulse - pulses[index]) * pulseShare
            let shaped = energies[index]
            let kick = pulses[index]
            let here = presence[index]
            let strength =
                (idleStrength + bandStrength * shaped * shaped + onsetStrength * kick) * here
            // Never quite 0, since the forces divide by it; at no strength it does nothing.
            let radius =
                restRadius * (1 + bandSwell * shaped + onsetSwell * kick) * max(here, 0.01)
            // Frequencies a few hundredths of a radian a second, different for each orb, so
            // the paths never line up or repeat soon.
            let swing = 1 + swingShare * sin(0.13 * (1 + 0.29 * Float(index)) * seconds + phase)
            let corner = from.corners[index] + (layout.corners[index] - from.corners[index]) * s
            centers[index] = turn.act(corner) * (pathRadius * swing)
            if lean != .zero {
                centers[index] +=
                    along * (lean[layout.onsets[index]] * StereoVisuals.lean * pathRadius)
            }
            let g = SIMD3<Float>(0.037, 0.029, 0.043) * (1 + 0.31 * Float(index))
            let axis = simd_normalize(
                SIMD3(
                    sin(g.x * seconds + phase), cos(g.y * seconds + 2 * phase),
                    0.6 + sin(g.z * seconds + phase + 1)))
            orbs[index].center.w = radius
            orbs[index].axis = SIMD4(axis, strength)
            orbs[index].color = SIMD4(
                Self.linearColor(hue: hue + hueStep * Float(index), saturation: saturation),
                features.isTapped ? pulse(layout.onsets[index]) : 0)
            orbs[index].screen.w = kick
            // When its onset rose, for the kick's ripple (ADR 0259).
            let raw = features.isTapped ? pulse(layout.onsets[index]) : 0
            if dt > 0 {
                if FlockEvents.isOnset(raw, after: rawPulses[index]) {
                    onsetAges[index] = 0
                    onsetSizes[index] = raw - rawPulses[index]
                } else {
                    onsetAges[index] = min(onsetAges[index] + dt, Self.longestRipple)
                }
                rawPulses[index] = raw
            }
            orbs[index].ripple = SIMD4(onsetAges[index], onsetSizes[index], 0, 0)
        }
        // Pairs come together and circle each other, then part as the pairing falls.
        if pairing > 0 {
            for first in stride(from: 0, to: centers.count - 1, by: 2) {
                let middle = (centers[first] + centers[first + 1]) / 2
                let half = (centers[first] - centers[first + 1]) / 2
                guard simd_length(half) > 1e-4 else { continue }
                let around = simd_normalize(simd_cross(half, SIMD3(0.3, 1, 0.2)))
                let circled =
                    simd_quatf(angle: pairAngle, axis: around).act(half)
                    * (1 - Self.pairCloser * pairing)
                let moved = half + (circled - half) * pairing
                centers[first] = middle + moved
                centers[first + 1] = middle - moved
            }
        }
        for index in orbs.indices {
            orbs[index].center = SIMD4(centers[index], orbs[index].center.w)
        }
    }

    /// The layout partway from `from` to `layout`, for a change that comes before the last
    /// one is done.
    private var mixedLayout: Layout {
        let s = share * share * (3 - 2 * share)
        var mixed = s >= 0.5 ? layout : from
        mixed.corners = zip(from.corners, layout.corners).map { $0 + ($1 - $0) * s }
        mixed.swing = from.swing + (layout.swing - from.swing) * s
        mixed.turn = from.turn + (layout.turn - from.turn) * s
        return mixed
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
