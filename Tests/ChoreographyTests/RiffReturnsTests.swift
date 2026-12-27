import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// A riff that comes back after a break bringing its draws back (`RiffReturns`, ADR 0641), on a made-up
/// song of 138 BPM: 16 bars of a riff two bars long, 12 bars that each play something else, and the riff
/// again.
@Suite(.largeStack) struct RiffReturnsTests {
    typealias Hit = DeepMap.Hits.Hit
    static let bar = 4 * SongPlanTests.beat
    static let riff = 16
    static let back = 28
    static let bars = 44

    static func inRiff(_ bar: Int) -> Bool { bar < riff || bar >= back }

    /// The 16ths of the bar's kicks, snares and hats, and its bass's keys.
    static func played(_ bar: Int) -> (kicks: [Int], snares: [Int], hats: [Int], bass: [Float?]) {
        guard inRiff(bar) else {
            var random = SeededRandom(seed: UInt32(bar))
            func some(_ share: Float) -> [Int] { (0..<16).filter { _ in random.next() < share } }
            return (some(0.2), some(0.15), some(0.3), (0..<16).map { _ in 30 + 24 * random.next() })
        }
        return bar % 2 == 0
            ? ([0, 3, 8, 11], [4, 12], [2, 6, 10, 14], (0..<16).map { $0 < 8 ? 40 : 43 })
            : ([0, 6, 8, 10], [4, 13], [2, 6, 10, 14], (0..<16).map { $0 < 12 ? 45 : 38 })
    }

    static func map() -> SongMap {
        DirectorPhraseTests.map(duration: Double(bars) * bar) { map in
            var deep = DirectorPhraseTests.deep(
                grid: map.beats!, phraseFirstBar: 0, downbeat: 0.9, sections: map.sections)
            deep.hits = DeepMap.Hits(
                (0..<bars).flatMap { index -> [Hit] in
                    let played = played(index)
                    func hits(_ places: [Int], _ drum: DeepMap.Hits.Drum) -> [Hit] {
                        places.map {
                            Hit(
                                seconds: (Double(index) + Double($0) / 16) * bar, drum: drum,
                                strength: 0.8, confidence: 0.4)
                        }
                    }
                    return hits(played.kicks, .kick) + hits(played.snares, .snare)
                        + hits(played.hats, .hat)
                })
            deep.figures = DeepMap.Figures(
                (0..<bars).map {
                    DeepMap.Figures.Bar(
                        bass: played($0).bass, melody: Array(repeating: nil, count: 16))
                })
            deep.loops = DeepMap.Loops(
                starts: (0..<bars).map { Double($0) * bar }, endSeconds: Double(bars) * bar,
                alike: Data(
                    (0..<bars).flatMap { index in
                        DeepMap.Loops.lags.map { lag -> UInt8 in
                            let isLoop =
                                lag > 1 && index >= lag && inRiff(index) && inRiff(index - lag)
                                && (index < riff) == (index - lag < riff)
                            return isLoop ? 242 : 60
                        }
                    }))
            return deep
        }
    }

    static func draw(_ share: Float) throws -> LoopDraw {
        let deep = try #require(map().deep)
        var draw = LoopDraw(loops: try #require(deep.loops), seed: 7)
        (draw.returns, draw.returnShare) = (RiffReturns(deep), share)
        return draw
    }

    @Test func aRiffBackAfterABreakTakesTheDrawsItHadAndTheBreakItsOwn() throws {
        let draw = try Self.draw(1)
        for slot: UInt32 in 1...4 {
            let origins = (0..<Self.bars).map { draw.origin(of: $0, slot: slot) }
            for bar in Self.back..<Self.bars {
                #expect(origins[bar] < Self.riff && origins[bar] % 2 == bar % 2, "\(origins)")
            }
            #expect(origins[Self.riff + 2..<Self.back - 2].allSatisfy { $0 >= Self.riff })
        }
        var plain = draw
        plain.returns = nil
        #expect(plain.origin(of: Self.back + 8, slot: 1) >= Self.riff)
    }

    /// A hit is found again however many came between.
    @Test func theRiffsHitsMoveAsTheyDidBefore() throws {
        func ways(_ draw: LoopDraw) -> [Int: [Int]] {
            var (seen, count) = (LoopHits<Int>(answer: 1), 0)
            var ways: [Int: [Int]] = [:]
            for bar in 0..<Self.bars {
                ways[bar] = (0..<16).map { place in
                    count += 1
                    let seconds = (Double(bar) + Double(place) / 16) * Self.bar + 0.004
                    return seen.take(count, at: LoopHit(draw, at: seconds))
                }
            }
            return ways
        }
        let draw = try Self.draw(1)
        let with = ways(draw)
        var plain = draw
        plain.returns = nil
        let without = ways(plain)
        func same(_ ways: [Int: [Int]], _ bar: Int, _ earlier: Int) -> Int {
            zip(ways[bar]!, ways[earlier]!).count { $0 == $1 }
        }
        // A few are freed by how often they came (`LoopHit.wear`).
        #expect(same(with, Self.back, 0) >= 12 && same(with, Self.back + 5, 1) >= 12)
        #expect(same(without, Self.back, 0) == 0)
    }

    /// Of three seeds' cuts once the riff is back, more go to a view it had before the break.
    @Test func theRiffsCutsGoBackToTheirViews() {
        func kept(_ lever: Double) -> (kept: Int, cuts: Int) {
            var base = TuningValues()
            base[.riffReturns] = lever
            return ([2, 3, 6] as [UInt32]).reduce(into: (kept: 0, cuts: 0)) { sum, seed in
                let cuts = DirectorTests.run(
                    seconds: Double(Self.bars - 1) * Self.bar, base: base,
                    director: Director(seed: seed), map: Self.map(), source: DirectorTests.hard
                ).filter { $0.direction.camera.cut }
                // A view is known by how high it is: the angle is given against the camera's own
                // orbit, and the distance goes with the part.
                func views(_ isIn: (Double) -> Bool) -> [Float] {
                    cuts.filter { isIn($0.time / Self.bar + 0.1) }.map(\.direction.camera.elevation)
                }
                let before = views { $0 < Double(Self.riff) }
                let after = views { $0 >= Double(Self.back) }
                sum.kept += after.count { view in before.contains { abs($0 - view) < 1e-3 } }
                sum.cuts += after.count
            }
        }
        let (old, new) = (kept(0), kept(1))
        #expect(new.cuts > 10 && new.kept > old.kept + 4, "\(new), \(old) at 0")
    }

    /// At 0 no draw looks past a loop, and the director's hits and cuts are given none to.
    @Test func atZeroOnlyALoopsBarsAreLookedBackTo() throws {
        let none = try Self.draw(0)
        var plain = none
        plain.returns = nil
        for bar in 0..<Self.bars {
            #expect(none.origin(of: bar, slot: 2) == plain.origin(of: bar, slot: 2))
        }
        for lever in [0.0, 1.0] {
            var base = TuningValues()
            base[.riffReturns] = lever
            let director = DirectorPhraseTests.director(Self.map(), at: 30 * Self.bar, base: base)
            #expect((director.loopHit(base)?.draw.returns != nil) == (lever > 0))
            #expect((director.cuts.loop.heard?.draw.returns != nil) == (lever > 0))
        }
    }
}
