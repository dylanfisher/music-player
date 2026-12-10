import Foundation
import Testing
import simd

@testable import Choreography

/// Shape-aware camera framing (ADR 0256): axis alignment for rings/columns vs. sheets,
/// immersive distance bias for vortex/shells, and smooth crossfading inside `LookShape`.
@Suite struct CameraFramingTests {
    /// `rings` and `columns` bias the camera toward looking down the formation's axis.
    @Test func ringsAndColumnsFrameDownAxis() {
        let axis = SIMD3<Float>(0, 1, 0)
        let raw = FlockCamera(azimuth: 0.4, elevation: 0.2, distance: 3)
        let rawDot = abs(simd_dot(raw.back, axis))

        for formation: Formation in [.rings, .columns] {
            let framed = formation.cameraFraming.apply(
                to: raw, azimuth: 0.4, elevation: 0.2, axis: axis)
            let framedDot = abs(simd_dot(framed.back, axis))
            #expect(
                framedDot > rawDot + 0.3,
                "\(formation.rawValue) did not align down axis: \(framedDot) vs \(rawDot)")
            #expect(abs(simd_length(framed.up) - 1) < 1e-5)
            #expect(abs(simd_dot(framed.up, framed.back)) < 1e-5)
        }
    }

    /// `sheets` biases the camera toward viewing side-on (perpendicular to the sheets' axis).
    @Test func sheetsFrameSideOn() {
        let axis = SIMD3<Float>(0, 1, 0)
        let raw = FlockCamera(azimuth: 0.4, elevation: 1.2, distance: 3)
        let rawDot = abs(simd_dot(raw.back, axis))

        let framed = Formation.sheets.cameraFraming.apply(
            to: raw, azimuth: 0.4, elevation: 1.2, axis: axis)
        let framedDot = abs(simd_dot(framed.back, axis))
        #expect(
            framedDot < rawDot - 0.3,
            "sheets did not move side-on: \(framedDot) vs \(rawDot)")
        #expect(abs(simd_length(framed.up) - 1) < 1e-5)
        #expect(abs(simd_dot(framed.up, framed.back)) < 1e-5)
    }

    /// Each shape's views read (99u's Legibility): 30° to 45° off its axis, with the camera
    /// orbiting, or square to a figure in a plane, and the first is the one its framing aims for.
    @Test func eachShapesViewsReadAndTheFramingsComeFirst() {
        for formation in Formation.allCases where formation.shapeKind != .none {
            let views = formation.views
            let framing = formation.cameraFraming
            let aim: Float = framing.axisAlignment < 0 ? .pi / 2 : framing.axisAngle
            #expect(views.count >= 2, "\(formation)")
            #expect(views.first?.distance == framing.distanceScale, "\(formation)")
            if framing.axisAlignment != 0 { #expect(views.first?.offAxis == aim, "\(formation)") }
            for view in views {
                #expect(
                    view.orbits || view.faceOn || ShapeView.reading.contains(view.offAxis),
                    "\(formation)")
            }
        }
    }

    /// A torus's framing turns a camera looking down its axis or across it toward 37° off
    /// it, where its turn shows depth, rather than down the axis.
    @Test(arguments: [Float(0.25), 0.6, 1.2])
    func aTorusIsFramedOffItsAxis(_ elevation: Float) {
        let axis = SIMD3<Float>(0, 1, 0)
        let raw = FlockCamera(azimuth: 0.3, elevation: elevation, distance: 3)
        let framed = Formation.torus.cameraFraming.apply(
            to: raw, azimuth: 0.3, elevation: elevation, axis: axis)
        func offAxis(_ camera: FlockCamera) -> Float { acos(abs(simd_dot(camera.back, axis))) }
        let aim = Formation.torus.cameraFraming.axisAngle
        #expect(
            abs(offAxis(framed) - aim) < abs(offAxis(raw) - aim) - 0.05,
            "\(offAxis(raw)) to \(offAxis(framed)), aiming for \(aim)")
        #expect(offAxis(framed) > 0.3, "\(offAxis(framed))")
        #expect(abs(simd_length(framed.up) - 1) < 1e-5)
    }

    /// `vortex` and `shells` pull the camera closer; neutral formations leave it unchanged.
    @Test func immersiveFormationsPullCloserAndNeutralLeavesUnchanged() {
        let raw = FlockCamera(azimuth: 0.5, elevation: 0.1, distance: 3)
        for formation: Formation in [.vortex, .shells] {
            let framed = formation.cameraFraming.apply(
                to: raw, azimuth: 0.5, elevation: 0.1, axis: SIMD3(0, 1, 0))
            #expect(framed.distance < raw.distance)
        }
        for formation: Formation in [.ribbons, .lattice, .mirror] {
            let framed = formation.cameraFraming.apply(
                to: raw, azimuth: 0.5, elevation: 0.1, axis: SIMD3(0, 1, 0))
            #expect(framed == raw)
        }
    }

    /// Crossfading `LookShape` from `rings` to `sheets` transitions camera framing smoothly
    /// without flips or jumps.
    @Test func crossfadingFormationsMixesFramingSmoothly() {
        var ringsLook = Look.start
        ringsLook.formation = .rings
        var sheetsLook = Look.start
        sheetsLook.formation = .sheets
        let fromShape = LookShape.of(ringsLook)
        let toShape = LookShape.of(sheetsLook)

        let axis = SIMD3<Float>(0, 1, 0)
        let raw = FlockCamera(azimuth: 0.6, elevation: 0.6, distance: 3)
        var previous: FlockCamera?
        var dots: [Float] = []
        for step in 0...40 {
            let share = Float(step) / 40
            let mixed = fromShape.mixed(with: toShape, share)
            let camera = mixed.framing.apply(to: raw, azimuth: 0.6, elevation: 0.6, axis: axis)
            dots.append(abs(simd_dot(camera.back, axis)))
            if let previous {
                #expect(simd_dot(previous.up, camera.up) > 0.95)
                #expect(simd_dot(previous.back, camera.back) > 0.95)
            }
            previous = camera
        }
        // Starts down-axis (high dot) and ends side-on (low dot).
        #expect(dots.first! > 0.85, "start dot \(dots.first!)")
        #expect(dots.last! < 0.35, "end dot \(dots.last!)")
    }

    /// Sweeping across `dot == 0` for `rings` (down-axis) and across `back == axis` for `sheets`
    /// (side-on) tapers axis framing smoothly to zero at both singularities without snapping.
    @Test func axisFramingNeverSnapsAcrossSingularities() {
        let axis = SIMD3<Float>(0, 1, 0)
        // Rings crossing the equator (`dot == 0`).
        var previous: FlockCamera?
        for step in 0...80 {
            let elevation = -0.4 + 0.8 * Float(step) / 80
            let raw = FlockCamera(azimuth: 0.5, elevation: elevation, distance: 3)
            let framed = Formation.rings.cameraFraming.apply(
                to: raw, azimuth: 0.5, elevation: elevation, axis: axis)
            if let previous {
                let backDot = simd_dot(previous.back, framed.back)
                let upDot = simd_dot(previous.up, framed.up)
                #expect(
                    backDot > 0.98, "rings snapped at elevation \(elevation): backDot \(backDot)")
                #expect(upDot > 0.98, "rings up snapped at elevation \(elevation): upDot \(upDot)")
            }
            previous = framed
        }

        // Sheets crossing the north pole (`back == axis`, `perp == 0`).
        previous = nil
        for step in 0...80 {
            let elevation = Float.pi / 2 - 0.4 + 0.8 * Float(step) / 80
            let raw = FlockCamera(azimuth: 0.5, elevation: elevation, distance: 3)
            let framed = Formation.sheets.cameraFraming.apply(
                to: raw, azimuth: 0.5, elevation: elevation, axis: axis)
            if let previous {
                let backDot = simd_dot(previous.back, framed.back)
                let upDot = simd_dot(previous.up, framed.up)
                #expect(
                    backDot > 0.98, "sheets snapped at elevation \(elevation): backDot \(backDot)")
                #expect(upDot > 0.98, "sheets up snapped at elevation \(elevation): upDot \(upDot)")
            }
            previous = framed
        }
    }

    /// The elevation bias never snaps, even where the camera is opposite the formation's
    /// preferred elevation (`pref - π`), where the shortest way to it changes sides; and it is
    /// the same after a full `2π` elevation loop.
    @Test func elevationBiasNeverSnapsOppositeItsPreference() {
        let axis = SIMD3<Float>(0, 1, 0)
        for formation: Formation in [.field, .takeover, .vortex, .shells] {
            let preferred = formation.cameraFraming.elevation
            var previous: FlockCamera?
            for step in 0...400 {
                let elevation = CameraCuts.wrapAngle(
                    preferred - .pi - 0.2 + 0.4 * Float(step) / 400)
                let raw = FlockCamera(azimuth: 0.4, elevation: elevation, distance: 3)
                let framed = formation.cameraFraming.apply(
                    to: raw, azimuth: 0.4, elevation: elevation, axis: axis)
                if let previous {
                    // The raw camera turns 0.001 rad a step.
                    let turn = simd_length(framed.back - previous.back)
                    #expect(
                        turn < 0.003,
                        "\(formation.rawValue) turned \(turn) rad in one step at \(elevation)")
                }
                previous = framed
            }
        }

        let framing = Formation.field.cameraFraming
        let base = framing.apply(
            to: FlockCamera(azimuth: 0.4, elevation: 0.3, distance: 3), azimuth: 0.4,
            elevation: 0.3, axis: axis)
        let looped = framing.apply(
            to: FlockCamera(azimuth: 0.4, elevation: 0.3 + 2 * .pi, distance: 3), azimuth: 0.4,
            elevation: 0.3 + 2 * .pi, axis: axis)
        #expect(simd_dot(base.back, looped.back) > 0.9999)
        #expect(simd_dot(base.up, looped.up) > 0.9999)
    }
}
