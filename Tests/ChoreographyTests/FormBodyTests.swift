import Foundation
import Testing
import simd

@testable import Choreography

/// Where the form sits in the frame (ADR 0276's body amendment): the aim drifts within its
/// reach, keeps a ball framed by the camera floor mostly in the frame, passes the center now
/// and then without resting there, and never jumps, a new track included.
@Suite struct FormBodyTests {
    /// The share of a ball of `radius` half heights centered `aim` frame halves off center
    /// that lies in a 16:9 frame, counted on a grid over its square.
    static func inFrame(aim: SIMD2<Float>, radius: Float) -> Float {
        let aspect: Float = 16.0 / 9
        let center = SIMD2(aim.x * aspect, aim.y)
        var inside = 0
        var all = 0
        let steps = 24
        for i in 0..<steps {
            for j in 0..<steps {
                let p = SIMD2(
                    (Float(i) + 0.5) / Float(steps) * 2 - 1, (Float(j) + 0.5) / Float(steps) * 2 - 1
                )
                guard simd_length(p) <= 1 else { continue }
                all += 1
                let at = center + radius * p
                if abs(at.x) <= aspect, abs(at.y) <= 1 { inside += 1 }
            }
        }
        return Float(inside) / Float(all)
    }

    @Test func theAimDriftsWithinItsReachAndKeepsTheFormInTheFrame() {
        let dt: Float = 1.0 / 30
        var centered = 0
        var frames = 0
        var leastInFrame: Float = 1
        var largestStep: Float = 0
        var farthest = SIMD2<Float>.zero
        var body = FormBody(seed: 1)
        var last = body.advance(dt: dt).aim
        for seed in UInt32(1)...8 {
            // A new track each 10 minutes: its drift starts elsewhere, and the aim eases there.
            body.reseed(seed)
            for _ in 0..<Int(600 / dt) {
                let aim = body.advance(dt: dt).aim
                farthest = simd_max(farthest, simd_abs(aim))
                largestStep = max(largestStep, simd_length(aim - last))
                last = aim
                frames += 1
                if simd_length(aim) <= 0.1 { centered += 1 }
                if frames % 300 == 0 {
                    leastInFrame = min(
                        leastInFrame, Self.inFrame(aim: aim, radius: CameraFloor.fill))
                }
            }
        }
        #expect(farthest.x <= FormBody.reach.x + 1e-5 && farthest.y <= FormBody.reach.y + 1e-5)
        let share = Float(centered) / Float(frames)
        // The center is one place among others: passed through, not rested in.
        #expect(share > 0.01 && share < 0.1, "centered \(share) of the time")
        #expect(leastInFrame > 0.9, "at least \(leastInFrame) of the ball in the frame")
        // Slow: at 30 fps under 0.008 frame halves a frame, a new track's ease included.
        #expect(largestStep < 0.008, "\(largestStep) frame halves in a frame")
    }

    /// Over many showings the bound's edge is drawn from hard to soft, hard the rarer, and the
    /// camera floor frames the flock whole on black in a minority of them; each showing's
    /// values are eased to, never jumped to.
    @Test func eachShowingDrawsAnEdgeAndAFillHardAndWholeTheRarer() {
        var body = FormBody(seed: 3)
        var softness: [Float] = []
        var whole = 0
        let showings = 200
        var last = body.advance(dt: 1.0 / 60)
        var largestStep: Float = 0
        for _ in 0..<showings {
            body.draw()
            var frame = last
            // Twenty seconds a showing, the eases' end read as its value.
            for _ in 0..<(20 * 60) {
                frame = body.advance(dt: 1.0 / 60)
                largestStep = max(largestStep, abs(frame.softness - last.softness))
                last = frame
            }
            softness.append(frame.softness)
            // Past about 1.15 the reach runs over the frame's top and bottom.
            if frame.fill < 1.15 { whole += 1 }
        }
        let hard = softness.filter { $0 < FormBody.hardUnder }.count
        #expect(
            softness.min()! < 0.05 && softness.max()! > 0.95,
            "\(softness.min()!) to \(softness.max()!)")
        #expect(hard > showings / 5 && hard < 2 * showings / 5, "\(hard) hard of \(showings)")
        #expect(whole > showings / 10 && whole < showings / 3, "\(whole) whole of \(showings)")
        #expect(largestStep < 0.005, "softness moved \(largestStep) in a frame")
    }
}
