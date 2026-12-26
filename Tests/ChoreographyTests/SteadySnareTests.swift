import Testing

@testable import Analysis
@testable import Choreography

/// Every snare of a punchy, sparse drum passage answers (`SteadySnare`), on a made-up intro
/// before a drop with a snare on beats 2 and 4 and a kick on 1 and 3.
@Suite(.largeStack) struct SteadySnareTests {
    /// The size of each snare's answer in the 32 s intro, under `lever`, on music `calm`.
    static func snares(lever: Double, calm: Float = 0.1) -> [Float] {
        let beat = SongPlanTests.beat
        let map = SongPlanTests.map(
            duration: 80 * beat,
            [
                .init(start: 0, kind: .intro, intensity: 0.27),
                .init(start: 64 * beat, kind: .drop, intensity: 0.9, dropRank: 1),
            ], calm: calm)
        var base = TuningValues()
        base[.steadySnare] = lever
        var last = -1
        var struck: [Int] = []
        var frame = 0
        let run = SongPlanTests.run(seconds: 60 * beat, map: map, base: base) { seconds in
            var features = LiveFeatures(
                bands: SIMD16(repeating: 0.3), level: 0.4, onsets: .zero, isTapped: true)
            let now = Int(seconds / beat)
            if now != last {
                features.drums = now % 2 == 1 ? HeardSnareTests.snare : HeardKickTests.kick
                if now % 2 == 1 { struck.append(frame) }
                last = now
            }
            frame += 1
            return features
        }
        return struck.map { abs(run.frames[$0].direction.snareTwist) }
    }

    /// Fails without the floor, where the quiet intro's kick sizes some snares to a fraction of
    /// the others.
    @Test func everySnareOfAPunchyIntroAnswers() {
        let before = Self.snares(lever: 0)
        let after = Self.snares(lever: 1)
        let least = SteadySnare.size * Float(Tune.snareTwist.defaultValue)
        #expect(before.contains { $0 < least / 2 }, "\(before)")
        // The first hit comes before the track's hardness is read.
        #expect(after.count > 20 && after.dropFirst().allSatisfy { $0 > 0.95 * least }, "\(after)")
    }

    /// Calm music gets no shocks (rule 6): the lever changes nothing there.
    @Test func calmMusicIsLeftAsItWas() {
        #expect(Self.snares(lever: 1, calm: 0.9) == Self.snares(lever: 0, calm: 0.9))
    }
}
