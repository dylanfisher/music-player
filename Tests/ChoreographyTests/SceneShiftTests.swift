import Testing
import simd

@testable import Choreography

/// A big shift shown another way (ADR 0553).
@Suite struct SceneShiftTests {
    /// Steps `shift` from section 1 into 2, taking a turn of `size`, for `seconds`, and returns
    /// each frame's values.
    static func run(
        _ shift: inout SceneShift, _ size: Float, lever: Float = 1, seconds: Float, seed: UInt32
    ) -> [SIMD4<Float>] {
        _ = shift.step(section: 1, lever: lever, dt: 1 / 60)
        return (0..<Int(seconds * 60)).map { _ in
            if shift.step(section: 2, lever: lever, dt: 1 / 60) {
                _ = shift.turn(size, into: 2, gentle: 1, seed: seed)
            }
            return shift.values
        }
    }

    /// Each turn answers in some way, eased in with no jump and gone after, over seeds that draw
    /// all four; at Turn Answer 0 nothing.
    @Test func aTurnAnswersAndEbbs() {
        var ways = Set<Int>()
        for seed in 0..<40 as Range<UInt32> {
            var shift = SceneShift()
            let values = Self.run(&shift, 1, seconds: 150, seed: seed)
            #expect(values.map { simd_abs($0).max() }.max()! > 0.4)
            #expect(simd_abs(values.last!).max() < 0.01)
            #expect(zip(values.dropFirst(), values).allSatisfy { simd_abs($0 - $1).max() < 0.02 })
            ways.insert(shift.last!.rawValue)
        }
        #expect(ways.count == 4)
        var none = SceneShift()
        #expect(Self.run(&none, 1, lever: 0, seconds: 5, seed: 1).allSatisfy { $0 == .zero })
    }

    /// The size follows the turn of the intensity, up or down, and a jump in the track is none.
    @Test func theSizeIsTheTurns() {
        #expect(
            SceneShift.size(from: 0.2, to: 0.7) == 1 && SceneShift.size(from: 0.7, to: 0.2) == -1)
        #expect(SceneShift.size(from: 0.5, to: 0.52) == 0)
        var shift = SceneShift()
        #expect(
            !shift.step(section: 1, lever: 1, dt: 0.1) && !shift.step(section: 4, lever: 1, dt: 0.1)
        )
    }
}
