import Foundation
import Testing
import simd

@testable import Choreography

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

    /// Easing toward the overhead view never snaps: not when the camera passes straight under
    /// the flock mid-ease (where the shorter way to the top changes sides), and not when the
    /// orbit's elevation wraps at ±π. At `above` 0 it is the orbit's own elevation, at 1 the
    /// top.
    @Test func easingOverheadNeverSnaps() {
        // Under the flock and drifting through straight down while the look eases to above.
        var view = OverheadView()
        var previous = view.elevation(base: -1.4, above: 0)
        #expect(previous == -1.4)
        for step in 1...120 {
            let share = Float(step) / 120
            let now = view.elevation(base: -1.4 - 0.4 * share, above: share)
            #expect(abs(now - previous) < 0.05, "snapped \(now - previous) rad at \(share)")
            previous = now
        }
        #expect(abs(CameraCuts.wrapAngle(previous - .pi / 2)) < 1e-5)
        // Half way to above while the orbit's elevation wraps from π to -π.
        view = OverheadView()
        _ = view.elevation(base: 2.9, above: 0)
        previous = view.elevation(base: 2.9, above: 0.5)
        for step in 1...100 {
            let base = CameraCuts.wrapAngle(2.9 + 0.004 * Float(step))
            let now = view.elevation(base: base, above: 0.5)
            #expect(abs(now - previous) < 0.01, "snapped \(now - previous) rad at \(base)")
            previous = now
        }
    }
}
