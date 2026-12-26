import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// A kick that leads the music is answered in ways that vary, and other music as before (ADR
/// 0601).
@Suite(.largeStack) struct BrutalKickTests {
    static let beat = SongPlanTests.beat
    /// A hard track that is loud throughout.
    static let map = SongPlanTests.map(
        duration: 100, [SongPlanTests.Part(start: 0, kind: .main, intensity: 0.95)], calm: 0.1)

    /// Loud hard music of a kick filling the lows with next to nothing beside it; with `hats`, a
    /// busier one with lighter lows.
    static func techno(_ seconds: Double, hats: Bool = false) -> LiveFeatures {
        let since = Float(seconds.truncatingRemainder(dividingBy: beat))
        var live = LiveFeatures(
            bands: SIMD16(repeating: 0.62), level: 0.95, onsets: SIMD3(exp(-since / 0.12), 0, 0),
            isTapped: true)
        for band in Orbs.lowBands { live.bands[band] = hats ? 0.76 : 0.91 }
        live.accents.hiHatRate = hats ? 8 : 2
        if since < Float(1 / DirectorTests.fps) {
            live.drums = DrumReading(
                kick: 0.25, snare: 0, hat: 0, kickConfidence: 0.4, snareConfidence: 0,
                hatConfidence: 0)
        }
        return live
    }

    /// The lead rises with the weight of the lows and falls with what else is heard, by degree.
    @Test func theLeadIsHowFarTheKickIsAlone() {
        func lead(
            low: Float = 0.91, hardness: Float = 0.86, calm: Float = 0,
            _ beside: BrutalKick.Beside
        ) -> Float {
            BrutalKick.leading(
                low: low, kick: 0.25, hardness: hardness, calm: calm, beside: beside)
        }
        // "Don't Laugh" at 1:54, with a synth line; the same with a voice; "Wake Me", whose kick
        // lies in a fuller, lighter mix.
        let brutal = lead(.init(hats: 0.18, snares: 0.8, line: 0.4))
        #expect(brutal > 0.9)
        #expect(lead(.init(voice: 1, hats: 0.18)) < 0.1)
        #expect(lead(low: 0.79, .init(hats: 0.45, snares: 1)) < 0.1)
        #expect(lead(calm: 0.6, .init()) == 0)
        let fuller = lead(.init(hats: 0.6, snares: 2))
        #expect(fuller > 0.2 && fuller < brutal)
    }

    struct Run {
        var frames: [(time: Double, direction: Direction)]
        /// The most of each answer after each kick, by kick.
        var kicks: [[Float]] = []

        init(lever: Double, hats: Bool = false, seconds: Double = 90) {
            var base = TuningValues()
            base[.loneKick] = lever
            frames = DirectorTests.run(
                seconds: seconds, base: base, director: Director(seed: 5),
                map: BrutalKickTests.map,
                source: { BrutalKickTests.techno($0, hats: hats) }
            ).map { ($0.time, $0.direction) }
            var last = -1
            for frame in frames where frame.time > 30 {
                let kick = Int(frame.time / BrutalKickTests.beat)
                if kick != last { kicks.append([0, 0, 0]) }
                last = kick
                let answers = frame.direction.largerWorld.answers
                for (index, value) in [answers.flash, answers.burst, answers.trailLight]
                    .enumerated()
                {
                    kicks[kicks.count - 1][index] = max(kicks[kicks.count - 1][index], value)
                }
            }
        }
    }

    /// Over a minute of such a kick each answer comes and goes, some kicks have two and some none,
    /// and the same seed gives the same. The flashes come no oftener than a drop's strobe.
    @Test func theAnswersComeAndGoAndMix() {
        let run = Run(lever: 1.5)
        for answer in 0..<3 {
            let on = run.kicks.filter { $0[answer] > 0.1 }.count
            #expect(on > run.kicks.count / 10 && on < run.kicks.count * 9 / 10, "\(answer): \(on)")
        }
        let counts = run.kicks.map { kick in kick.filter { $0 > 0.1 }.count }
        #expect(counts.contains(0) && counts.contains(1) && counts.contains { $0 > 1 })
        #expect(run.kicks == Run(lever: 1.5).kicks)
        var flashes: [Double] = []
        for (before, now) in zip(run.frames, run.frames.dropFirst())
        where before.direction.largerWorld.answers.flash == 0
            && now.direction.largerWorld.answers.flash > 0
        {
            flashes.append(now.time)
        }
        let gaps = zip(flashes, flashes.dropFirst()).map { $1 - $0 }
        #expect(gaps.allSatisfy { $0 > 1 / Double(DropVerbs.strobeRate) - 0.02 }, "\(gaps)")
    }

    /// At Lone Kick 0, and in a fuller mix with a lighter kick, nothing outside the body answers.
    @Test func otherMusicIsAsBefore() {
        for run in [Run(lever: 0, seconds: 50), Run(lever: 1.5, hats: true, seconds: 50)] {
            #expect(run.frames.allSatisfy { $0.direction.largerWorld.answers.isNone })
        }
    }
}
