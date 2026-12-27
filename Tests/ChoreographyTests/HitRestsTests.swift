import Testing

@testable import Analysis
@testable import Choreography

/// The rest before a heavy hit (ADR 0637), on the bars of `HitFiguresTests`.
@Suite(.largeStack) struct HitRestsTests {
    typealias Hit = DeepMap.Hits.Hit

    static func rests(_ hits: [Hit]) throws -> HitRests {
        try #require(HitRests(DeepMap.Hits(hits)) { _ in HitFiguresTests.bar / 4 })
    }

    /// The beat with bar 18 emptied but for a hit of `strength` on its last beat.
    static func lone(_ strength: Float) -> [Hit] {
        HitFiguresTests.beat(0..<18) + [HitFiguresTests.hit(18, 12, .snare, strength)]
            + HitFiguresTests.beat(19..<40)
    }

    @Test func aLoneHeavyHitGetsARestByItsWeightAndASteadyBeatNone() throws {
        let fourOnTheFloor = (0..<40).flatMap { bar in
            [0, 4, 8, 12].map { HitFiguresTests.hit(bar, $0, .kick) }
        }
        #expect(try Self.rests(fourOnTheFloor).rests.isEmpty)
        #expect(try Self.rests(HitFiguresTests.beat(0..<40)).rests.isEmpty)

        // As heavy as those round it: a heavier one would get more.
        let heavy = try Self.rests(Self.lone(0.8))
        let hit = HitFiguresTests.hit(18, 12, .snare).seconds
        #expect(heavy.rests.count == 1 && heavy.rests[0].depth > 0.4, "\(heavy.rests)")
        #expect(abs(heavy.rests[0].hit - hit) < 0.002)
        let light = try Self.rests(Self.lone(0.5)).rests.first?.depth ?? 0
        #expect(light < heavy.rests[0].depth, "\(light)")
        // Nothing until 0.4 s before it, deepest just before, and gone as it strikes.
        #expect(heavy.depth(at: hit - 0.45) == 0 && heavy.depth(at: heavy.rests[0].hit) == 0)
        #expect(heavy.depth(at: hit - 0.05) == heavy.rests[0].depth)
        #expect(HitRests(nil) { _ in 0.5 } == nil)
    }

    @Test func theFlockRestsBeforeTheHitAndNowhereElse() {
        let struck = Array(Self.lone(0.8).filter { $0.seconds < 42 })
        let map = DeepMap.Hits(struck)
        let hit = HitFiguresTests.hit(18, 12, .snare).seconds
        let off = HitFiguresTests.direct(struck, hits: map, seconds: 40) { $0[.hitRests] = 0 }
        let on = HitFiguresTests.direct(struck, hits: map, seconds: 40)
        let same = off.prefix { $0.time < hit - 0.45 }.map(\.direction)
        #expect(same == on.prefix(same.count).map(\.direction))
        let share =
            zip(on, off).filter { $0.0.time > hit - 0.1 && $0.0.time < hit - 0.02 }
            .map { $0.direction.swarm.noise / $1.direction.swarm.noise }.min() ?? 1
        #expect(share < 0.8, "\(share)")
        let after =
            zip(on, off).filter { $0.0.time > hit + 0.4 && $0.0.time < hit + 1 }
            .map { $0.direction.swarm.noise / $1.direction.swarm.noise }.min() ?? 0
        #expect(after > 0.98, "\(after)")
    }

    @Test func withNoHitsInTheMapNothingRests() {
        let struck = Array(Self.lone(0.8).filter { $0.seconds < 42 })
        let off = HitFiguresTests.direct(struck, hits: nil, seconds: 40) { $0[.hitRests] = 0 }
        let on = HitFiguresTests.direct(struck, hits: nil, seconds: 40)
        #expect(off.map(\.direction) == on.map(\.direction))
    }
}
