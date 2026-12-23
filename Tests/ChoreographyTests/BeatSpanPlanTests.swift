import Foundation
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography

/// The director on a track whose map has beats a stretch at a time and no grid (ADR 0529), as it
/// is on one with a grid.
@Suite(.largeStack) struct BeatSpanPlanTests {
    static let beat = 0.5

    /// Spans of `counts` beats from `start`, each `beats` seconds a beat, straight after one
    /// another, with the bars of four a stretch of them has from its first beat.
    static func spans(
        from start: Double = 0, _ counts: [Int], beats: Double = beat, phraseFirstBar: Int = 0,
        downbeat: Float? = 0.9, firstDownbeat: Int = 0
    ) -> [BeatSpans.Span] {
        let bars = downbeat.map {
            BeatSpans.Bars(
                DeepMap.Bars(
                    grid: BeatGrid(firstSeconds: 0, beatSeconds: beats, count: 64, confidence: 1),
                    beatsPerBar: 4, firstDownbeat: firstDownbeat, meterConfidence: 1,
                    downbeatConfidence: $0, phraseBars: 16, phraseFirstBar: phraseFirstBar,
                    phraseConfidence: 0.6, doubledByMids: 0, halfTimeFeel: 0))
        }
        var into = 0
        return counts.map { count in
            defer { into += count }
            return BeatSpans.Span(
                firstSeconds: start + Double(into) * beats, beatSeconds: beats, count: count,
                confidence: 0.8, bars: bars?.starting(atBeat: into))
        }
    }

    /// `map` with its grid and bars given up for `spans`.
    static func spanned(_ map: SongMap, _ spans: [BeatSpans.Span]) -> SongMap {
        var map = map
        map.beats = nil
        map.deep?.bars = nil
        map.beatSpans = BeatSpans(spans: spans, confidence: 0.8)
        return map
    }

    /// The same track with a grid and its bars, and with the grid cut into spans that go on from
    /// one another: the same score and camera, and played through the same steps, the count
    /// at the same place in its phrase. Fails if a reader of the plan asks for the grid alone.
    @Test func aGridCutIntoSpansIsPlannedAsTheGridIs() {
        let gridded = DrumEntranceMusic(bpm: 120, away: 8, onSection: true).map
        let count = gridded.beats!.count
        let spanned = Self.spanned(gridded, Self.spans([37, 50, 9, count - 96]))
        var whole = SongPlan(map: gridded, families: [], phraseBeats: 16)
        var cut = SongPlan(map: spanned, families: [], phraseBeats: 16)
        #expect(whole.score == cut.score)
        #expect("\(whole.camera)" == "\(cut.camera)")
        #expect("\(whole.turns)\(whole.entering)" == "\(cut.turns)\(cut.entering)")
        var phrases = 0
        for index in 0..<Int(gridded.durationSeconds * 20) - 20 {
            let at = Double(index) / 20
            let step = whole.advance(to: at, dt: 0.05, leadBeats: 16)
            #expect("\(step)" == "\(cut.advance(to: at, dt: 0.05, leadBeats: 16))")
            if step.phrase { phrases += 1 }
            let (a, b) = (whole.beat(at: at)!, cut.beat(at: at)!)
            #expect(abs((a - b).remainder(dividingBy: 16)) < 1e-6, "\(at): \(a), \(b)")
            #expect(whole.phrases(at: at)?.index(at: at) == cut.phrases(at: at)?.index(at: at))
        }
        #expect(phrases >= 4)
    }

    /// 92 BPM to 40 s, silence, then 120 BPM from 45 s: a drop that opens on the second tempo is
    /// a drop, on its beat and at a phrase's start in the count; the count never goes back, and
    /// in the gap no beat plays and the director counts its own phrases.
    @Test func aDropAfterAChangeOfTempoStartsAPhrase() throws {
        let slow = 60.0 / 92
        var map = SongPlanTests.map(
            duration: 120,
            [
                .init(start: 0, kind: .main, intensity: 0.8),
                .init(start: 40, kind: .breakdown, intensity: 0.1),
                .init(start: 60.1, kind: .drop, intensity: 0.95, dropRank: 1),
            ], grid: false)
        map.beatSpans = BeatSpans(
            spans: Self.spans([30, 30], beats: slow, downbeat: nil)
                + Self.spans(from: 45.25, [60, 80], phraseFirstBar: 3), confidence: 0.8)
        let plan = SongPlan(map: map, families: [], phraseBeats: 16)
        let drop = try #require(plan.events.first)
        #expect(drop.isDrop && abs(drop.seconds - 60.25) < 1e-9, "\(plan.events)")
        #expect(try #require(plan.beat(at: 60.25)).truncatingRemainder(dividingBy: 16) == 0)
        #expect(plan.beat(at: 43) == nil && plan.phrases(at: 43) == nil)
        #expect(plan.phrases(at: 20) == nil && plan.phrases(at: 60)?.seconds == 16)
        let counts = stride(from: 0, to: 110, by: 0.05).compactMap(plan.beat(at:))
        #expect(zip(counts, counts.dropFirst()).allSatisfy { $0 <= $1 })
        // With no beat at all the same part swells (ADR 0414).
        map.beatSpans = nil
        #expect(SongPlan(map: map, families: [], phraseBeats: 16).events.allSatisfy { !$0.isDrop })
    }

    /// Played over spans that drift 1% a piece, the clock is locked all through and begins each
    /// beat once, and the drop bursts on its beat.
    @Test func theClockFollowsADrift() throws {
        var spans: [BeatSpans.Span] = []
        var at = 0.0
        for index in 0..<7 {
            let beat = 60.0 / 138 * (1 + 0.01 * Double(index % 4))
            spans += Self.spans(from: at, [38], beats: beat, downbeat: nil)
            at += 38 * beat
        }
        let map = Self.spanned(SongPlanTests.dropMap, spans)
        let run = SongPlanTests.run(seconds: 100, map: map, source: SongPlanTests.lull)
        #expect(run.locked.dropFirst(2).allSatisfy { $0 })
        let begun = zip(run.frames, run.frames.dropFirst()).filter { $0.beats != $1.beats }
        #expect(begun.allSatisfy { $1.beats == $0.beats + 1 })
        let drop = try #require(run.director.plan?.events.first)
        #expect(drop.isDrop && drop.seconds > 80 && drop.seconds < 80.6)
        let bursts = SongPlanTests.bursts(run)
        // The music comes back at 80 s, a tenth before the beat: what is heard fires a drop.
        #expect(bursts.count == 1 && bursts[0] >= 80 && bursts[0] <= drop.seconds, "\(bursts)")
        let burst = try #require(run.frames.first { $0.direction.burst > 0 })
        #expect(burst.beats % 16 == 0, "\(burst.beats)")
    }

    /// Past a partial map's cover the music's character is the map's for `sketchSeconds`, then
    /// measured live; the count goes on with no beat missed. Fails without the sketch: the
    /// traits leave the map's at the cover.
    @Test func aPartialMapsCharacterStandsPastItsCover() {
        // Calmer than the live measure of the hard music, so the two part.
        var map = SongPlanTests.map(
            duration: 40, [.init(start: 0, kind: .main, intensity: 0.5)], calm: 0.5)
        map.partial = true
        var director = Director()
        director.startTrack(nil, seed: 1)
        director.useMap(map)
        var calm: [Float] = []
        var beats: [Int] = []
        for index in 0..<(80 * 60) {
            let at = Double(index) / 60
            _ = director.step(
                features: DirectorTests.hard(at), occupancy: nil, dt: 1 / 60,
                base: TuningValues(), position: at)
            calm.append(director.character.calm)
            beats.append(director.clock.beats)
        }
        #expect(!director.wasPlanning)
        #expect(abs(calm[59 * 60] - calm[29 * 60]) < 0.01, "\(calm[29 * 60]), \(calm[59 * 60])")
        #expect(calm[79 * 60] < calm[59 * 60] - 0.02, "\(calm[59 * 60]), \(calm[79 * 60])")
        #expect(zip(beats, beats.dropFirst()).allSatisfy { $1 - $0 == 0 || $1 - $0 == 1 })
    }
}
