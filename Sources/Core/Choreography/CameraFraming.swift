import simd

/// How a formation prefers to be framed by the camera (ADR 0256): an axis alignment hint
/// (positive looks down the formation's axis, negative looks side-on across it, 0 is neutral),
/// a preferred elevation angle in radians (weighted by `elevationWeight`), and a distance scale
/// bias (1 is neutral, < 1 pulls closer, > 1 pulls back).
///
/// Future formations (such as phase 99u) supply a `CameraFraming` in `Formation.cameraFraming`;
/// `LookShape` carries and crossfades it automatically without touching the renderer.
package struct CameraFraming: Equatable {
    /// Positive biases the camera toward looking along the formation's axis (`rings`, `columns`);
    /// negative biases toward side-on (`sheets`); 0 leaves axis alignment unbiased.
    var axisAlignment: Float = 0
    /// With a positive alignment, how far off the axis the camera is biased toward, in radians:
    /// 0 looks straight down it. A torus or a knot seen down its axis turns in the plane of
    /// the screen and shows no depth, so the shapes aim 30° to 45° off it (99u's Legibility).
    var axisAngle: Float = 0
    /// Preferred elevation angle in radians.
    package var elevation: Float = 0
    /// How strongly `elevation` pulls the camera's elevation, 0 to 1.
    var elevationWeight: Float = 0
    /// Multiplier on camera distance (1 is neutral, < 1 closer/immersive, > 1 wider).
    var distanceScale: Float = 1
    /// How strongly the camera is biased toward `endAngle` off one end of the axis, signed by
    /// the end, 0 for none: a cannon's mouth (ADR 0511). `axisAlignment` picks the nearer end,
    /// so side-on, between the two, it lets go; this keeps one, so it holds there too.
    var end: Float = 0
    static let endAngle: Float = 0.9

    package static let neutral = CameraFraming()
    /// Looking down the formation's axis, for the organic treatment's views along and among
    /// a form (ADR 0276).
    static let downTheAxis = CameraFraming(axisAlignment: 1)
    /// The fountain's jets (ADR 0283), tilted: 66° off their axis at the bias's full weight
    /// (an alignment past 1 / `axisBiasStrength`), so the jets run most of their length
    /// across the frame and the disc shows as an ellipse, not a line or a dot. The camera's
    /// distance is the field forms' views' (ADR 0287): a long jet leaves the frame.
    static let jets = CameraFraming(axisAlignment: 1.6, axisAngle: 1.15)

    /// The mirror's planes' framing under the organic treatment (ADR 0351): 0.7 rad off the
    /// axis, from where no turn about it brings a plane, leaning 0.7 rad from the axis, edge-on.
    static let planes = CameraFraming(axisAlignment: 0.8, axisAngle: 0.7)

    /// The tunnel's walls' framing under the organic treatment (ADR 0352): 0.9 rad off its
    /// axis, looking down the tube at an angle, never along it.
    static let walls = CameraFraming(axisAlignment: 0.8, axisAngle: 0.9)

    /// The columns' pillars' framing under the organic treatment (ADR 0353): 1.1 rad off their
    /// length, seeing them stand in depth from a little above, never down them.
    static let pillars = CameraFraming(axisAlignment: 0.8, axisAngle: 1.1)

    /// The rings' hoops' framing under the organic treatment (ADR 0354): 0.7 rad off the axis,
    /// so the hoops' tilts part in depth and none is seen as a stack round it.
    static let hoops = CameraFraming(axisAlignment: 0.8, axisAngle: 0.7)

    /// The camera's distance from the flock's center with a field form shown (ADR 0276):
    /// `follow` of the way from the look's distance `look` to `radii` of the form's radius
    /// `formRadius`. A form's views are set in its own radii, so a larger form is seen from as
    /// far in, and inside it the camera stays inside whatever the panel's distance. The form's
    /// edge meets the frame's top and bottom at 1 / sin(fov / 2) radii, 1.74 at the default
    /// field of view; nearer, it runs out of the frame.
    /// The camera's distance the look asks for (ADR 0248): the panel's or the director's
    /// distance in `t`, moved into a takeover's field by its Takeover Distance, into the flock
    /// by the inside move and closer by the push, times the shapes' organic treatment's
    /// (ADR 0276).
    static func lookDistance(
        _ t: some TuningReading, shape: LookShape, organic: ShapeOrganic.Frame
    ) -> Float {
        t.float(.cameraDistance) * (1 + (t.float(.takeoverZoom) - 1) * shape.takeover)
            * (1 - 0.6 * shape.inside) * (1 - 0.35 * shape.push) * organic.distance
    }

    /// The framing the camera takes: the formation's, as far as a calm haze's `formationPull`
    /// keeps the shape; then the fountain's jets, as far as the fountain shows, whatever the
    /// haze, since jets seen down their axis read as a dot; then a rebuilt form's, as far as
    /// the treatment frames it and it isn't awaiting its stills; then down a field form's axis
    /// as far as its view looks along it.
    package static func active(
        shape: LookShape, formationPull: Float, organic: ShapeOrganic.Frame
    ) -> CameraFraming {
        func framed(_ kind: ShapeKind) -> Float {
            organic.held.contains(kind) ? 0 : organic.follow * shape.shapes.weight(of: kind)
        }
        return neutral.mixed(with: shape.framing, min(max(formationPull, 0), 1))
            .mixed(with: Self.jets, shape.shapes.weight(of: .fountain))
            .mixed(with: Self.planes, framed(.mirror))
            .mixed(with: Self.walls, framed(.tunnel))
            .mixed(with: Self.pillars, framed(.pillars))
            .mixed(with: Self.hoops, framed(.hoops))
            .mixed(with: downTheAxis, organic.alongAxis)
    }

    static func formDistance(
        look: Float, formRadius: Float, radii: Float, follow: Float
    ) -> Float {
        look + (formRadius * radii - look) * min(max(follow, 0), 1)
    }

    /// The camera's distance from the flock's center in a frame of `direction`, framed as the
    /// renderer frames it (`FlockRendererUniforms`): the look's, a field form's views, the cut
    /// or push, and the formation's framing. Before the camera floor, which needs the GPU's
    /// measure of the flock's reach, and an eye's own distance.
    package static func distance(of direction: Direction, base: TuningValues) -> Float {
        let shape = direction.look.shape
        let organic = direction.shapeOrganic
        let tuning = DirectedTuning(base: base, direction: direction)
        let look = lookDistance(tuning, shape: shape, organic: organic)
        let form = formDistance(
            look: look, formRadius: organic.formRadius(sphereRadius: FlockSpace.sphereRadius),
            radii: organic.formRadii, follow: organic.follow)
        return form * direction.camera.distance
            * active(
                shape: shape, formationPull: direction.ambience.formationPull, organic: organic
            ).distanceScale
    }

    /// The calm camera's journey through a field form, in the form's radii (ADR 0276): it opens
    /// outside, where the form and its flow read, glides in, stays inside a while and comes
    /// back out, then again. A track draws the stretches' lengths and the radii once; the
    /// order is always the same, so the viewer knows where they are when the frame turns to
    /// haze. Outside stands short of the 1.74 radii that frame the form whole on black.
    struct Journey: Equatable {
        static let outsideSeconds: ClosedRange<Float> = 10...20
        static let glideSeconds: ClosedRange<Float> = 18...22
        static let insideSeconds: ClosedRange<Float> = 3...8
        static let farRadii: ClosedRange<Float> = 1.3...1.5
        static let nearRadii: ClosedRange<Float> = 0.35...0.45

        var outside: Float = 15
        var glide: Float = 20
        var inside: Float = 5
        var far: Float = 1.4
        var near: Float = 0.4

        /// A track's journey, from a seed stream of its own so the showings' draws keep their
        /// order.
        init(seed: UInt32) {
            var random = SeededRandom(seed: seed ^ 0x0276_CA3E)
            func within(_ range: ClosedRange<Float>) -> Float {
                range.lowerBound + random.next() * (range.upperBound - range.lowerBound)
            }
            outside = within(Self.outsideSeconds)
            glide = within(Self.glideSeconds)
            inside = within(Self.insideSeconds)
            far = within(Self.farRadii)
            near = within(Self.nearRadii)
        }

        /// One round's length: out, in, inside and out again.
        var period: Float { outside + 2 * glide + inside }

        /// Where the camera is `seconds` into the journey. A glide eases in and out, and
        /// moves by the radii's ratio, not their difference, so the form grows on screen at
        /// an even pace as the camera nears it.
        func radii(at seconds: Float) -> Float {
            let t = max(seconds, 0).truncatingRemainder(dividingBy: period)
            func glided(_ share: Float) -> Float {
                let eased = 0.5 - 0.5 * cos(Float.pi * min(max(share, 0), 1))
                return far * pow(near / far, eased)
            }
            if t < outside { return far }
            if t < outside + glide { return glided((t - outside) / glide) }
            if t < outside + glide + inside { return near }
            return glided(1 - (t - outside - glide - inside) / glide)
        }
    }

    /// Gentle bias ceilings so the camera still orbits freely while favoring the preferred view.
    static let axisBiasStrength: Float = 0.65
    static let elevationBiasStrength: Float = 0.55
    /// Band over which axis framing tapers smoothly to zero near `dot == 0` (down-axis) and
    /// `|perp| == 0` (side-on) so crossing either singularity never snaps the camera.
    static let singularityBand: Float = 0.2

    /// This framing `share` of the way to `other`.
    package func mixed(with other: CameraFraming, _ share: Float) -> CameraFraming {
        func mix(_ a: Float, _ b: Float) -> Float { a + (b - a) * share }
        return CameraFraming(
            axisAlignment: mix(axisAlignment, other.axisAlignment),
            axisAngle: mix(axisAngle, other.axisAngle),
            elevation: mix(elevation, other.elevation),
            elevationWeight: mix(elevationWeight, other.elevationWeight),
            distanceScale: mix(distanceScale, other.distanceScale), end: mix(end, other.end))
    }

    /// `turn` turned a further `angle` in radians about `axis`: the calm camera's turn with a
    /// field form's flow (ADR 0276), built up a frame at a time so a new look's axis turns
    /// the camera on from where it is.
    package static func turned(
        _ turn: simd_quatf, by angle: Float, about axis: SIMD3<Float>
    ) -> simd_quatf {
        simd_normalize(simd_quatf(angle: angle, axis: FlockSpace.formationAxis(axis)) * turn)
    }

    /// Gently biases `camera` (at `azimuth` and `elevation`, then turned by `turn`) toward
    /// this framing relative to `axis`, preserving an orthonormal 360° quaternion basis. Both
    /// biases are scaled by `hold`, 1 for their full weight.
    package func apply(
        to camera: FlockCamera, azimuth: Float, elevation: Float, axis: SIMD3<Float>,
        turn: simd_quatf = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1), hold: Float = 1
    ) -> FlockCamera {
        // The sine of the way to the preferred elevation, not the wrapped way itself: the
        // wrapped way flips from π to -π when the camera is opposite the preference, which
        // would snap the camera by 2π times the weight in one frame. The sine is 0 there and
        // follows the way near the preference; with a weight under 1 the biased elevation
        // never turns back against the camera's own.
        let biasedElevation =
            elevationWeight > 0
            ? elevation
                + sin(self.elevation - elevation) * (elevationWeight * Self.elevationBiasStrength)
                * hold
            : elevation
        var orientation = simd_normalize(
            turn * FlockCamera.orientation(azimuth: azimuth, elevation: biasedElevation))
        if abs(axisAlignment) > 1e-4 {
            let unitAxis = FlockSpace.formationAxis(axis)
            let back = orientation.act(SIMD3(0, 0, 1))
            let dot = simd_dot(back, unitAxis)
            func taper(_ value: Float) -> Float {
                let x = min(max(value / Self.singularityBand, 0), 1)
                return x * x * (3 - 2 * x)
            }
            let targetBack: SIMD3<Float>?
            let fade: Float
            let perp = back - dot * unitAxis
            let perpLength = simd_length(perp)
            if axisAlignment > 0 {
                // Down the axis, or `axisAngle` off it toward where the camera is: pick the
                // nearer pole and taper weight to 0 across dot == 0, and for an angle off the
                // axis across the pole too, where the way off it is undefined.
                let pole = dot >= 0 ? unitAxis : -unitAxis
                if axisAngle > 0 {
                    targetBack =
                        perpLength > 1e-4
                        ? cos(axisAngle) * pole + sin(axisAngle) * perp / perpLength : nil
                    fade = taper(abs(dot)) * taper(perpLength)
                } else {
                    targetBack = pole
                    fade = taper(abs(dot))
                }
            } else {
                // Side-on: project perpendicular to the axis and taper weight to 0 across poles.
                if perpLength > 1e-4 {
                    targetBack = perp / perpLength
                    fade = taper(perpLength)
                } else {
                    targetBack = nil
                    fade = 0
                }
            }
            let weight = min(abs(axisAlignment) * Self.axisBiasStrength, 1) * fade * hold
            if let targetBack, weight > 1e-5 {
                let delta = simd_quatf(from: back, to: targetBack)
                let step = simd_slerp(simd_quatf(ix: 0, iy: 0, iz: 0, r: 1), delta, weight)
                orientation = simd_normalize(step * orientation)
            }
        }
        if end != 0 {
            let pole = FlockSpace.formationAxis(axis) * (end < 0 ? -1 : 1)
            let back = orientation.act(SIMD3(0, 0, 1))
            let across = back - simd_dot(back, pole) * pole
            let length = simd_length(across)
            // Down either end the way off it is undefined, so the bias lets go there.
            let x = min(length / Self.singularityBand, 1)
            let weight = min(abs(end), 1) * x * x * (3 - 2 * x) * hold
            if weight > 1e-5, length > 1e-4 {
                let target = cos(Self.endAngle) * pole + sin(Self.endAngle) * across / length
                let step = simd_slerp(
                    simd_quatf(ix: 0, iy: 0, iz: 0, r: 1), simd_quatf(from: back, to: target),
                    weight)
                orientation = simd_normalize(step * orientation)
            }
        }
        return FlockCamera(orientation: orientation, distance: camera.distance * distanceScale)
    }
}

extension Formation {
    /// Preferred camera framing for this formation (ADR 0256).
    var cameraFraming: CameraFraming {
        switch self {
        case .director, .ribbons, .lattice, .mirror:
            .neutral
        case .rings:
            CameraFraming(axisAlignment: 0.8, distanceScale: 1.05)
        case .columns:
            CameraFraming(axisAlignment: 0.7, distanceScale: 1.08)
        case .sheets:
            CameraFraming(axisAlignment: -0.8, distanceScale: 1.02)
        case .field:
            CameraFraming(elevation: 0.45, elevationWeight: 0.5, distanceScale: 0.92)
        case .takeover:
            // Distance is already governed by `Tune.takeoverZoom`, so keep distanceScale at 1.
            CameraFraming(elevation: 0.35, elevationWeight: 0.4, distanceScale: 1)
        case .vortex:
            CameraFraming(elevation: 0.25, elevationWeight: 0.3, distanceScale: 0.85)
        case .shells:
            CameraFraming(elevation: 0.15, elevationWeight: 0.25, distanceScale: 0.88)
        case .cells:
            // Close enough that a cell's head and tail read, the flock crossing the frame.
            CameraFraming(elevation: 0.2, elevationWeight: 0.25, distanceScale: 0.65)
        case .helix:
            // Side-on, to see the strands.
            CameraFraming(axisAlignment: -0.6)
        case .torusKnot:
            CameraFraming(axisAlignment: 0.8, axisAngle: 0.65, distanceScale: 1.05)
        case .galaxy:
            CameraFraming(
                axisAlignment: 0.8, axisAngle: 0.55, elevation: 0.6, elevationWeight: 0.4)
        case .sphere:
            CameraFraming(distanceScale: 1.05)
        case .torus:
            CameraFraming(axisAlignment: 0.8, axisAngle: 0.65)
        case .mobius:
            CameraFraming(axisAlignment: 0.8, axisAngle: 0.7)
        case .tunnel:
            CameraFraming(axisAlignment: 1.0, distanceScale: 0.7)
        case .cymatics:
            // Turned off the axis, as the sphere's: the nodal surfaces lie in depth (ADR 0332).
            CameraFraming(axisAlignment: 0.8, axisAngle: 0.6)
        case .waveTerrain, .landscape:
            // A third of the way up from the plane: side-on, the rings' ridgelines lie on one
            // another.
            CameraFraming(axisAlignment: 0.8, axisAngle: 1.0)
        case .attractor, .subFlocks:
            CameraFraming(distanceScale: 1.1)
        case .nova:
            CameraFraming(distanceScale: 1.15)
        case .fountain:
            // Side-on, to see the streams fall.
            CameraFraming(axisAlignment: -0.7)
        }
    }
}

/// A view a shape reads from (99u's Legibility), for the camera's jumps to pick among (99v2).
struct ShapeView: Equatable {
    /// How far off the shape's axis the camera looks from, in radians.
    var offAxis: Float
    /// How far around the axis from where the camera is, in radians.
    var side: Float = 0
    /// What the camera's distance is multiplied by.
    var distance: Float = 1
    /// Whether the view reads only with the camera orbiting slowly: views 30° to 45° off the
    /// axis show the shape's depth as it turns, and others need the camera's own motion.
    var orbits = false
    /// Whether the view looks square to a figure drawn in a plane, which reads face-on and
    /// foreshortens off it: cymatics' nodal lines.
    var faceOn = false

    /// The range off the axis a view reads from without an orbit.
    static let reading: ClosedRange<Float> = (Float.pi / 6)...(Float.pi / 4)
}

extension Formation {
    /// The views a shape reads from, its framing's first; none for the formations with no
    /// shape of their own.
    var views: [ShapeView] {
        switch self {
        case .helix:
            // Side-on shows the strands, which the twist turns, so it needs the orbit.
            [
                ShapeView(offAxis: .pi / 2, orbits: true), ShapeView(offAxis: 0.75, distance: 1.1),
                ShapeView(offAxis: 0.7, side: .pi, distance: 1.2),
            ]
        case .torusKnot:
            [
                ShapeView(offAxis: 0.65, distance: 1.05),
                ShapeView(offAxis: 0.55, side: .pi / 2),
                ShapeView(offAxis: 0.75, side: .pi, distance: 1.15),
            ]
        case .galaxy:
            [
                ShapeView(offAxis: 0.55), ShapeView(offAxis: 0.7, side: .pi / 2, distance: 0.9),
                ShapeView(offAxis: 0.6, side: .pi, distance: 1.1),
            ]
        case .sphere:
            [
                ShapeView(offAxis: 0.6, distance: 1.05),
                ShapeView(offAxis: 0.75, side: .pi / 2),
                ShapeView(offAxis: 0.55, side: .pi, distance: 1.15),
            ]
        case .torus:
            [
                ShapeView(offAxis: 0.65), ShapeView(offAxis: 0.55, side: .pi / 2, distance: 0.9),
                ShapeView(offAxis: 0.75, side: .pi, distance: 1.1),
            ]
        case .mobius:
            [
                ShapeView(offAxis: 0.7), ShapeView(offAxis: 0.6, side: .pi / 2, distance: 0.95),
                ShapeView(offAxis: 0.75, side: .pi, distance: 1.1),
            ]
        case .tunnel:
            // Inside, down the axis: the rings flying past are its motion.
            [
                ShapeView(offAxis: 0, distance: 0.7, orbits: true),
                ShapeView(offAxis: 0.6, distance: 1.2),
            ]
        case .cymatics:
            // Off the axis, so the nodal surfaces part in depth (ADR 0332).
            [
                ShapeView(offAxis: 0.6), ShapeView(offAxis: 0.75, side: .pi / 2, distance: 1.1),
            ]
        case .waveTerrain, .landscape:
            // Low over the plane shows the ridgelines, which the waves move, so it needs the
            // orbit.
            [
                ShapeView(offAxis: 1.0, orbits: true),
                ShapeView(offAxis: 0.75, side: .pi / 2, distance: 1.1),
            ]
        case .attractor, .subFlocks:
            [
                ShapeView(offAxis: 0.6, distance: 1.1),
                ShapeView(offAxis: 0.75, side: .pi / 2, distance: 1.2),
            ]
        case .nova:
            [
                ShapeView(offAxis: 0.6, distance: 1.15),
                ShapeView(offAxis: 0.75, side: .pi, distance: 1.3),
            ]
        case .rings:
            // Its old framing's, orbiting down its axis, and its hoops' off it (ADR 0354).
            [
                ShapeView(offAxis: 0, distance: 1.05, orbits: true),
                ShapeView(offAxis: 0.7, side: .pi / 2, distance: 1.1),
            ]
        case .columns:
            // Its old framing's, orbiting down its length, and its pillars' off it (ADR 0353).
            [
                ShapeView(offAxis: 0, distance: 1.08, orbits: true),
                ShapeView(offAxis: 0.75, side: .pi / 2, distance: 1.1),
            ]
        case .mirror:
            // Off the axis, where its planes face the camera (ADR 0351).
            [
                ShapeView(offAxis: 0.7),
                ShapeView(offAxis: 0.6, side: .pi / 2, distance: 1.1),
            ]
        case .fountain:
            // Side-on shows the streams falling, which the orbit turns.
            [
                ShapeView(offAxis: .pi / 2, orbits: true),
                ShapeView(offAxis: 0.75, side: .pi / 2, distance: 1.1),
            ]
        default:
            []
        }
    }
}
