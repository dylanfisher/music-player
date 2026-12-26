import Foundation
import Testing
import simd

@testable import Analysis
@testable import Choreography

/// The draws a loop's hits take again (`LoopHits`, ADR 0630), on made-up bars of 2 s.
@Suite(.largeStack) struct LoopHitsTests {
    /// The ways of the kicks on `beats` of each of 24 bars alike as `strength` says, at Loop Hits
    /// `share`: a bar after another. A nil strength is a track with no reading.
    static func ways(
        _ beats: [Double], share: Float = 1, strength: (Int) -> Double?
    ) -> [[SIMD3<Float>]] {
        var travel = HitTravel()
        travel.follow(seed: 4, changes: 0)
        let alike = (0..<24).flatMap { bar in
            Array(repeating: UInt8((strength(bar) ?? 0) * 255), count: 4)
        }
        let loops = DeepMap.Loops(
            starts: (0..<24).map { 2 * Double($0) }, endSeconds: 48, alike: Data(alike))
        return (0..<24).map { bar in
            beats.map { beat in
                // A hit is heard a little late, not always by as much.
                let seconds = 2 * Double(bar) + beat / 2 + (bar % 2 == 0 ? 0.004 : 0.03)
                let draw = LoopDraw(loops: loops, seed: 4, share: share)
                return travel.drawWay(
                    at: strength(bar) == nil ? nil : LoopHit(draw, at: seconds))
            }
        }
    }

    @Test func aLoopsHitsMoveTheSameWayEachRoundAndABreaksDrawAnew() {
        let rounds = Self.ways([0, 2]) { $0 >= 12 && $0 < 18 ? 0.3 : 0.95 }
        for round in 1..<8 { #expect(rounds[round] == rounds[0], "round \(round)") }
        #expect(simd_distance(rounds[0][0], rounds[0][1]) > 0.01)
        // Inside the break a bar is like none before it, nor like another.
        let broken = rounds[13..<17].flatMap { $0 }
        #expect(Set(broken).count == broken.count)
        #expect(!broken.contains(rounds[0][0]))
        // The loop after it settles on ways of its own.
        #expect(rounds[21] == rounds[20])
    }

    @Test func aHitTheRoundBeforeLacksDrawsItsOwn() {
        var seen = LoopHits<Int>(answer: 1)
        let loops = DeepMap.Loops(
            starts: (0..<8).map { 2 * Double($0) }, endSeconds: 16,
            alike: Data(repeating: 242, count: 32))
        func take(_ drawn: Int, _ seconds: Double) -> Int {
            seen.take(drawn, at: LoopHit(LoopDraw(loops: loops, seed: 4), at: seconds))
        }
        let first = [take(1, 0), take(2, 1)]
        #expect(first == [1, 2])
        // A new kick a 16th before the beat, between the two that repeat, then all three again.
        let second = [take(3, 2), take(4, 2.875), take(5, 3)]
        let third = [take(6, 4), take(7, 4.875), take(8, 5)]
        #expect(second == [1, 4, 2])
        #expect(third == second)
    }

    @Test func withNoReadingOrAWeakLoopEachHitDrawsFromTheOldStream() {
        let old = Self.ways([0, 2]) { _ in nil }
        let weak = Self.ways([0, 2]) { _ in 0.4 }
        let off = Self.ways([0, 2], share: 0) { _ in 0.95 }
        #expect(weak == old)
        #expect(off == old)
    }

    /// Hard music with a snare on each off-beat: a reading at 0 and no reading are the same run,
    /// and at 1 the snares come back to fewer ways.
    @Test func atZeroOrWithNoReadingTheDirectorIsAsBefore() {
        func frames(_ strength: Double?, lever: Double) -> [DirectorTests.Frame] {
            var base = TuningValues()
            (base[.loopHits], base[.loopCuts], base[.hitsTravel]) = (lever, 0, 1)
            let map = DirectorPhraseTests.map(duration: 60) { map in
                var deep = DirectorPhraseTests.deep(
                    grid: map.beats!, phraseFirstBar: 0, downbeat: 0.9, sections: map.sections)
                deep.loops = strength.map {
                    LoopCutsTests.loops($0, bars: Int(60 / SongPlanTests.beat / 4))
                }
                return deep
            }
            return DirectorTests.run(
                seconds: 60, base: base, director: Director(seed: 5), map: map
            ) { seconds in
                var features = DirectorTests.hard(seconds)
                let phase = (seconds / SongPlanTests.beat + 0.5)
                    .truncatingRemainder(dividingBy: 1)
                if phase < 1.0 / 60 / SongPlanTests.beat {
                    features.drums = HeardKickTests.snare
                }
                return features
            }
        }
        func ways(_ frames: [DirectorTests.Frame]) -> (hits: Int, ways: Int) {
            let hits = frames.map(\.direction).filter { $0.kickWave > 0 }
            return (hits.count, Set(hits.map { "\($0.hitTravel.way)" }).count)
        }
        let (off, unread) = (frames(0.95, lever: 0), frames(nil, lever: 1))
        #expect(off.map(\.direction) == unread.map(\.direction))
        let (before, loop) = (ways(off), ways(frames(0.95, lever: 1)))
        #expect(loop.hits == before.hits && loop.hits > 40, "\(loop), \(before) before")
        #expect(2 * loop.ways < before.ways, "\(loop), \(before) before")
    }
}
