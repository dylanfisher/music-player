import Testing
import simd

@testable import Choreography

/// Close shots that stay close where there is a hard edge to see (ADR 0561).
@Suite struct CameraCloseTests {
    /// Where the eye stands after eight seconds of a close shot of a hard body of reach 1, whose frame
    /// counts as `fog`.
    private func distance(close: Float, fog: Float) -> Float {
        var (rig, floor) = (CameraRig(), CameraFloor())
        var last: Float = 0
        for _ in 0..<480 {
            floor.follow(1, dt: 1.0 / 60)
            floor.heed(fog: fog, calm: 0, dt: 1.0 / 60)
            var inputs = CameraRig.Inputs()
            (inputs.dt, inputs.floor, inputs.lookDistance) = (1.0 / 60, floor, 1.5)
            (inputs.fieldOfView, inputs.body.hardness) = (1.22, 1)
            (inputs.move.distance, inputs.move.close) = (0.7, close)
            last = rig.step(inputs).floored
        }
        return last
    }

    @Test func aCloseShotOfAnEdgeStaysCloseButNotInFog() {
        let (close, held) = (distance(close: 1, fog: 0.1), distance(close: 0, fog: 0.1))
        #expect(close < 0.88 * held, "\(close) against \(held)")
        #expect(close > 1, "the eye stays outside the body")
        let (foggy, floored) = (distance(close: 1, fog: 0.8), distance(close: 0, fog: 0.8))
        #expect(abs(foggy - floored) < 0.02 * floored, "\(foggy) against \(floored)")
    }

    @Test(arguments: [(true, Float(1), true), (false, 1, false), (true, 0, false)])
    func onlyACloseShotOfAnEdgeAsksForIt(edge: Bool, share: Float, asks: Bool) {
        var cuts = CameraCuts(seed: 1)
        cuts.course.share = share
        cuts.cutDistance = 0.7
        for _ in 0..<600 { cuts.stepClose(edge: edge, dt: 1.0 / 60) }
        #expect((cuts.frame.close > 0.9) == asks)
        #expect(asks || cuts.frame.close == 0)
        // A look that is still new says nothing of its edge.
        cuts.stepClose(edge: nil, dt: 1.0 / 60)
        #expect((cuts.frame.close > 0.9) == asks)
        cuts.cutDistance = 1
        for _ in 0..<1200 { cuts.stepClose(edge: edge, dt: 1.0 / 60) }
        #expect(cuts.frame.close == 0)
    }
}
