import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// Turns inside a section (`SectionTurns`) and Turn Answer (`TurnAnswer`, ADR 0472), on
/// generated layers and maps at 138 BPM.
@Suite(.largeStack) struct SectionTurnsTests {
    static let bar = 4 * SongPlanTests.beat

    /// The drums at 0.7, out to 0.15 for 13 s from 21 s: Gravitational Arch's 287 to 300 s.
    static let dropOut = LayerReturnTests.layer { (21..<34).contains($0) ? 0.15 : 0.7 }

    /// A map of one main part of 60 s at 0.9 with `drums`.
    static func map(_ drums: SoundLayers.Layer) -> SongMap {
        LayerReturnTests.map(intensity: 0.9, drums: drums)
    }

    /// The 13 s without drums inside one main part is one thin-out on the bar it starts and
    /// one fill-in on the bar it ends; the thin-out lasts to the fill-in. The plan answers the
    /// thin-out and leaves the fill-in to the layer return found there (ADR 0458).
    @Test func aDropOutAndBackIsOneThinOutAndOneFillIn() throws {
        let turns = SectionTurns.turns(in: Self.map(Self.dropOut))
        #expect(turns.count == 2, "\(turns)")
        let thin = try #require(turns.first)
        let fill = try #require(turns.last)
        #expect(thin.way == .thinsOut && thin.part == .drums && thin.size == 1)
        #expect(abs(thin.seconds - 12 * Self.bar) < 1e-6, "\(thin)")
        #expect(fill.way == .fillsIn && abs(fill.seconds - 20 * Self.bar) < 1e-6, "\(fill)")
        #expect(abs(thin.length - 8 * Self.bar) < 1e-6)
        let plan = SongPlan(map: Self.map(Self.dropOut), families: [], phraseBeats: 32)
        #expect(plan.turns == [thin], "\(plan.turns)")
    }

    /// A steady part, or one whose drums wobble by 0.2 a second, has no turn.
    @Test func aSteadyPartHasNone() {
        #expect(SectionTurns.turns(in: Self.map(LayerReturnTests.layer { _ in 0.7 })).isEmpty)
        let wobble = LayerReturnTests.layer { $0 % 2 == 0 ? 0.6 : 0.8 }
        #expect(SectionTurns.turns(in: Self.map(wobble)).isEmpty)
    }

    /// Where the map placed a breakdown on the same drop-out, the sections answer it: no turn.
    @Test func aBoundaryIsNotCountedTwice() {
        var map = SongPlanTests.map(
            duration: LayerReturnTests.duration,
            [
                SongPlanTests.Part(start: 0, kind: .main, intensity: 0.9),
                SongPlanTests.Part(start: 12 * Self.bar, kind: .breakdown, intensity: 0.1),
                SongPlanTests.Part(start: 20 * Self.bar, kind: .main, intensity: 0.9),
            ])
        map.layers = SoundLayers(drums: Self.dropOut)
        #expect(SectionTurns.turns(in: map).isEmpty)
    }

    /// A bar whose surprise stands well over its part's, at a steady level, fills in.
    @Test func aSurprisingBarIsATurn() throws {
        var map = SongFollowerTests.deepened(Self.map(LayerReturnTests.layer { _ in 0.7 }))
        let units = (0..<30).map { Double($0) * Self.bar }
        map.deep?.units = units
        map.deep?.surprise = Data(units.indices.map { $0 == 15 ? 200 : 40 })
        let turns = SectionTurns.turns(in: map)
        let turn = try #require(turns.first)
        #expect(turns.count == 1 && turn.part == .surprise && turn.way == .fillsIn)
        #expect(abs(turn.seconds - 15 * Self.bar) < 1e-6 && turn.size > 0.9)
    }

    /// The drums from 0.45 to 0.7 at bar 16, under a layer return's rise: a fill-in the plan
    /// answers. Raised, the director's swell rises on its bar and not before; at 0 it doesn't.
    @Test func aFillInSwellsOnItsBar() throws {
        let map = Self.map(LayerReturnTests.layer { $0 < 28 ? 0.45 : 0.7 })
        let plan = SongPlan(map: map, families: [], phraseBeats: 32)
        let fill = try #require(plan.turns.first)
        #expect(plan.turns.count == 1 && fill.way == .fillsIn, "\(plan.turns)")
        #expect(abs(fill.seconds - 16 * Self.bar) < 1e-6)
        func aims(_ lever: Double) -> (before: Float, after: Float) {
            var base = TuningValues()
            base[.turnAnswer] = lever
            // The answers' budget (ADR 0482) would hold this answer back in a quiet part.
            base[.answerBudget] = 0
            var director = Director(seed: 3)
            director.useMap(map)
            var before: Float = 0
            for index in 0..<Int((fill.seconds + 0.1) * 60) {
                let time = Double(index) / 60
                _ = director.step(
                    features: DirectorTests.hard(time), occupancy: nil, dt: 1.0 / 60, base: base,
                    position: time)
                if time < fill.seconds - 0.05 { before = max(before, director.swellAim) }
            }
            return (before, director.swellAim)
        }
        let raised = aims(1)
        #expect(raised.before == 0 && raised.after > 0.2, "\(raised)")
        #expect(aims(0) == (0, 0))
    }

    /// Raised, the drop-out loosens and dims the body over its length; at 0 nothing moves.
    @Test func aThinOutDimsTheBodyOverItsLength() {
        func frames(_ lever: Double) -> [DirectorTests.Frame] {
            var base = TuningValues()
            base[.turnAnswer] = lever
            base[.answerBudget] = 0
            return DirectorTests.run(
                seconds: 40, base: base, director: Director(seed: 3), map: Self.map(Self.dropOut),
                source: DirectorTests.hard)
        }
        let (raised, off) = (frames(1), frames(0))
        let inside = Int(30 * DirectorTests.fps)
        #expect(raised[inside].direction.value(of: .turnAnswer)! > 0.9)
        #expect(raised[inside].direction.light < off[inside].direction.light)
        #expect(off.allSatisfy { $0.direction.value(of: .turnAnswer) == 0 })
        let early = Int(15 * DirectorTests.fps)
        #expect(raised[early].direction == off[early].direction)
    }
}
