import Testing

@testable import Choreography

/// What the turning of the quiet flocks lives on (ADR 0642).
@Suite struct CirclingTests {
    /// Twenty seconds of `level`, then ten of silence, and the frame at the end of each.
    private static func played(
        soft: Float = 1, lever: Float = 1, framesPerSecond: Int = 60, level: (Double) -> Float
    ) -> (sounding: Circling.Frame, silent: Circling.Frame) {
        var circling = Circling()
        func step(_ seconds: Int, _ level: (Double) -> Float) -> Circling.Frame {
            for frame in 0..<(seconds * framesPerSecond) {
                circling.step(
                    seed: 5, level: level(Double(frame) / Double(framesPerSecond)), soft: soft,
                    lever: lever, dt: 1 / Float(framesPerSecond))
            }
            return circling.frame
        }
        return (step(20, level), step(10) { _ in 0 })
    }

    @Test func heldSoundFeedsItAndSilenceLetsItDie() {
        let held = Self.played { _ in 0.6 }
        #expect(held.sounding.held > 0.95 && held.sounding.amount > 0.95, "\(held.sounding)")
        #expect(held.silent.held < 0.06, "\(held.silent)")
        // As loud at its peaks, but each note dies away before the next.
        let struck = Self.played { at in
            max(0.6 - 1.6 * Float(at.truncatingRemainder(dividingBy: 0.6)), 0)
        }
        #expect(struck.sounding.held < 0.5 * held.sounding.held, "\(struck.sounding)")
        let fast = Self.played(framesPerSecond: 120) { _ in 0.6 }
        #expect(abs(fast.sounding.held - held.sounding.held) < 0.02)
    }

    /// Hard, loud music and the lever at 0 leave none of it, and half soft music has half.
    @Test func itFollowsHowSoftTheMusicIs() {
        #expect(Self.played(soft: 0) { _ in 0.6 }.sounding == Circling.Frame())
        #expect(Self.played(lever: 0) { _ in 0.6 }.sounding == Circling.Frame())
        #expect(abs(Self.played(soft: 0.5) { _ in 0.6 }.sounding.amount - 0.5) < 0.02)
    }
}
