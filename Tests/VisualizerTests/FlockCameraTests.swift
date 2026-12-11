import Foundation
import Testing
import simd

@testable import Choreography
@testable import Visualizer

/// Full 360° quaternion camera (ADR 0256): continuous pole-crossing basis, overhead and
/// underneath orb projection, and piano glint unprojection from any angle.
@Suite struct FlockCameraTests {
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

    /// The form's aim (`FormBody`) moves every point of the picture by the same share of the
    /// frame, near or far, so no part moves apart from the rest, and keeps its size.
    @Test func theAimShiftsThePictureAsOne() {
        let vp = FlockRenderer.camera(
            azimuth: 0.7, elevation: 0.2, distance: 2.4, fieldOfView: 1.2, aspect: 16.0 / 9)
        let aim = SIMD2<Float>(0.3, -0.15)
        let aimed = FlockRenderer.aimed(vp, at: aim)
        for point in [SIMD3<Float>(0, 0, 0), SIMD3(0.8, -0.3, 0.5), SIMD3(-0.6, 0.4, -0.9)] {
            let before = vp * SIMD4(point, 1)
            let after = aimed * SIMD4(point, 1)
            let moved = SIMD2(after.x, after.y) / after.w - SIMD2(before.x, before.y) / before.w
            #expect(simd_length(moved - aim) < 1e-5, "\(point) moved \(moved)")
            #expect(abs(after.w - before.w) < 1e-6 && abs(after.z - before.z) < 1e-6)
        }
    }
}
