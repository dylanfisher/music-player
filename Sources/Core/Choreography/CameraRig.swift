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
    /// The seconds the look round from inside has run, the aim's wander's clock (`InsideLook`).
    private var insideClock: Float = 0
    /// The form's looseness as the look round from inside follows it (`followedLoose`).
    private var looseness: Glide?
    private var overhead = OverheadView()
    /// The point looked at off the flock's middle (ADR 0561).
    private(set) var look = CameraLook()
    /// What the framing gives the flocks beside the body (ADR 0643).
    private(set) var flocks = CameraFlocks()
    /// The spoken figure as it is looked at (ADR 0598).
    private var figureView = FigureView()
    /// What a composition's place gives where it leaves the frame next to empty.
    private(set) var placeEase = PlaceEase()
    /// How close to a hard edge the floor lets the eye stand (`CameraFloor.closer`), which the
    /// counted fog takes back.
    private var closeness = Glide()
    /// The floored distance as the view follows it, on the glide its way takes; nil before the first
    /// frame and with that off.
    private var nearing: Glide?
    /// The share of the glide's time it takes with a drop's compression framed, which it follows
    /// close behind.
    static let framedShare: Float = 0.4
    static let closeSeconds: Float = 0.8
    /// What the formation's framing adds to the move's way, held to the pace of the move.
    private var bias = FramingBias()
    /// The view's glide toward the way the parts give (ADR 0446).
    private(set) var glide = CameraGlide()
    /// The way the last frame looked, which the next turns from by at most `turnCeiling`;
    /// nil before the first frame and after a test sets the orbit.
    package var shown: simd_quatf?
    /// The horizontal the flock's space is stretched along in a wide canvas (ADR 0538), which
    /// follows the camera's right as the flock can turn with it: the camera's own in any other.
    package private(set) var wideAxis = SIMD3<Float>(1, 0, 0)
    private var wideTurn: Float = 0
    private var wideDistance: Float?

    /// The fastest a wide canvas's view turns, in radians a second, the time it takes to come to
    /// rest and its distance to follow, and how fast its turning gathers: the body's far ends
    /// must keep up with the view, and no cut or tween may turn it end on.
    static let wideCeiling: Float = 0.16
    static let wideSeconds: Float = 1.6
    static let wideGathering: Float = 0.08
    /// How long the axis takes to follow the view.
    static let axisSeconds: Float = 1.2

    /// The fastest the view turns between two frames that don't cut, in radians a second:
    /// above the fastest eased tween's peak (`CameraCuts.tweenSeconds`, about 11), so it holds
    /// back only a fight between parts. The formation's framing turns the camera hardest
    /// across its taper band (`CameraFraming.singularityBand`): a tween's elevation passing
    /// through it turned the view by 0.63 rad in one frame.
    static let turnCeiling: Float = 12

    package init() {}

    /// What the rig is given each frame.
    package struct Inputs {
        package var dt: Float = 0
        /// Whether the orbit turns (`Tune.cameraOrbit`), at what speeds in radians a second.
        package var orbits = true
        package var orbitSpeed: Float = 0
        var elevationSpeed: Float = 0
        package var shape = LookShape()
        package var organic = ShapeOrganic.Frame.legacy
        package var axis = SIMD3<Float>(0, 1, 0)
        /// The look's distance (`CameraFraming.lookDistance`).
        var lookDistance: Float = 3
        /// The move layer: the director's cuts, tweens and pushes.
        package var move = CameraCuts.Frame()
        package var formationPull: Float = 1
        package var calm: Float = 0
        /// How loose the look's form is, which the floor keeps the camera out of
        /// (`CameraFloor.loose`).
        package var loose: Float = 0
        /// Inside Needs Form, 0 to 1: how much of the floor the counted fog brings back to a
        /// field form's view (`CameraFloor.regained`).
        var needsForm: Float = 0
        /// The floor as last fed with the flock's measured reach and fog.
        package var floor = CameraFloor()
        /// The form's body as drawn, and a drop's compression and its aim.
        package var body = FormBody.Frame.neutral
        package var compression: Float = 0
        var compressionAim = SIMD2<Float>.zero
        package var fieldOfView: Float = 1
        /// The beat's punch, the share the field of view narrows by.
        package var punch: Float = 0
        /// A test's eye distance, which replaces the floored one.
        package var eyeDistance: Float?
        package var aspect: Float = 16.0 / 9
        /// How far the frame is a wide canvas (`WideCanvas`), 0 to 1.
        package var wide: Float = 0
        /// Where the last count found the flock denser on one side, and the middle of what it
        /// reaches out with for a line that leads, in its space; nil with none. And how far its
        /// bound reaches.
        package var knot: SIMD3<Float>?
        package var lead: SIMD3<Float>?
        /// The flocks beside the body that stand out at the last count.
        package var flocks = FlockPlaces.Seen()
        package var bound = FlockSpace.sphereRadius
        /// Where the densest part was on the frame at the last count, right and up in frame halves,
        /// nil with Camera Explore at 0; the share of the frame's cells lit; and the share of the flock
        /// off the frame.
        package var dense: SIMD2<Float>?
        package var lit: Float = 1
        package var offFrame: Float = 0
        /// How far someone speaks, 0 to 1, and the middle of the figure the flock made on the frame at
        /// the last count (`CameraFigure`).
        var talk: Float = 0
        package var figure: SIMD3<Float>?
        /// How a view from far off goes on (`FarView`).
        var far = FarView.Frame()
        /// The pose's own values, each 0 by default: the point looked at, off the flock's
        /// center; the roll about the line of sight; and the lens hold, 0 to 1, the share of
        /// the way the field of view follows the distance so what the target's distance was
        /// at `lensFrom` keeps its size on screen as the eye moves.
        var target = SIMD3<Float>.zero
        var roll: Float = 0
        var lensHold: Float = 0
        var lensFrom: Float = 1
        /// How long the view takes to follow the way the parts give (`Tune.cameraGlide`,
        /// `CameraGlide`), in seconds; 0 takes it at once, as with the director off.
        var glideSeconds: Float = 0
        /// The same for its distance, which the floor otherwise turns in one frame as a move crosses it
        /// and a drop's framing jumps; 0 takes it at once.
        var nearSeconds: Float = 0
        /// How far a look's `above` lets the formation's framing go as it rises over the top
        /// (`CameraOverhead`): 0 keeps the framing whole, as with the director off; 1 lets
        /// it go in step with the rise.
        var overheadRelease: Float = 0

        package init() {}

        /// The inputs the director's values and the look give for a step of `dt`: the orbit,
        /// the look's distance, the framing's pull and calm, the move, a drop's compression
        /// and the field of view. The floor, the body, the punch and the aspect are the
        /// renderer's.
        package init(
            dt: Float, _ t: some TuningReading, orbits: Bool, look: LookFrame,
            organic: ShapeOrganic.Frame, ambience: Ambience.Frame, direction: Direction?,
            move: CameraCuts.Frame
        ) {
            (self.dt, self.orbits) = (dt, orbits)
            (orbitSpeed, elevationSpeed) = (t.float(.orbitSpeed), ambience.elevationSpeed)
            (shape, self.organic, axis) = (look.shape, organic, look.geometry.axis)
            lookDistance = CameraFraming.lookDistance(t, shape: look.shape, organic: organic)
            self.move = move
            (formationPull, calm) = (ambience.formationPull, ambience.calm)
            needsForm = min(max(t.float(.insideNeedsForm), 0), 1)
            loose = CameraFloor.loose(
                shape: look.shape, formationPull: ambience.formationPull, depth: needsForm)
            compression = direction?.compression ?? 0
            compressionAim = direction?.compressionAim ?? .zero
            fieldOfView = t.float(.fieldOfView)
            // With the director off the view is the panel's own, as before the glide (rule 2).
            glideSeconds = direction == nil ? 0 : t.float(.cameraGlide)
            nearSeconds = glideSeconds * min(t.float(.cameraExplore), 1)
            overheadRelease = direction == nil ? 0 : 1
            far = direction?.farView ?? FarView.Frame()
            talk = direction?.spoken.amount ?? 0
        }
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
        /// The floored distance but for a far view's drift in (`FarView`), which the rig sets.
        package var asked: Float = 0
        /// How many times further back it stands for the flocks beside the body (`CameraFlocks`).
        package var back: Float = 1
    }

    /// The pose for `inputs`, the orbit and the flow's turn stepped by its `dt`.
    package mutating func step(_ inputs: Inputs) -> Pose {
        if inputs.orbits {
            orbitAngle += inputs.dt * (inputs.orbitSpeed + inputs.far.orbit)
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
        // In the tunnel's mouth a cut slides the camera along it by less.
        let slid = 1 + (move.distance - 1) * (1 - HardFormView.steadied * organic.hard.mouth)
        let rawCamera = FlockCamera(
            azimuth: azimuth, elevation: elevation, distance: formDistance * slid)
        // Soften shape framing with the formation's own pull when a calm haze loosens the shape.
        let activeFraming = CameraFraming.active(
            shape: shape, formationPull: inputs.formationPull, organic: organic)
        flowTurn = CameraFraming.turned(flowTurn, by: organic.turn * inputs.dt, about: inputs.axis)
        // Over the top the framing lets go, but not of the tunnel's mouth.
        let kept = CameraOverhead.hold(above: shape.above, release: inputs.overheadRelease)
        // From far off it lets most of the orbit by.
        let holds = kept * (1 - FarView.letBy * inputs.far.pivot)
        let framed = activeFraming.apply(
            to: rawCamera, azimuth: azimuth, elevation: elevation, axis: inputs.axis,
            turn: flowTurn, hold: holds + (1 - holds) * organic.hard.mouth)
        // The camera stays outside the flock where the frame measures as fog, unless the
        // formation is seen from inside, a takeover zooms into its field or a field form's
        // view stands in its radii; a drop's compression is framed on the gathered mass.
        // The look round from inside (`CameraExplore`) lets the floor go as it glides in.
        var outside = CameraFloor.outside(
            shape, organic: organic, regained: inputs.needsForm * inputs.floor.regained)
        let explored = outside * move.explore
        if move.explore > 0 { outside *= 1 - move.explore }
        let body = inputs.body
        // A composition's place holds as far as the camera is outside the flock.
        let placed =
            body.place.share * CameraFloor.placeable(shape, organic: organic) * (1 - move.explore)
        let placedFill = inputs.floor.placed(body.place.fill, wider: body.wider)
        let close = move.close * (1 - inputs.floor.heldBack)
        if move.cut {
            closeness = Glide(value: close)
        } else if close != closeness.value {
            closeness.step(to: close, over: Self.closeSeconds, dt: inputs.dt)
        }
        let fill = CameraFloor.closer(
            inputs.floor.fill(
                nearer: body.nearer, calm: inputs.calm, hardness: body.hardness,
                wider: body.wider),
            close: closeness.value, hardness: body.hardness)
        // A build's push (ADR 0318, ADR 0344) acts after the floor, which on hard music
        // otherwise holds the eye where the push would close in.
        let asked = inputs.floor.framed(
            framed.distance, fieldOfView: inputs.fieldOfView, outside: outside,
            fill: fill, loose: inputs.loose, calm: inputs.calm, explored: explored,
            placed: placed, placedFill: placedFill, compression: inputs.compression)
        let drifted = inputs.far.drifted(
            asked, reach: inputs.floor.reach, fieldOfView: inputs.fieldOfView)
        var floored = neared(drifted, inputs) * move.push
        var way = framed.orientation
        if inputs.nearSeconds > 0 {
            way = bias.follow(
                way,
                over: flowTurn * FlockCamera.orientation(azimuth: azimuth, elevation: elevation),
                dt: inputs.dt, cut: move.cut)
        }
        var looked = SIMD2<Float>.zero
        let loose = followedLoose(inputs)
        if move.explore > 0 {
            // The look round from inside goes no farther into a loose form than the floor, and
            // its aim wanders about the eye as it goes.
            floored *= CameraExplore.distance(move.explore * (1 - loose))
            insideClock += inputs.dt
            looked = InsideLook.angles(clock: insideClock, share: move.explore)
            way = move.exploreTurn * way * InsideLook.turn(looked)
        }
        // A wide canvas takes no cut: its view turns and nears slowly.
        let cut = move.cut && inputs.wide < 0.5
        var orientation = held(
            glided(way, inputs), dt: inputs.dt, cut: cut, wide: inputs.wide)
        follow(orientation, inputs)
        floored = eased(floored, inputs, cut: cut)
        if !move.laid.isLevel {
            orientation = move.laid.applied(to: orientation, wide: inputs.wide)
            follow(orientation, inputs)
            floored *= 1 + (move.laid.near - 1) * (1 - min(inputs.wide, 1))
        }
        floored *= flocks.back
        // The rare moves' turn is laid over the finished way, eased as it is.
        let rare = move.rare.applied(
            to: orientation, distance: inputs.eyeDistance ?? floored,
            reach: inputs.floor.reach ?? FlockSpace.sphereRadius, wide: inputs.wide)
        if move.rare.isTurned { follow(rare.way, inputs) }
        var camera = FlockCamera(orientation: rare.way, distance: inputs.eyeDistance ?? floored)
        (camera.target, camera.roll) = (inputs.target + rare.target, inputs.roll + move.roll)
        // A field form's views let go of the floor, but the flocks are round it as round any body.
        let among =
            CameraFloor.placeable(shape, organic: organic) * (1 - move.explore)
            * (1 - min(inputs.wide, 1)) * (1 - min(max(inputs.compression, 0), 1))
        look.step(
            inputs,
            open: move.subject.kind == .flock ? among : outside * (1 - min(inputs.wide, 1)),
            facing: camera.facing)
        figureView.step(inputs)
        camera.target += look.point + figureView.point
        var unmoved = camera
        unmoved.distance /= flocks.back
        flocks.step(inputs, open: among, camera: unmoved)
        if flocks.point != .zero { camera.target += flocks.point }
        if looked != .zero {
            // The eye stays where the way without the wander puts it; only the aim turns.
            var unturned = (orientation * InsideLook.turn(looked).inverse).act(SIMD3(0, 0, 1))
            if move.rare.isTurned {
                unturned =
                    (orientation * InsideLook.turn(looked).inverse * orientation.inverse
                    * rare.way).act(SIMD3(0, 0, 1))
            }
            camera.target += (unturned - camera.back) * camera.distance
        }
        var depth = floored
        if camera.target != .zero { depth = simd_length(camera.target + camera.back * floored) }
        let fieldOfView =
            Self.held(inputs.fieldOfView, at: camera.distance, inputs: inputs) * (1 - inputs.punch)
        // The frame shifts by the body's aim as far as the camera is outside the flock, so a
        // view from inside isn't pushed sideways by the drift; a lead voice's aim turns a view
        // from inside by part of it (`FormBody.insideLook`).
        let aimed = outside + (1 - outside) * body.held * FormBody.insideLook
        var aim = body.aim * aimed
        if placed > 0 {
            let place = body.place.aim(aspect: min(inputs.aspect, Self.broadest), fill: placedFill)
            placeEase.step(
                dense: inputs.wide > 0 ? nil : inputs.dense, lit: inputs.lit,
                outside: inputs.offFrame, dt: inputs.dt)
            aim += (place + placeEase.shift - aim) * placed
        } else {
            placeEase = PlaceEase()
        }
        // Nearer, a small body's place would have it half out of the frame.
        aim *= 1 - FarView.centered * inputs.far.near
        // The body's own place gives way to what is looked at, or the two would add up.
        if look.given > 0 { aim *= 1 - look.given }
        // As it does while the camera passes through, or the body would be off the frame's side.
        aim *= 1 - move.rare.into * (1 - min(inputs.wide, 1))
        flocks.aim = aim
        return Pose(
            camera: camera, fieldOfView: fieldOfView,
            aim: Self.kept(aim + inputs.compressionAim, aspect: inputs.aspect), outside: outside,
            framedDistance: framed.distance,
            floored: floored, depth: depth, cut: cut,
            viewProjection: camera.viewProjection(fieldOfView: fieldOfView, aspect: inputs.aspect),
            asked: asked, back: flocks.back)
    }

    /// The widest frame an aim is given for. In a wider one, as across two displays (ADR 0533),
    /// the flock goes no farther aside than in this, or it would leave a display empty.
    static let broadest: Float = 16.0 / 9

    /// `aim`, given for a frame no wider than `broadest`, in one of `aspect`.
    static func kept(_ aim: SIMD2<Float>, aspect: Float) -> SIMD2<Float> {
        aspect > broadest ? aim * SIMD2(broadest / aspect, 1) : aim
    }

    /// `fieldOfView`, moved `lensHold` of the way to the one that shows what it showed at
    /// `lensFrom` the same size at `distance`: the vertical half angle's tangent scales by
    /// `lensFrom / distance`.
    static func held(_ fieldOfView: Float, at distance: Float, inputs: Inputs) -> Float {
        guard inputs.lensHold != 0 else { return fieldOfView }
        let held = 2 * atan(tan(fieldOfView / 2) * inputs.lensFrom / max(distance, 1e-3))
        return fieldOfView + (held - fieldOfView) * min(max(inputs.lensHold, 0), 1)
    }

    /// `target` as the glide follows it from the last frame's way (`CameraGlide`); whole on a
    /// cut and with the glide at 0, which is the way before the glide.
    private mutating func glided(_ target: simd_quatf, _ inputs: Inputs) -> simd_quatf {
        guard inputs.glideSeconds > 0, !inputs.move.cut || inputs.wide >= 0.5 else {
            glide.stop()
            return target
        }
        return glide.follow(target, from: shown, seconds: inputs.glideSeconds, dt: inputs.dt)
    }

    /// The form's looseness as it holds back the look round from inside, followed on a spring:
    /// it follows the formation's pull, which a field takeover sets off at full speed in one
    /// frame, and the eye's distance, scaled by it after the floor's easing, lurched by a
    /// third within a quarter of a second. Whole on a cut and on the first frame.
    private mutating func followedLoose(_ inputs: Inputs) -> Float {
        guard var held = looseness, !inputs.move.cut else {
            looseness = Glide(value: inputs.loose)
            return inputs.loose
        }
        held.step(to: inputs.loose, over: CameraExplore.looseSeconds, dt: inputs.dt)
        looseness = held
        return held.value
    }

    /// `distance` as the view follows it from the last frame's; whole on a cut.
    private mutating func neared(_ distance: Float, _ inputs: Inputs) -> Float {
        guard inputs.nearSeconds > 0, !inputs.move.cut, var near = nearing else {
            nearing = inputs.nearSeconds > 0 ? Glide(value: distance) : nil
            return distance
        }
        let framed = min(max(inputs.compression, 0), 1)
        near.step(
            to: distance, over: inputs.nearSeconds * (1 + (Self.framedShare - 1) * framed),
            dt: inputs.dt)
        nearing = near
        return near.value
    }

    /// Takes the wide axis toward the horizontal of a view that looks the way `orientation` does,
    /// either way along it.
    private mutating func follow(_ orientation: simd_quatf, _ inputs: Inputs) {
        let right = orientation.act(SIMD3<Float>(1, 0, 0))
        guard inputs.wide > 0 else {
            wideAxis = right
            return
        }
        let toward = simd_dot(right, wideAxis) < 0 ? -right : right
        let axis = wideAxis + (toward - wideAxis) * SongCues.share(inputs.dt, Self.axisSeconds)
        wideAxis = simd_normalize(axis)
    }

    /// `distance` as a wide canvas's view takes it, slowly.
    private mutating func eased(_ distance: Float, _ inputs: Inputs, cut: Bool) -> Float {
        guard inputs.wide > 0, !cut, let last = wideDistance else {
            wideDistance = inputs.wide > 0 ? distance : nil
            return distance
        }
        let share = SongCues.share(inputs.dt, Self.wideSeconds * min(inputs.wide, 1))
        let eased = last + (distance - last) * share
        wideDistance = eased
        return eased
    }

    /// `target`, turned toward from the last frame's way by at most `turnCeiling` a second,
    /// the shorter way; a cut takes it whole.
    private mutating func held(_ target: simd_quatf, dt: Float, cut: Bool, wide: Float)
        -> simd_quatf
    {
        var way = target
        if let last = shown, !cut {
            let dot = simd_dot(last.vector, target.vector)
            let turn = 2 * acos(min(abs(dot), 1))
            var most = Self.turnCeiling * dt
            if wide > 0 {
                // It gathers speed and comes to rest gently, under a ceiling of its own.
                let asked = min(turn / Self.wideSeconds, Self.wideCeiling)
                wideTurn = min(wideTurn + Self.wideGathering * dt, asked)
                most *= pow(wideTurn / Self.turnCeiling, min(wide, 1))
            } else {
                wideTurn = 0
            }
            if turn > most {
                let near = dot < 0 ? simd_quatf(vector: -target.vector) : target
                way = simd_slerp(last, near, most / turn)
            }
        }
        shown = way
        return way
    }
}
