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
        let formation = formations[(index / 40) % formations.count]
        var shape = LookShape()
        shape.framing = formation.cameraFraming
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
            let pose = rig.step(inputs)
            let (matrix, aim, framed, floored) = legacy.step(inputs)
            #expect(pose.viewProjection == matrix, "frame \(index)")
            #expect(pose.aim == aim, "frame \(index)")
            #expect(pose.framedDistance == framed && pose.floored == floored, "frame \(index)")
            if pose.viewProjection != matrix { return }
        }
    }
}
