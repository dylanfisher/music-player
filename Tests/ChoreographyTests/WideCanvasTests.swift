import Testing
import simd

@testable import Choreography

/// The flock over one picture across two displays (`WideCanvas`, ADR 0538): in by the frame's
/// aspect, eased, and nothing at all up to 16:9.
@Suite struct WideCanvasTests {
    static let dt: Float = 1 / 60

    static func moment(aspect: Float, lever: Float = 1, sides: SIMD2<Float>? = nil)
        -> WideCanvas.Moment
    {
        WideCanvas.Moment(
            aspect: aspect, lever: lever, seed: 7, changes: 1, beat: 0.5, sides: sides)
    }

    @Test func theCanvasComesInByAspect() {
        #expect(WideCanvas.amount(aspect: 9.0 / 16) == 0)
        #expect(WideCanvas.amount(aspect: 16.0 / 9) == 0)
        #expect(WideCanvas.amount(aspect: 32.0 / 9) == 1)
        let aspects = stride(from: Float(16.0 / 9), through: 3, by: 0.05)
        let amounts = aspects.map { WideCanvas.amount(aspect: $0) }
        #expect(zip(amounts, amounts.dropFirst()).allSatisfy { $0 < $1 && $1 - $0 < 0.07 })
    }

    /// In and out over seconds, never a jump, and wholly gone at the end.
    @Test func theCanvasEasesInTimeToo() {
        var canvas = WideCanvas()
        for _ in 0..<60 { canvas.step(Self.moment(aspect: 16.0 / 9), dt: Self.dt) }
        #expect(canvas.frame == .none)
        var last = canvas.frame
        var steepest: Float = 0
        func run(_ aspect: Float, _ seconds: Float) {
            for _ in 0..<Int(seconds / Self.dt) {
                canvas.step(Self.moment(aspect: aspect), dt: Self.dt)
                steepest = max(steepest, abs(canvas.frame.share - last.share))
                last = canvas.frame
            }
        }
        run(3.4, 20)
        #expect(canvas.frame.share > 0.95 && canvas.frame.stretch > 1.8)
        run(16.0 / 9, 40)
        #expect(canvas.frame == .none)
        #expect(steepest < 0.01, "\(steepest)")
    }

    /// The field leans toward a half that is nearly empty, and toward neither while both are lit.
    @Test func anEmptyHalfDrawsTheBody() {
        func lean(_ sides: SIMD2<Float>) -> Float {
            var canvas = WideCanvas()
            for _ in 0..<600 {
                canvas.step(Self.moment(aspect: 3.4, sides: sides), dt: Self.dt)
            }
            return canvas.frame.lean
        }
        #expect(lean(SIMD2(0.7, 0.05)) > 0.8 && lean(SIMD2(0.05, 0.7)) < -0.8)
        #expect(lean(SIMD2(0.7, 0.5)) == 0)
    }

    /// The opening's throw, and the speed it frees, last while a half is empty and end in time.
    @Test func theOpeningHoldsForAnEmptyHalf() {
        func opening(_ sides: SIMD2<Float>, seconds: Float) -> WideCanvas.Frame {
            var canvas = WideCanvas()
            for _ in 0..<Int(seconds / Self.dt) {
                canvas.step(Self.moment(aspect: 3.4, sides: sides), dt: Self.dt)
            }
            return canvas.frame
        }
        let empty = opening(SIMD2(0.05, 0.5), seconds: 6)
        #expect(empty.thrown > 0.9 && empty.opening > 0.9)
        let lit = opening(SIMD2(0.4, 0.5), seconds: 6)
        #expect(lit.thrown < 0.3 && lit.opening < 0.3)
        let late = opening(SIMD2(0.05, 0.5), seconds: 18)
        #expect(late.thrown < 0.02 && late.opening < 0.02)
    }

    /// The view turns slowly over a wide canvas, whatever the orbit and the cuts ask, and its
    /// axis stays with it; up to 16:9 no pose differs.
    @Test func theWideViewTakesNoCut() {
        func turns(wide: Float) -> (most: Float, off: Float) {
            var rig = CameraRig()
            var inputs = CameraRig.Inputs()
            (inputs.dt, inputs.orbitSpeed, inputs.wide) = (Self.dt, 0.1, wide)
            var last: simd_quatf?
            var (most, off): (Float, Float) = (0, 0)
            for frame in 0..<1200 {
                inputs.move.cut = frame == 600
                if frame == 600 { inputs.move.angle = 1.2 }
                let pose = rig.step(inputs)
                let way = pose.camera.orientation
                if let last {
                    most = max(most, 2 * acos(min(abs(simd_dot(last.vector, way.vector)), 1)))
                }
                off = max(off, 1 - abs(simd_dot(rig.wideAxis, pose.camera.right)))
                last = way
            }
            return (most / Self.dt, off)
        }
        let narrow = turns(wide: 0)
        #expect(narrow.most > 1 && narrow.off < 1e-5)
        let wide = turns(wide: 1)
        #expect(wide.most <= CameraRig.wideCeiling * 1.1 && wide.off < 0.05, "\(wide)")
    }
}
