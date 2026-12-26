import Foundation
import Testing
import simd

@testable import Choreography

/// The camera doesn't stay for tens of seconds where there is next to nothing to see: a body cut off
/// by an otherwise empty frame's edge comes in, and a look round from inside a hollow ends early.
@Suite struct PlaceEaseTests {
    /// The composition's aim over `seconds`, its densest part a little further out than its middle;
    /// `lit` of the frame's cells lit, nil for no count, and `off` of the flock off the frame.
    static func aims(lit: Float?, off: Float, seconds: Int = 40) -> [SIMD2<Float>] {
        var rig = CameraRig()
        let place = Ikebana.Placement(share: 1, way: SIMD2(0.25, 0.97), fill: 0.6, off: 0.86)
        var dense = SIMD2<Float>.zero
        return (0..<seconds * 60).map { _ in
            var inputs = CameraRig.Inputs()
            inputs.dt = 1.0 / 60
            inputs.floor.follow(0.8, dt: 1)
            inputs.body.place = place
            if let lit { (inputs.dense, inputs.lit, inputs.offFrame) = (dense, lit, off) }
            let aim = rig.step(inputs).aim
            dense = aim + SIMD2(0, 0.05)
            return aim
        }
    }

    @Test func aBodyCutOffByAnEmptyFrameComesInAsOneSlowMove() throws {
        let still = try #require(Self.aims(lit: nil, off: 0).first)
        #expect(still.y > 0.7)
        let aims = Self.aims(lit: 0.12, off: 0.2)
        let last = try #require(aims.last)
        // In the picture, and still off the center on its own side.
        #expect((0.3...0.5).contains(last.y), "\(last)")
        for (one, next) in zip(aims, aims.dropFirst()) {
            #expect(simd_length(next - one) * 60 <= PlaceEase.fastest + 1e-3)
            #expect(next.y <= one.y + 1e-5, "it turned back")
        }
        // With no count, with something in the rest of the frame, or whole in it, it stays.
        #expect(Self.aims(lit: nil, off: 0.2).allSatisfy { $0 == still })
        #expect(Self.aims(lit: 0.4, off: 0.2).allSatisfy { $0 == still })
        #expect(Self.aims(lit: 0.12, off: 0).allSatisfy { $0 == still })
    }

    /// The seconds a look round from inside lasts where it sees `share` of the light from outside.
    static func inside(share: Float) -> Float {
        var explore = CameraExplore(seed: 3)
        let moment = CameraCuts.Moment(
            beatBegan: false, barLine: false, downbeat: false, sectionStart: false, holding: false,
            hardness: 0.45, calm: 0.1, formation: .rings, beatDue: false, barDue: false,
            timeToBeat: 0.5, beatSeconds: 0.5, turnCeiling: 2.5, rollCeiling: 0.06, pace: 4,
            beats: 0)
        var (seconds, began) = (Float(0), false)
        for _ in 0..<(200 * 60) {
            explore.light = 0.01 * (1 + (share - 1) * explore.share)
            explore.step(dt: 1.0 / 60, moment: moment, tier: .medium, depth: 1)
            if explore.holding { (seconds, began) = (seconds + 1.0 / 60, true) }
            if began, !explore.holding { break }
        }
        return seconds
    }

    @Test func aLookRoundThatSeesNextToNothingEndsEarly() {
        #expect(Self.inside(share: 0.15) < 20)
        #expect(Self.inside(share: 0.6) >= 30)
    }
}
