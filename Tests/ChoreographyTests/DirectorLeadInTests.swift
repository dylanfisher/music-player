import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// A drop the deep map reads as a fake fires nothing, and a real drop's build and stop reach
/// the renderer (99v-a), on the hand-built maps of `DirectorDropTests`.
@Suite struct DirectorLeadInTests {
    static let beat = SongPlanTests.beat
    static let bar = 4 * beat
    /// The real drop, four bars after the fake at 10 s.
    static let real = 10 + 4 * bar

    /// A breakdown, a drop at 10 s the deep map reads as a fake when `fake`, else a main part,
    /// and the largest drop four bars on.
    static func fakeThenReal(fake: Bool) -> SongMap {
        var map = DirectorPhraseTests.map(
            duration: 26,
            [
                SongPlanTests.Part(start: 0, kind: .breakdown, intensity: 0.4),
                SongPlanTests.Part(
                    start: 10, kind: fake ? .drop : .main, intensity: 0.8,
                    dropRank: fake ? 2 : nil),
                SongPlanTests.Part(start: real, kind: .drop, intensity: 0.95, dropRank: 1),
            ]
        ) {
            DirectorPhraseTests.deep(
                grid: $0.beats!, phraseFirstBar: 0, downbeat: 0.9, sections: $0.sections)
        }
        map.deep?.drops =
            (fake ? [DeepMap.DropReading(section: 1, seconds: 10, fake: 0.9)] : [])
            + [DeepMap.DropReading(section: 2, seconds: real, fake: 0)]
        return map
    }

    /// The seconds of each burst and the last drop's move, playing `map` from 8 s to a beat
    /// after the real drop with `seed`.
    static func play(_ map: SongMap, seed: UInt32 = 1) -> (
        bursts: [Double], move: DropMove?, director: Director
    ) {
        let fps = 20.0
        var director = DirectorPhraseTests.director(map, seed: seed, at: 8)
        var bursts: [Double] = []
        for index in 1...Int((real + beat - 8) * fps) {
            let time = 8 + Double(index) / fps
            let direction = director.step(
                features: DirectorTests.hard(time), occupancy: nil, dt: Float(1 / fps),
                base: TuningValues(), position: time)
            if direction.burst > 0 { bursts.append(time) }
        }
        return (bursts, director.dropMoves.last, director)
    }

    /// The fake at 10 s fires no burst and no move; the real drop four bars on bursts and
    /// takes over with its move, built up to from the breakdown before the fake.
    @Test func aFakeDropFiresNothingAndTheRealOneItsMove() {
        let played = Self.play(Self.fakeThenReal(fake: true))
        #expect(played.bursts.count == 1, "\(played.bursts)")
        #expect(played.bursts.allSatisfy { abs($0 - Self.real) <= 2 / 20 }, "\(played.bursts)")
        #expect(played.move != nil && played.director.dropMoves.count == 1)
        #expect(played.director.log.lines.contains { $0.contains("a fake, sure 0.90") })
    }

    /// A drop's draw of the moves' is its own, the same however many drops picked before it:
    /// a fake that picks nothing, or a drop a seek passed, moves no later drop's draw.
    @Test func aDropsDrawIsItsOwn() {
        for seed: UInt32 in 1...8 {
            var fresh = DropMoves(seed: seed)
            var played = DropMoves(seed: seed)
            for section in 0..<4 {
                _ = played.pick(
                    for: SongPlan.Event(
                        kind: .drop(rank: 1), seconds: Double(section), section: section,
                        size: 1),
                    at: DropMoves.Moment(size: 1, formation: .sphere, fieldActive: false))
            }
            #expect(fresh.draw(5) == played.draw(5), "seed \(seed)")
            fresh.startTrack(seed: nil)
        }
    }

    /// `DirectorDropTests`' drop at 10 s after a breakdown, read with a build from 3 s and a
    /// stop of two beats when `leadIn`, else with neither.
    static func leadIn(_ leadIn: Bool) -> SongMap {
        var map = DirectorDropTests.map(before: .breakdown)
        map.deep?.drops = [
            leadIn
                ? DeepMap.DropReading(
                    section: 1, seconds: 10, fake: 0, buildStart: 3, tension: 0.8,
                    stopStart: 10 - 2 * beat, stopBeats: 2)
                : DeepMap.DropReading(section: 1, seconds: 10, fake: 0)
        ]
        return map
    }

    /// The values the renderer reads, `tunes`, at each of `times`, playing `map` from `from`.
    static func read(
        _ map: SongMap, from: Double, at times: [Double], _ tunes: [Tune]
    ) -> [[Float]] {
        let fps = 20.0
        var director = DirectorPhraseTests.director(map, at: from)
        var read: [[Float]] = []
        for index in 1...Int((times.max()! - from) * fps + 0.5) {
            let time = from + Double(index) / fps
            let direction = director.step(
                features: DirectorTests.hard(time), occupancy: nil, dt: Float(1 / fps),
                base: TuningValues(), position: time)
            if times.contains(where: { abs($0 - time) < 0.5 / fps }) {
                let tuning = DirectedTuning(base: TuningValues(), direction: direction)
                read.append(tunes.map { tuning.float($0) })
            }
        }
        return read
    }

    /// A build's last bar reaches the renderer more ordered, with longer streaks, than the
    /// same moment with no build, played through or sought into a beat before.
    @Test func aBuildReachesTheRenderer() {
        let end = 10 - 2 * Self.beat - 0.1
        for from in [2, end - 2 * Self.beat] {
            let built = Self.read(
                Self.leadIn(true), from: from, at: [end], [.swarmJitter, .streakFrames])
            let plain = Self.read(
                Self.leadIn(false), from: from, at: [end], [.swarmJitter, .streakFrames])
            #expect(
                built[0][0] < plain[0][0] && built[0][1] > plain[0][1], "\(from): \(built) \(plain)"
            )
        }
    }

    /// A stop's middle reaches the renderer stiller, its streaks shorter, than the same moment with no
    /// stop.
    @Test func aStopReachesTheRenderer() {
        let middle = 10 - Self.beat
        let stopped = Self.read(
            Self.leadIn(true), from: 6, at: [middle], [.streakFrames, .swarmJitter])
        let plain = Self.read(
            Self.leadIn(false), from: 6, at: [middle], [.streakFrames, .swarmJitter])
        #expect(stopped[0][0] < plain[0][0] && stopped[0][1] < plain[0][1], "\(stopped) \(plain)")
    }
}
