import Foundation
import Testing

@testable import Choreography

/// The puffs a voice's syllables let go (ADR 0609, `VoicePuffs`).
@Suite struct VoicePuffsTests {
    /// Thirty seconds of syllables, 0.4 s apart, `loud` each, for a voice that leads by `voice`; every
    /// puff let go, at its largest.
    static func sung(
        loud: Float, voice: Float = 1, held: Float = 0.1, lever: Float = 1, fps: Int = 60
    ) -> [VoicePuffs.Puff] {
        var puffs = VoicePuffs()
        var all: [UInt32: VoicePuffs.Puff] = [:]
        for frame in 0..<(30 * fps) {
            let at = (Float(frame) / Float(fps)).truncatingRemainder(dividingBy: 0.4)
            let band: Float = at < held ? loud : 0.1 * loud
            puffs.step(
                VoicePuffs.Moment(
                    voice: voice, isSinging: true, syllable: loud * exp(-at / 0.09), band: band,
                    loudness: loud, calm: 0.5, beatSeconds: 0.5, seed: 7),
                lever: lever, dt: 1 / Float(fps))
            #expect(puffs.puffs.count <= VoicePuffs.most)
            for puff in puffs.puffs { all[puff.number] = puff }
        }
        return all.values.sorted { $0.number < $1.number }
    }

    static func mean(_ puffs: [VoicePuffs.Puff]) -> Float {
        puffs.reduce(0) { $0 + $1.size } / Float(max(puffs.count, 1))
    }

    /// Louder syllables let more and bigger ones go, a held one fills its own, no two are alike and
    /// some syllables let none go.
    @Test func aSyllableLetsOneGoByItsLoudnessAndLength() {
        let (loud, soft) = (Self.sung(loud: 1), Self.sung(loud: 0.25))
        #expect(loud.count > soft.count && loud.count < 75, "\(loud.count) \(soft.count)")
        #expect(Self.mean(loud) > 1.4 * Self.mean(soft), "\(Self.mean(loud)) \(Self.mean(soft))")
        #expect(Self.mean(Self.sung(loud: 1, held: 0.39)) > 1.1 * Self.mean(loud))
        #expect(Set(loud.map(\.size)).count == loud.count)
        // The same whatever the frame rate, about.
        #expect(abs(Self.sung(loud: 1, fps: 120).count - loud.count) <= 3)
    }

    @Test func noneWithNoVoiceAndAtZero() {
        #expect(Self.sung(loud: 1, voice: 0).isEmpty)
        #expect(Self.sung(loud: 1, lever: 0).isEmpty)
    }

    /// It slows and widens as it goes, and has let go by its end.
    @Test func itThinsOutInTheAir() {
        var puff = VoicePuffs.Puff()
        (puff.size, puff.pace, puff.life) = (0.8, 1.5, 1)
        var last = puff
        for step in 1...20 {
            puff.age = Float(step) / 20
            #expect(puff.travelled > last.travelled && puff.speed < last.speed)
            #expect(puff.radius > last.radius)
            last = puff
        }
        #expect(puff.hold == 0)
    }
}
