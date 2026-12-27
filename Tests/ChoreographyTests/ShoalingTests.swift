import Testing
import simd

@testable import Analysis
@testable import Choreography

/// What the unseen predator the flocks dart from lives on (ADR 0636).
@Suite struct ShoalingTests {
    /// Eight seconds of kicks of `size` every `beat` seconds, then as long without any.
    private static func played(
        seed: UInt32 = 5, size: Float = 0.8, beat: Double = 0.35, hardness: Float = 0.8,
        calm: Float = 0, lever: Float = 1, framesPerSecond: Int = 60
    ) -> [Shoaling.Frame] {
        var shoal = Shoaling()
        var kicks = 0
        return (0..<(16 * framesPerSecond)).map { frame in
            let at = Double(frame) / Double(framesPerSecond)
            let strikes = at < 8 && at >= Double(kicks) * beat - 1e-9
            if strikes { kicks += 1 }
            shoal.step(
                seed: seed, hit: strikes ? size : 0, hardness: hardness, calm: calm, lever: lever,
                dt: 1 / Float(framesPerSecond))
            return shoal.frame
        }
    }

    @Test func hardFastKicksFeedItAndWithoutThemItTires() {
        let hard = Self.played().map(\.energy)
        #expect(hard.allSatisfy { $0 >= 0 && $0 <= 1 })
        #expect(hard[300..<480].min()! > 0.5, "\(hard[300..<480].min()!)")
        #expect(hard.last == 0)
        // Slower or lighter kicks, and softer music, feed it less.
        for less in [
            Self.played(beat: 0.7), Self.played(size: 0.5), Self.played(hardness: 0.45),
        ] {
            #expect(less.map(\.energy).max()! < hard.max()!)
        }
    }

    @Test func calmMusicLeavesItNothing() {
        #expect(Self.played(calm: 0.5).allSatisfy { $0.energy == 0 && $0.lunge == 0 })
        #expect(Self.played(hardness: 0.2).allSatisfy { $0.energy == 0 && $0.lunge == 0 })
        #expect(Self.played(lever: 0).allSatisfy { $0.energy == 0 && $0.lunge == 0 })
    }

    @Test func aSeedGivesTheSamePredatorAtAnyFrameRate() throws {
        let slow = Self.played()
        #expect(slow == Self.played())
        let fast = Self.played(framesPerSecond: 120)
        #expect(slow.last?.start == fast.last?.start && slow.last?.way == fast.last?.way)
        #expect(abs(slow[400].energy - fast[801].energy) < 0.02)
        let other = Self.played(seed: 6)
        #expect(other.last?.start != slow.last?.start)
        #expect(abs(simd_length(try #require(slow.last).way) - 1) < 1e-4)
    }
}
