import simd

/// The camera's one rig (ADR 0315): every part that moves the view goes through it, in layers,
/// and it alone makes the pose the frame is drawn from. The orbit turns the eye about the
/// flock; the look's `above` eases it over the top; the move (`CameraCuts.Frame`, the jumps,
/// tweens and pushes) adds to the orbit's angles and scales the distance; the formation's
/// framing biases the way toward the shape's views (ADR 0256), and a field form's views stand
/// in its radii (ADR 0276, 0287); the floor keeps the eye outside a fog of flock; the beat
/// narrows the field of view. The form's body's aim and a drop's compression aim shift the
/// projected frame after the pose, and are the rig's output, not part of the pose.
/// The orbit's angles, the overhead way and the flow's turn are state: values in, a pose out.
package struct CameraRig {
    /// The orbit's angle about the world's up, and its elevation, wrapped to ±π, in radians.
    var orbitAngle: Float = 0
    package var orbitElevation: Float = 0
    /// The calm camera's turn with a field form's flow (`CameraFraming.turned`).
    var flowTurn = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)
    private var overhead = OverheadView()

    package init() {}

    /// What the rig is given each frame.
    package struct Inputs {
        package var dt: Float = 0
        /// Whether the orbit turns (`Tune.cameraOrbit`), at what speeds in radians a second.
        package var orbits = true
        package var orbitSpeed: Float = 0
        package var elevationSpeed: Float = 0
        package var shape = LookShape()
        package var organic = ShapeOrganic.Frame.legacy
        package var axis = SIMD3<Float>(0, 1, 0)
        /// The look's distance (`CameraFraming.lookDistance`).
        package var lookDistance: Float = 3
        /// The move layer: the director's cuts, tweens and pushes.
        package var move = CameraCuts.Frame()
        package var formationPull: Float = 1
        package var calm: Float = 0
        /// The floor as last fed with the flock's measured reach and fog.
        package var floor = CameraFloor()
        /// The form's body as drawn, and a drop's compression and its aim.
        package var body = FormBody.Frame.neutral
        package var compression: Float = 0
        package var compressionAim = SIMD2<Float>.zero
        package var fieldOfView: Float = 1
        /// The beat's punch, the share the field of view narrows by.
        package var punch: Float = 0
        /// A test's eye distance, which replaces the floored one.
        package var eyeDistance: Float?
        package var aspect: Float = 16.0 / 9
        /// The pose's own values, each 0 by default: the point looked at, off the flock's
        /// center; the roll about the line of sight; and the lens hold, 0 to 1, the share of
        /// the way the field of view follows the distance so what the target's distance was
        /// at `lensFrom` keeps its size on screen as the eye moves.
        var target = SIMD3<Float>.zero
        var roll: Float = 0
        var lensHold: Float = 0
        var lensFrom: Float = 1

        package init() {}
    }

    /// The pose a frame is drawn from, and what the rest of the frame reads of it.
    package struct Pose {
        package var camera: FlockCamera
        package var fieldOfView: Float
        /// The shift of the projected frame, in frame halves (`FlockRenderer.aimed`).
        package var aim: SIMD2<Float>
        /// How much the look keeps the camera outside the flock (`CameraFloor.outside`).
        package var outside: Float
        /// The distance the look and the framing asked for, and the floored one, which the
        /// light and the depth cue read.
        package var framedDistance: Float
        package var floored: Float
        /// The floored eye's distance from the flock's center, which the light and the depth
        /// cue's range read: `floored` while the camera looks at the center.
        package var depth: Float
        /// Whether the move jumped this frame, after which trails start over.
        package var cut: Bool
        /// The camera's matrix, without the aim.
        package var viewProjection: simd_float4x4
    }

    /// The pose for `inputs`, the orbit and the flow's turn stepped by its `dt`.
    package mutating func step(_ inputs: Inputs) -> Pose {
        if inputs.orbits {
            orbitAngle += inputs.dt * inputs.orbitSpeed
            orbitElevation = CameraCuts.wrapAngle(
                orbitElevation + inputs.dt * inputs.elevationSpeed)
        }
        let shape = inputs.shape
        let organic = inputs.organic
        let move = inputs.move
        let baseElevation = 0.29 * sin(orbitAngle * 0.7) + orbitElevation
        let lookElevation = overhead.elevation(base: baseElevation, above: shape.above)
        let azimuth = orbitAngle + move.angle
        let elevation = lookElevation + move.elevation
        // A field form's views stand in its own radii, and the floor gives way to them.
        let formDistance = CameraFraming.formDistance(
            look: inputs.lookDistance,
            formRadius: organic.formRadius(sphereRadius: FlockSpace.sphereRadius),
            radii: organic.formRadii, follow: organic.follow)
        let rawCamera = FlockCamera(
            azimuth: azimuth, elevation: elevation, distance: formDistance * move.distance)
        // Soften shape framing with the formation's own pull when a calm haze loosens the shape.
        let activeFraming = CameraFraming.active(
            shape: shape, formationPull: inputs.formationPull, organic: organic)
        flowTurn = CameraFraming.turned(flowTurn, by: organic.turn * inputs.dt, about: inputs.axis)
        let framed = activeFraming.apply(
            to: rawCamera, azimuth: azimuth, elevation: elevation, axis: inputs.axis,
            turn: flowTurn)
        // The camera stays outside the flock where the frame measures as fog, unless the
        // formation is seen from inside, a takeover zooms into its field or a field form's
        // view stands in its radii; a drop's compression is framed on the gathered mass.
        let outside = CameraFloor.outside(shape, organic: organic)
        let body = inputs.body
        let floored = inputs.floor.framed(
            framed.distance, fieldOfView: inputs.fieldOfView, outside: outside,
            fill: inputs.floor.fill(
                nearer: body.nearer, calm: inputs.calm, hardness: body.hardness),
            compression: inputs.compression)
        var camera = FlockCamera(
            orientation: framed.orientation, distance: inputs.eyeDistance ?? floored)
        (camera.target, camera.roll) = (inputs.target, inputs.roll)
        var depth = floored
        if inputs.target != .zero { depth = simd_length(inputs.target + camera.back * floored) }
        let fieldOfView =
            Self.held(inputs.fieldOfView, at: camera.distance, inputs: inputs) * (1 - inputs.punch)
        // The frame shifts by the body's aim as far as the camera is outside the flock, so a
        // view from inside isn't pushed sideways by the drift; a lead voice's aim turns a view
        // from inside by part of it (`FormBody.insideLook`).
        let aimed = outside + (1 - outside) * body.held * FormBody.insideLook
        return Pose(
            camera: camera, fieldOfView: fieldOfView,
            aim: body.aim * aimed + inputs.compressionAim, outside: outside,
            framedDistance: framed.distance,
            floored: floored, depth: depth, cut: move.cut,
            viewProjection: camera.viewProjection(fieldOfView: fieldOfView, aspect: inputs.aspect))
    }

    /// `fieldOfView`, moved `lensHold` of the way to the one that shows what it showed at
    /// `lensFrom` the same size at `distance`: the vertical half angle's tangent scales by
    /// `lensFrom / distance`.
    static func held(_ fieldOfView: Float, at distance: Float, inputs: Inputs) -> Float {
        guard inputs.lensHold != 0 else { return fieldOfView }
        let held = 2 * atan(tan(fieldOfView / 2) * inputs.lensFrom / max(distance, 1e-3))
        return fieldOfView + (held - fieldOfView) * min(max(inputs.lensHold, 0), 1)
    }
}
