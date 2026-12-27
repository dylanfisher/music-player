import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// A lead coming in (`LeadEntrance`, ADR 0479's amendment), and entrances with no bars, on
/// generated maps shaped as Plantasia's: a flat level, no beats, and a lead at 51 s.
@Suite(.largeStack) struct LeadEntranceTests {
    /// Two flat minutes with a lead in the seconds `leads`, and a flute's name with each from two
    /// seconds before; 71.75 BPM read but no beats, unless `grid`.
    static func map(leads: [Range<Int>] = [51..<58], grid: Bool = false) throws -> SongMap {
        let part = SongPlanTests.Part(start: 0, kind: .main, intensity: 0.4)
        var map = SongFollowerTests.deepened(
            SongPlanTests.map(duration: 120, [part], grid: grid, calm: 0.7))
        map.deep?.tempoSpans = [
            DeepMap.TempoSpan(startSeconds: 0, endSeconds: 24, bpm: 71.75, confidence: 0.46)
        ]
        map.deep?.lead = Course(
            values: [Float](repeating: 0.3, count: 120),
            heard: (0..<120).map { second in leads.contains { $0.contains(second) } },
            heldSeconds: 4, durationSeconds: 120)
        return try ScoreLeadsTests.named(map) { second in
            leads.contains { $0.lowerBound - 2 <= second && second < $0.upperBound }
                ? ["flute": 0.8, "music": 1] : ["music": 1]
        }
    }

    /// With no beats the lead comes in where the names first hear it, inside the course's own
    /// smoothing, nearly whole; one back 6 s later is too little news to answer.
    @Test func aLeadOverAFlatLevelComesInWhereItIsHeard() throws {
        let map = try Self.map(leads: [51..<58, 64..<70])
        #expect(SectionTurns.bars(of: map).isEmpty)
        let found = SongPlan(map: map, families: [], phraseBeats: 32).entrances
        #expect(found.map(\.family) == [.lead], "\(found)")
        let entrance = try #require(found.first)
        #expect(entrance.seconds == 49 && entrance.exit == 58 && entrance.size > 0.7)
    }

    /// The named instruments have entrances with no bars too, at the second they were read at,
    /// and a bar is the tempo's, or a fixed one with none.
    @Test func aMapWithNoBeatsHasEntrances() throws {
        let part = SongPlanTests.Part(start: 0, kind: .main, intensity: 0.8)
        let map = try ScoreLeadsTests.named(
            SongPlanTests.map(duration: 60, [part], grid: false)
        ) { (28..<46).contains($0) ? ["piano": 0.8, "music": 1] : ["music": 1] }
        let found = InstrumentEntrances.entrances(in: map)
        #expect(found.map(\.family) == [.keys] && found.first?.seconds == 28, "\(found)")
        #expect(InstrumentEntrances.barSeconds(of: map, bars: []) == InstrumentEntrances.looseBar)
        let tempo = InstrumentEntrances.barSeconds(of: try Self.map(), bars: [])
        #expect(abs(tempo - 240 / 71.75) < 1e-9)
    }

    /// With bars the lead comes in on the nearest one.
    @Test func withBarsALeadIsOnOne() throws {
        let map = try Self.map(grid: true)
        let found = InstrumentEntrances.entrances(in: map).filter { $0.family == .lead }
        let entrance = try #require(found.first)
        #expect(SectionTurns.bars(of: map).contains(entrance.seconds))
        #expect(abs(entrance.seconds - 49) <= InstrumentEntrancesTests.bar)
    }

    /// The light runs out and opens from the lead's second, in soft music with no throw; at
    /// Entrance Answer 0 the direction is that of the map whose names hear nothing new.
    @Test func theLightOpensWhereTheLeadComesIn() throws {
        func frames(_ lever: Double, _ map: SongMap) -> [Direction] {
            var base = TuningValues()
            base[.entranceAnswer] = lever
            return DirectorTests.run(
                seconds: 52, base: base, director: Director(seed: 3), map: map,
                source: DirectorTests.ambient
            ).map(\.direction)
        }
        let map = try Self.map()
        var bare = map
        bare.sounds = try ScoreLeadsTests.named(map) { _ in ["music": 1] }.sounds
        let (raised, off, none) = (frames(1, map), frames(0, map), frames(0, bare))
        let at = Int(49 * DirectorTests.fps)
        #expect(raised[..<(at - 1)].elementsEqual(off[..<(at - 1)]))
        #expect(
            raised[at + Int(DirectorTests.fps)].light > 1.4 * off[at + Int(DirectorTests.fps)].light
        )
        #expect(raised.contains { $0.flash.size > 0.7 } && !off.contains { $0.flash.size > 0.7 })
        #expect(raised[at...].allSatisfy { $0.release == 0 && $0.burst == 0 })
        #expect(off == none)
    }

    /// The lead's light leaves a color however lately the last was given.
    @Test func aLeadGivesAPigment() {
        var pigments = Pigments()
        var moment = Pigments.Moment(lever: 1, seed: 3, calm: 0.5)
        #expect(pigments.step(moment, dt: 1 / 60).give == nil)
        moment.opens = true
        #expect(pigments.step(moment, dt: 1 / 60).give == .flash)
    }
}
