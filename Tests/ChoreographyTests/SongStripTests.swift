import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// The tuning panel's song strip laid out from a plan (ADR 0280), on the hand-built maps of
/// `SongPlanTests`, 120 s at 138 BPM in 480 points: 4 points a second.
@Suite struct SongStripTests {
    typealias Part = SongPlanTests.Part
    static let width = 480.0

    static func plan(_ map: SongMap) -> SongPlan {
        SongPlan(map: map, families: [], phraseBeats: 16)
    }

    static func layout(_ map: SongMap) -> SongStrip.Layout {
        SongStrip.layout(of: plan(map), width: width)
    }

    @Test func timeMapsAcrossTheWholeWidth() {
        let spans = Self.layout(SongPlanTests.dropMap).spans
        #expect(spans.map(\.from) == [0, 240, 320])
        #expect(spans.last?.to == Self.width)
        #expect(SongStrip.x(at: -5, duration: 120, width: Self.width) == 0)
        #expect(SongStrip.x(at: 125, duration: 120, width: Self.width) == Self.width)
    }

    @Test func eachDropAndArrivalHasAMarkerLabelledByItsRank() throws {
        let drops = Self.layout(
            SongPlanTests.map(
                duration: 120,
                [
                    Part(start: 0, kind: .main, intensity: 0.6),
                    Part(start: 30, kind: .build, intensity: 0.5),
                    Part(start: 50, kind: .drop, intensity: 0.8, dropRank: 2),
                    Part(start: 70, kind: .breakdown, intensity: 0.2),
                    Part(start: 90, kind: .drop, intensity: 0.95, dropRank: 1),
                ])
        ).markers
        #expect(drops.map(\.label) == ["D2", "D1"])
        #expect(drops.allSatisfy { $0.isDrop })
        #expect(abs(drops[0].x - 200) < 2 && abs(drops[1].x - 360) < 2, "\(drops.map(\.x))")
        // The build before the first drop, from its start at 30 s.
        let build = try #require(drops[0].build)
        #expect(abs(build.from - 120) < 2 && !build.isRest, "\(build)")
        let arrivals = Self.layout(
            SongPlanTests.map(
                duration: 120,
                [
                    Part(start: 0, kind: .intro, intensity: 0.2),
                    Part(start: 30, kind: .main, intensity: 0.7, arrivalRank: 2),
                    Part(start: 60, kind: .breakdown, intensity: 0.2),
                    Part(start: 80, kind: .main, intensity: 0.9, arrivalRank: 1),
                ], calm: 0.8)
        ).markers
        #expect(arrivals.map(\.label) == ["A2", "A1"])
        #expect(!arrivals.contains { $0.isDrop })
        // A fake is marked as one, apart from the drop it pulls back before.
        let faked = Self.layout(DirectorLeadInTests.fakeThenReal(fake: true)).markers
        #expect(faked.map(\.label) == ["F2", "D1"])
        #expect(faked.map(\.isFake) == [true, false] && !faked[0].takesOver)
    }

    @Test func phraseTicksOnlyWhereTheDeepMapsBarsAreSure() {
        func map(downbeat: Float) -> SongMap {
            DirectorPhraseTests.map(duration: 120) { map in
                DirectorPhraseTests.deep(
                    grid: map.beats!, phraseFirstBar: 0, downbeat: downbeat,
                    sections: map.sections)
            }
        }
        let sure = Self.layout(map(downbeat: 0.8))
        // 8 bars of 4 beats at 138 BPM, 13.9 s, from the first beat.
        #expect(sure.ticks.first == 0)
        #expect(sure.ticks.count == 9, "\(sure.ticks)")
        #expect(abs(sure.ticks[1] - 4 * 32 * SongPlanTests.beat) < 0.01)
        #expect(sure.note == nil)
        #expect(Self.layout(map(downbeat: 0.1)).ticks.isEmpty)
        let first = Self.layout(SongPlanTests.dropMap)
        #expect(first.ticks.isEmpty && first.note == SongStrip.noDeepMap)
    }

    @Test func aPlanWithNoEventsStillDrawsTheTrack() {
        var strip = SongStrip()
        _ = strip.show(
            Self.plan(
                SongPlanTests.map(duration: 120, [Part(start: 0, kind: .main, intensity: 0.5)])),
            width: Self.width)
        #expect(strip.layout.markers.isEmpty)
        #expect(strip.layout.spans.count == 1 && strip.layout.message == nil)
        #expect(strip.layout.curve.count == Int(Self.width / SongStrip.curveStep) + 1)
        #expect(strip.now(at: 10, leadBeats: 8) == SongStrip.Now(playhead: 40))
    }

    @Test func noPlanOrNoLengthGivesAnEmptyLayoutThatSaysSo() {
        let none = SongStrip.layout(of: nil, width: Self.width)
        #expect(none.spans.isEmpty && none.message == SongStrip.noPlan)
        let empty = Self.layout(
            SongPlanTests.map(
                duration: 0, [Part(start: 0, kind: .main, intensity: 0.5)], grid: false))
        #expect(empty.spans.isEmpty && empty.curve.isEmpty && empty.message == SongStrip.noLength)
        let narrow = SongStrip.layout(of: Self.plan(SongPlanTests.dropMap), width: 0)
        #expect(narrow.spans.isEmpty && narrow.curve.isEmpty)
        #expect(SongStrip().now(at: 10, leadBeats: 8) == SongStrip.Now())
    }

    @Test func theLeadWindowRunsTheLeadBeatsBeforeTheNextEvent() throws {
        var strip = SongStrip()
        _ = strip.show(Self.plan(SongPlanTests.dropMap), width: Self.width)
        let early = try #require(strip.now(at: 70, leadBeats: 8).lead)
        #expect(abs(early.to - 320) < 0.01)
        #expect(abs(early.from - 4 * (80 - 8 * SongPlanTests.beat)) < 0.01, "\(early)")
        #expect(!early.preparing)
        #expect(strip.now(at: 78, leadBeats: 8).lead?.preparing == true)
        let after = strip.now(at: 100, leadBeats: 8)
        #expect(after.lead == nil && after.playhead == 400)
    }

    @Test func onlyAReplacedPlanOrWidthLaysTheStripOutAgain() {
        var strip = SongStrip()
        let first = strip.show(Self.plan(SongPlanTests.dropMap), width: Self.width)
        // The same map's plan, made again as a restart makes it.
        let again = strip.show(Self.plan(SongPlanTests.dropMap), width: Self.width)
        #expect(first && !again)
        var deep = SongPlanTests.dropMap
        deep.deep = DirectorPhraseTests.deep(
            grid: deep.beats!, phraseFirstBar: 0, downbeat: 0.8, sections: deep.sections)
        let replaced = strip.show(Self.plan(deep), width: Self.width)
        #expect(replaced && !strip.layout.ticks.isEmpty)
        let resized = strip.resize(to: 300)
        #expect(resized && strip.layout.spans.last?.to == 300)
        let gone = strip.show(nil, width: 300)
        #expect(gone && strip.layout.message == SongStrip.noPlan)
    }
}
