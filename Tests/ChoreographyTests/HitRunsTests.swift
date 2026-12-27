import Testing

@testable import Analysis
@testable import Choreography

/// A roll and a fill by the map's hits (ADR 0637), on the bars of `HitFiguresTests`.
@Suite(.largeStack) struct HitRunsTests {
    typealias Hit = DeepMap.Hits.Hit

    /// Snares on the 16ths of bar 18's second half.
    static let roll = (8..<16).map { HitFiguresTests.hit(18, Double($0) + 0.02, .snare) }

    static func runs(_ hits: [Hit]) throws -> [(hit: Hit, value: Float)] {
        let map = DeepMap.Hits(hits)
        let runs = try #require(HitRuns(map) { _ in HitFiguresTests.bar / 4 })
        return zip(map.from(0, to: .infinity), runs.values).map { ($0, $1) }
    }

    @Test func aRollIsARunAndASteadyPartIsNoneHoweverFast() throws {
        let beat = HitFiguresTests.beat(0..<40)
        #expect(try Self.runs(beat).allSatisfy { $0.value < 0.01 })
        // Steady 16th hats, and steady 16th snares, which are the part's usual.
        for drum in [DeepMap.Hits.Drum.hat, .snare] {
            let steady = (0..<40).flatMap { bar in
                (0..<16).map { HitFiguresTests.hit(bar, Double($0) + 0.02, drum) }
            }
            #expect(try Self.runs(beat + steady).allSatisfy { $0.value < 0.05 }, "\(drum)")
        }
        let start = Self.roll[0].seconds
        let rolled = try Self.runs(beat + Self.roll).filter { $0.hit.drum == .snare }
        let inside = rolled.filter { $0.hit.seconds >= start && $0.hit.seconds < start + 1 }
        #expect(inside.map(\.value).max()! > 0.9 && inside[0].value > 0.3, "\(inside)")
        #expect(rolled.filter { abs($0.hit.seconds - start) > 3 }.allSatisfy { $0.value < 0.05 })
        // A heavy hit alone, where the kick is all there is, is no run.
        let kicks = (0..<40).flatMap { bar in
            [0, 4, 8, 12].map { HitFiguresTests.hit(bar, $0, .kick) }
        }
        let lone = try Self.runs(kicks + [HitFiguresTests.hit(18, 6, .snare)])
        #expect(lone.allSatisfy { $0.value < 0.05 })
    }

    @Test func aRollIsAnsweredLargerFromItsFirstHitAndNotBefore() {
        // No bars to repeat, so what is answered larger is the roll and no surprise.
        let struck = HitFiguresTests.beat(0..<24) + Self.roll
        let map = DeepMap.Hits(struck)
        let off = HitFiguresTests.direct(struck, hits: map, loop: 0) { $0[.hitFigures] = 0 }
        let on = HitFiguresTests.direct(struck, hits: map, loop: 0)
        let start = Self.roll[0].seconds
        let same = off.prefix { $0.time < start }.map(\.direction)
        #expect(same == on.prefix(same.count).map(\.direction))
        func thrown(_ frames: [DirectorTests.Frame]) -> Float {
            frames.filter { $0.time >= start && $0.time < start + 1 }
                .reduce(0) { $0 + abs($1.direction.snareTwist) }
        }
        #expect(thrown(on) > 1.1 * thrown(off), "\(thrown(off)) \(thrown(on))")
    }
}
