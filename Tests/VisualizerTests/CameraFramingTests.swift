import Foundation
import Testing
import simd

@testable import Visualizer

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
}
