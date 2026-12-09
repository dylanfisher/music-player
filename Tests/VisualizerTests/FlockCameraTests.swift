import Foundation
import Testing
import simd

@testable import Visualizer

/// Full 360° quaternion camera (ADR 0256): continuous pole-crossing basis, overhead and
/// underneath orb projection, and piano glint unprojection from any angle.
@Suite struct FlockCameraTests {
    /// Sweeping elevation through a full 360° loop (-π to +π) over both poles keeps an
    /// orthonormal basis with no up-vector flips or NaNs.
    @Test func elevationLoopOverBothPolesNeverFlips() {
        let steps = 180
        var previous: FlockCamera?
        for step in 0...steps {
            let elevation = -Float.pi + 2 * Float.pi * Float(step) / Float(steps)
            let camera = FlockCamera(azimuth: 0.7, elevation: elevation, distance: 3)
            #expect(abs(simd_length(camera.right) - 1) < 1e-5)
            #expect(abs(simd_length(camera.up) - 1) < 1e-5)
            #expect(abs(simd_length(camera.back) - 1) < 1e-5)
            #expect(abs(simd_dot(camera.right, camera.up)) < 1e-5)
            #expect(abs(simd_dot(camera.right, camera.back)) < 1e-5)
            #expect(abs(simd_dot(camera.up, camera.back)) < 1e-5)
            #expect(simd_length(simd_cross(camera.right, camera.up) - camera.back) < 1e-5)
            if let previous {
                let upDot = simd_dot(previous.up, camera.up)
                let backDot = simd_dot(previous.back, camera.back)
                #expect(upDot > 0.9, "up flipped at elevation \(elevation): dot \(upDot)")
                #expect(backDot > 0.9, "back jumped at elevation \(elevation): dot \(backDot)")
            }
            let vp = camera.viewProjection(fieldOfView: 1, aspect: 16.0 / 9)
            for col in 0..<4 {
                #expect(
                    vp[col].x.isFinite && vp[col].y.isFinite && vp[col].z.isFinite
                        && vp[col].w.isFinite)
            }
            previous = camera
        }
    }

    /// Looking straight down from the top pole (+π/2), straight up from underneath (-π/2), and
    /// inverted (+π) keeps positive, identical projected orb radii for an orb at the center.
    @Test func orbProjectionStaysPositiveOverheadAndUnderneath() {
        let equator = FlockRenderer.camera(
            azimuth: 0, elevation: 0, distance: 3, fieldOfView: 1, aspect: 1.5)
        let baseline = FlockRenderer.place(
            of: SIMD4(0, 0, 0, 0.2), equator, width: 192, height: 128)
        #expect(baseline.z > 1)
        for elevation: Float in [.pi / 2, -.pi / 2, .pi, -.pi, 2.1] {
            let vp = FlockRenderer.camera(
                azimuth: 1.1, elevation: elevation, distance: 3, fieldOfView: 1, aspect: 1.5)
            let place = FlockRenderer.place(of: SIMD4(0, 0, 0, 0.2), vp, width: 192, height: 128)
            #expect(abs(place.x - 96) < 1e-3 && abs(place.y - 64) < 1e-3)
            #expect(
                abs(place.z - baseline.z) < 1e-3,
                "radius \(place.z) vs \(baseline.z) at elevation \(elevation)")
        }
    }

    /// Piano glints unproject to the requested screen position from straight overhead and
    /// underneath as well as at the equator.
    @Test func pianoGlintsLandOnTargetOverheadAndUnderneath() {
        var glints = SIMD16<Float>.zero
        glints[0] = -0.5
        glints[1] = 0.4
        glints[2] = 1
        for elevation: Float in [.pi / 2, -.pi / 2, .pi] {
            let vp = FlockRenderer.camera(
                azimuth: 0.9, elevation: elevation, distance: 2.5, fieldOfView: 1.1,
                aspect: 16.0 / 9)
            let note = FlockRenderer.notes(glints, viewProjection: vp).0
            let clip = vp * SIMD4(note.x, note.y, note.z, 1)
            #expect(abs(clip.x / clip.w + 0.5) < 1e-3 && abs(clip.y / clip.w - 0.4) < 1e-3)
        }
    }
}
