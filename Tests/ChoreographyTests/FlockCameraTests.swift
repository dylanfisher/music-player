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

    /// The figure in the frame (rule 16, ADR 0331): a figure ahead of the camera at the
    /// center is whole and centered, one standing past the frame's side is mostly out of it
    /// and off center, one behind the camera isn't in it at all, and nearer it spans more.
    @Test func aFigureIsReadInTheFrameAsSeen() throws {
        let fieldOfView: Float = 0.8
        let aspect: Float = 16.0 / 9
        func seen(_ center: SIMD3<Float>, radius: Float = 1, distance: Float = 4) -> FigureInFrame {
            let camera = FlockCamera(azimuth: 0.4, elevation: 0.3, distance: distance)
            let matrix = camera.viewProjection(fieldOfView: fieldOfView, aspect: aspect)
            let world = camera.right * center.x + camera.up * center.y + camera.back * center.z
            return FigureInFrame(center: world, radius: radius, viewProjection: matrix)
        }
        let whole = seen(.zero)
        #expect(whole.inside == 1)
        #expect(try #require(whole.offset) < 1e-4)
        #expect(whole.span > 0.5 && whole.span < 1, "spans \(whole.span)")
        let aside = seen(SIMD3(3.2, 0, 0))
        #expect(aside.inside < 0.5, "inside \(aside.inside)")
        #expect(try #require(aside.offset) > 1)
        let behind = seen(SIMD3(0, 0, 8), radius: 0.5)
        #expect(behind.inside == 0)
        #expect(behind.offset == nil)
        #expect(seen(.zero, distance: 3).span > seen(.zero, distance: 6).span)
    }

    /// A showing's figure is each value's median over its readings (ADR 0381): one reading far
    /// off moves none of them, a reading behind the camera counts as out of the frame but gives
    /// no offset, and a showing whose figure was only ever behind the camera has none.
    @Test func aShowingsFigureIsTheMedianOfItsReadings() throws {
        let readings = [
            FigureInFrame(inside: 1, span: 0.6, offset: 0.1),
            FigureInFrame(inside: 0.9, span: 0.7, offset: 0.2),
            FigureInFrame(inside: 0.1, span: 3, offset: 1.8),
            FigureInFrame(inside: 0, span: 0, offset: nil),
            FigureInFrame(inside: 0.95, span: 0.65, offset: 0.3),
        ]
        let median = try #require(FigureInFrame.median(of: readings))
        #expect(median.inside == 0.9)
        #expect(median.span == 0.65)
        #expect(median.offset == 0.3)
        let behind = FigureInFrame(inside: 0, span: 0, offset: nil)
        let unseen = try #require(FigureInFrame.median(of: [behind, behind]))
        #expect(unseen.inside == 0 && unseen.offset == nil)
        #expect(FigureInFrame.median(of: []) == nil)
    }
}
