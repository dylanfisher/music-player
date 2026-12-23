import Foundation
import Testing
import simd

@testable import Choreography

/// The camera's one rig (ADR 0315): every part that moves the view goes through it.
@Suite struct CameraRigTests {
    /// The renderer's sum of the camera's parts before the rig, kept as it was so the rig is
    /// held to the same picture: its matrix, its aim and its distances.
    struct Legacy {
        var cameraAngle: Float = 0
        var cameraElevation: Float = 0
        var flowTurn = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)
        var overhead = OverheadView()

        mutating func step(_ i: CameraRig.Inputs) -> (
            simd_float4x4, SIMD2<Float>, Float, Float
        ) {
            if i.orbits {
                cameraAngle += i.dt * i.orbitSpeed
                cameraElevation = CameraCuts.wrapAngle(cameraElevation + i.dt * i.elevationSpeed)
            }
            let shape = i.shape
            let organic = i.organic
            let cut = i.move
            let baseElevation = 0.29 * sin(cameraAngle * 0.7) + cameraElevation
            let lookElevation = overhead.elevation(base: baseElevation, above: shape.above)
            let azimuth = cameraAngle + cut.angle
            let elevation = lookElevation + cut.elevation
            let formDistance = CameraFraming.formDistance(
                look: i.lookDistance,
                formRadius: organic.formRadius(sphereRadius: FlockSpace.sphereRadius),
                radii: organic.formRadii, follow: organic.follow)
            let rawCamera = FlockCamera(
                azimuth: azimuth, elevation: elevation, distance: formDistance * cut.distance)
            let activeFraming = CameraFraming.active(
                shape: shape, formationPull: i.formationPull, organic: organic)
            flowTurn = CameraFraming.turned(flowTurn, by: organic.turn * i.dt, about: i.axis)
            let framed = activeFraming.apply(
                to: rawCamera, azimuth: azimuth, elevation: elevation, axis: i.axis,
                turn: flowTurn)
            let shownBody = i.body
            let outside = CameraFloor.outside(shape, organic: organic)
            let floored = i.floor.framed(
                framed.distance, fieldOfView: i.fieldOfView, outside: outside,
                fill: i.floor.fill(
                    nearer: shownBody.nearer, calm: i.calm, hardness: shownBody.hardness),
                compression: i.compression)
            let distance = i.eyeDistance ?? floored
            let camera = FlockCamera(orientation: framed.orientation, distance: distance)
            let unaimed = camera.viewProjection(
                fieldOfView: i.fieldOfView * (1 - i.punch), aspect: i.aspect)
            let aimed = outside + (1 - outside) * shownBody.held * FormBody.insideLook
            let aim = shownBody.aim * aimed + i.compressionAim
            return (unaimed, aim, framed.distance, floored)
        }
    }

    /// Frame `index` of a run that passes through every input the rig takes: the orbit, the
    /// look's `above`, `inside`, `push` and takeover, six formations' framings, a field form's
    /// views and flow, cuts and tweens, the floor, the body, a compression and the punch.
    static func inputs(_ index: Int, floor: CameraFloor) -> CameraRig.Inputs {
        let x = Float(index)
        var i = CameraRig.Inputs()
        i.dt = 1.0 / 60
        i.orbits = index % 97 < 80
        i.orbitSpeed = 0.2 + 0.1 * sin(x * 0.03)
        i.elevationSpeed = 0.05 * cos(x * 0.02)
        let formations: [Formation] = [.torus, .sheets, .helix, .tunnel, .vortex, .galaxy]
        let from = formations[(index / 40) % formations.count]
        let to = formations[(index / 40 + 1) % formations.count]
        let share = Float(index % 40) / 40
        var shape = LookShape()
        shape.framing = from.cameraFraming.mixed(
            with: to.cameraFraming, share * share * (3 - 2 * share))
        shape.above = max(0, sin(x * 0.011))
        shape.inside = max(0, sin(x * 0.017 + 1))
        shape.push = max(0, cos(x * 0.013))
        shape.takeover = index % 300 > 250 ? 0.5 : 0
        shape.within = max(0, sin(x * 0.007))
        i.shape = shape
        var organic = ShapeOrganic.Frame.legacy
        organic.follow = max(0, sin(x * 0.009 + 2))
        organic.formRadii = 0.4 + 0.3 * sin(x * 0.005)
        organic.turn = 0.1 * sin(x * 0.004)
        organic.alongAxis = max(0, cos(x * 0.006))
        organic.distance = 1 + 0.2 * sin(x * 0.008)
        i.organic = organic
        i.axis = simd_normalize(SIMD3(sin(x * 0.002), 1, 0.3))
        i.lookDistance = 1.5 + 0.5 * sin(x * 0.01)
        i.move = CameraCuts.Frame(
            angle: sin(x * 0.05), elevation: 0.6 * cos(x * 0.04),
            distance: 1 + 0.3 * sin(x * 0.03), cut: index % 30 == 0)
        i.formationPull = 0.5 + 0.5 * sin(x * 0.012)
        i.calm = max(0, sin(x * 0.003))
        i.floor = floor
        var body = FormBody.Frame.neutral
        body.aim = SIMD2(0.2 * sin(x * 0.02), 0.1 * cos(x * 0.02))
        body.nearer = max(0, sin(x * 0.015))
        body.held = max(0, cos(x * 0.018))
        body.hardness = 0.5
        i.body = body
        i.compression = max(0, sin(x * 0.02) - 0.5)
        i.compressionAim = SIMD2(0.05, -0.02) * i.compression
        i.fieldOfView = 0.9 + 0.2 * sin(x * 0.01)
        i.punch = index % 15 < 3 ? 0.04 : 0
        i.eyeDistance = index % 200 == 199 ? 0.05 : nil
        i.aspect = 16.0 / 10
        return i
    }

    /// Across two displays an aim puts the flock no farther aside than on one, so neither is
    /// left empty (ADR 0533), and a frame up to 16:9 takes it as it is.
    @Test func aWideFrameKeepsTheFlockNearItsMiddle() {
        let aim = SIMD2<Float>(0.4, -0.3)
        #expect(CameraRig.kept(aim, aspect: 1.6) == aim)
        #expect(CameraRig.kept(aim, aspect: CameraRig.broadest) == aim)
        let wide = CameraRig.kept(aim, aspect: 2 * CameraRig.broadest)
        #expect(abs(wide.x - 0.2) < 1e-6 && wide.y == aim.y)
    }

    /// With the rig, the picture is the old one: over a run through every input, the matrix,
    /// the aim, the framed distance and the floored one are the old sum's, bit for bit.
    /// Mutation: drop the bob (`0.29 * sin`) from the rig's elevation, and this fails.
    @Test func theRigMakesTheOldPicture() {
        var rig = CameraRig()
        var legacy = Legacy()
        var floor = CameraFloor()
        for index in 0..<1200 {
            floor.follow(index < 100 ? nil : 1.1 + 0.2 * sin(Float(index) * 0.01), dt: 1.0 / 60)
            floor.heed(fog: 0.6, calm: 0.3, dt: 1.0 / 60)
            let inputs = Self.inputs(index, floor: floor)
            // The turn ceiling, new with the rig, is held apart (`theRigsViewMovesOnlyByACut`).
            rig.shown = nil
            let pose = rig.step(inputs)
            let (matrix, aim, framed, floored) = legacy.step(inputs)
            #expect(pose.viewProjection == matrix, "frame \(index)")
            #expect(pose.aim == aim, "frame \(index)")
            #expect(pose.framedDistance == framed && pose.floored == floored, "frame \(index)")
            if pose.viewProjection != matrix { return }
        }
    }

    /// Where `point` falls on the screen, in frame halves.
    static func projected(_ point: SIMD3<Float>, _ pose: CameraRig.Pose) -> SIMD2<Float> {
        let clip = pose.viewProjection * SIMD4(point, 1)
        return SIMD2(clip.x, clip.y) / clip.w
    }

    /// A pose of the default inputs with `change` made, the floor not yet counting.
    static func pose(_ change: (inout CameraRig.Inputs) -> Void) -> CameraRig.Pose {
        var inputs = CameraRig.Inputs()
        inputs.move = CameraCuts.Frame(angle: 0.7, elevation: 0.4)
        change(&inputs)
        var rig = CameraRig()
        return rig.step(inputs)
    }

    /// A look-at point off the center comes to the frame's center, and the eye keeps its
    /// way and distance from it. Mutation: the view matrix's eye drops `target`.
    @Test func theCameraLooksAtItsTarget() {
        let target = SIMD3<Float>(0.4, -0.2, 0.3)
        let pose = Self.pose { $0.target = target }
        let centered = Self.pose { _ in }
        #expect(simd_length(Self.projected(target, pose)) < 1e-5)
        #expect(simd_length(Self.projected(.zero, pose)) > 0.1)
        #expect(simd_length(Self.projected(.zero, centered)) < 1e-5)
        #expect(
            simd_length(pose.camera.eye - target - pose.camera.back * pose.camera.distance) < 1e-5)
    }

    /// A roll turns the picture about its center by the roll's angle, the other way, and
    /// keeps the basis right-handed. Mutation: `up` drops its `sin(roll)` term.
    @Test func aRollTurnsThePicture() {
        let roll: Float = 0.5
        let level = Self.pose { _ in }
        let rolled = Self.pose { $0.roll = roll }
        let camera = rolled.camera
        #expect(abs(simd_dot(camera.up, level.camera.up) - cos(roll)) < 1e-5)
        #expect(simd_length(simd_cross(camera.right, camera.up) - camera.back) < 1e-5)
        // A point above the center, on the level picture's vertical, turns clockwise by the
        // roll on screen.
        let point = 0.3 * level.camera.up
        let a = Self.projected(point, level)
        let b = Self.projected(point, rolled)
        let turn = atan2(b.y, b.x * 16 / 9) - atan2(a.y, a.x * 16 / 9)
        #expect(abs(turn + roll) < 1e-4, "\(turn)")
        #expect(
            abs(simd_length(SIMD2(b.x * 16 / 9, b.y)) - simd_length(SIMD2(a.x * 16 / 9, a.y)))
                < 1e-5)
    }

    /// With the lens held, a small subject at the target keeps its size on screen as the eye
    /// moves from 1.5 to 3; without it, it halves. Mutation: `held` ignores `lensHold`.
    @Test func aLensHoldKeepsTheSubjectsSize() {
        func size(_ distance: Float, hold: Float) -> Float {
            let pose = Self.pose {
                ($0.eyeDistance, $0.lensHold, $0.lensFrom) = (distance, hold, 1.5)
                $0.fieldOfView = 0.9
            }
            return Self.projected(0.1 * pose.camera.up, pose).y
        }
        let near = size(1.5, hold: 1)
        #expect(abs(size(3, hold: 1) / near - 1) < 0.01)
        #expect(abs(size(3, hold: 0) / size(1.5, hold: 0) - 0.5) < 0.01)
    }

    /// At the tuning's defaults a full kick leaves the field of view as it was: the renderer's
    /// punch is the lever times the kick and the beat (ADR 0373). Mutation: the lever's default
    /// back to 0.04.
    @Test func aKickLeavesTheFieldOfViewAloneAtDefaults() {
        let punch = TuningValues().float(.cameraPunch) * 1 * 1
        let still = Self.pose { $0.punch = 0 }
        let kicked = Self.pose { $0.punch = punch }
        #expect(punch == 0)
        #expect(kicked.fieldOfView == still.fieldOfView)
    }

    /// The depth cue's range and the light read the eye's distance from the flock's center:
    /// the floored distance while the camera looks at the center, and more with the eye moved
    /// along with a target off it. Mutation: `depth` stays `floored`.
    @Test func theDepthFollowsTheEye() {
        let centered = Self.pose { _ in }
        #expect(centered.depth == centered.floored)
        let target = SIMD3<Float>(0.5, 0, 0)
        let pose = Self.pose { $0.target = target }
        let eye = target + pose.camera.back * pose.floored
        #expect(abs(pose.depth - simd_length(eye)) < 1e-5)
        #expect(abs(pose.depth - pose.floored) > 0.05)
    }
}

extension CameraRigTests {
    /// While a shape shows, hard music's jumps land on its views, through the rig: at every
    /// cut the camera's angle off the tilted formation's axis, after the framing's bias and
    /// the floor, lies within the torus's views' (0.55 to 0.75 rad, from the nearer pole).
    /// Mutation: `Formation.shotViews` returns none,
    /// so the jumps turn as before, fails.
    @Test func aShapesJumpsLandOnItsViews() {
        let axis = simd_normalize(SIMD3<Float>(0.3, 1, 0.2))
        var cuts = CameraCuts(seed: 3)
        var rig = CameraRig()
        var inputs = CameraRig.Inputs()
        (inputs.dt, inputs.orbits, inputs.axis) = (1 / 60, false, axis)
        inputs.shape.framing = Formation.torus.cameraFraming
        let span = Formation.torus.views.map(\.offAxis)
        var landed = 0
        for beat in 0..<128 {
            for frameIndex in 0..<30 {
                let heard = frameIndex == 0
                inputs.move = cuts.step(
                    dt: 1 / 60,
                    moment: CameraCuts.Moment(
                        beatBegan: heard, barLine: heard && beat % 4 == 0,
                        downbeat: heard && beat % 16 == 0, sectionStart: heard && beat % 16 == 0,
                        hardness: 0.9, calm: 0.1, formation: .torus, axis: axis),
                    rate: 1)
                let pose = rig.step(inputs)
                guard pose.cut else { continue }
                landed += 1
                let off = acos(min(abs(simd_dot(pose.camera.back, axis)), 1))
                #expect(
                    off >= span.min()! - 0.02 && off <= span.max()! + 0.02,
                    "beat \(beat): \(off) rad off the axis")
            }
        }
        #expect(landed > 16, "\(landed) cuts")
    }
}

/// The rig driven by the director: one view, which nothing makes jump but a cut.
extension DirectorTests {
    /// The rig's poses over 90 s of hard music with a track change at 30 s and a seek at 60 s,
    /// and whether each frame cut.
    static func rigPoses(seed: UInt32, seconds: Double = 90) -> [CameraRig.Pose] {
        var director = Director(seed: seed)
        var rig = CameraRig()
        let base = TuningValues.trackOnly
        let dt = Float(1 / fps)
        var poses: [CameraRig.Pose] = []
        var (position, seeks) = (0.0, 0)
        for index in 0..<Int(seconds * fps) {
            let time = Double(index) / fps
            if index == Int(30 * fps) { director.startTrack(nil, seed: seed + 1) }
            if index == Int(60 * fps) { (position, seeks) = (position + 40, seeks + 1) }
            position += 1 / fps
            let direction = director.step(
                features: hard(time), occupancy: nil, dt: dt, base: base, position: position,
                seeks: seeks)
            var inputs = CameraRig.Inputs(
                dt: dt, DirectedTuning(base: base, direction: direction), orbits: true,
                look: direction.look, organic: direction.shapeOrganic,
                ambience: direction.ambience, direction: direction, move: direction.camera)
            inputs.aspect = 16.0 / 10
            poses.append(rig.step(inputs))
        }
        return poses
    }

    /// Across the shot changes of 90 s of hard music, a track change and a seek, every frame
    /// but a cut turns the view by under 0.25 rad, moves the eye's distance by under 10% and
    /// the field of view by under 2%, and shifts the aim by under 0.02 of the frame; the same
    /// seed gives the same poses, through the track change. The cuts are there, so the run holds shot changes. Without
    /// the rig's turn ceiling a tween's elevation through the framing's taper band turned
    /// the view 0.63 rad in a frame at 72 s. Mutation: `CameraRig.held` returns `target`.
    @Test func theRigsViewMovesOnlyByACut() {
        let poses = Self.rigPoses(seed: 7)
        var cuts = 0
        for (last, pose) in zip(poses, poses.dropFirst()) {
            if pose.cut {
                cuts += 1
                continue
            }
            let (a, b) = (last.camera, pose.camera)
            let turn = acos(min(simd_dot(a.back, b.back), 1))
            #expect(turn < 0.25, "turned \(turn)")
            #expect(abs(log(b.distance / a.distance)) < 0.1, "\(a.distance) to \(b.distance)")
            #expect(abs(log(pose.fieldOfView / last.fieldOfView)) < 0.02)
            #expect(simd_length(pose.aim - last.aim) < 0.02)
            if turn >= 0.25 { return }
        }
        #expect(cuts > 4, "\(cuts) cuts")
        let again = Self.rigPoses(seed: 7, seconds: 35)
        #expect(again.map(\.viewProjection) == poses.prefix(again.count).map(\.viewProjection))
    }
}

extension CameraRigTests {
    /// A build pushes the camera in, through the rig and after a floor that holds the eye out:
    /// at full preparation the eye stands `CameraCuts.buildPush` nearer than without it, frame
    /// for frame, while the helix shows; the torus knot, read whole, keeps its distance, so the
    /// push never puts the camera inside it. Mutations: `CameraCuts.built` returns 1, fails;
    /// the push on the distance before the floor, fails.
    @Test func aBuildPushesTheCameraIn() {
        func distances(_ formation: Formation, preparation: Float) -> [Float] {
            var cuts = CameraCuts(seed: 4)
            var rig = CameraRig()
            var inputs = CameraRig.Inputs()
            (inputs.dt, inputs.orbits) = (1 / 60, false)
            inputs.shape.framing = formation.cameraFraming
            // A reach the floor holds the eye out for, as on hard music.
            inputs.floor.follow(2 * FlockSpace.sphereRadius, dt: 1 / 60)
            return (0..<240).map { _ in
                inputs.move = cuts.step(
                    dt: 1 / 60,
                    moment: CameraCuts.Moment(
                        preparation: preparation, hardness: 0.3, calm: 0.3, formation: formation),
                    rate: 1)
                return rig.step(inputs).camera.distance
            }
        }
        for (formation, push) in [(Formation.helix, CameraCuts.buildPush), (.torusKnot, 0)] {
            let (free, built) = (
                distances(formation, preparation: 0), distances(formation, preparation: 1)
            )
            for (a, b) in zip(free, built) {
                #expect(abs(b / a - (1 - push)) < 1e-4, "\(formation): \(a) to \(b)")
            }
        }
    }
}
