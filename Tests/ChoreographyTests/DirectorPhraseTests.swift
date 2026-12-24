import Foundation
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography

/// The director's phrases on the deep map's bars (99v-a), on hand-built maps of
/// `SongPlanTests`: where the bars are sure, its phrase is the map's 8 bars; where they aren't,
/// its own count of 16 beats.
@Suite(.largeStack) struct DirectorPhraseTests {
    static let beat = SongPlanTests.beat

    /// A deep map whose bars are on `grid` from its `firstDownbeat`, its phrases from bar
    /// `phraseFirstBar`, at the downbeat's confidence `downbeat`, with `moments`, over
    /// `sections`, each its own letter or the one `letters` gives it, sure at `confidence`.
    static func deep(
        grid: BeatGrid, firstDownbeat: Int = 0, phraseFirstBar: Int, downbeat: Float,
        moments: [DeepMap.Moment] = [], sections: [SongSection], letters: [Int]? = nil,
        confidence: Float = 0.7
    ) -> DeepMap {
        let edge = DeepMap.Edge(level: 0, bands: Array(repeating: 0, count: 16), silent: false)
        return DeepMap(
            bars: DeepMap.Bars(
                grid: grid, beatsPerBar: 4, firstDownbeat: firstDownbeat, meterConfidence: 1,
                downbeatConfidence: downbeat, phraseBars: 16, phraseFirstBar: phraseFirstBar,
                phraseConfidence: 0.6, doubledByMids: 0, halfTimeFeel: 0),
            tempoSpans: [], keys: [], chordChangesPerBar: 0, chordConfidence: 0, chroma: Data(),
            dissonance: Data(), sections: sections,
            readings: sections.indices.map {
                DeepMap.SectionReading(
                    letter: letters?[$0] ?? $0, prime: false, letterConfidence: confidence,
                    rhythm: .fourOnTheFloor,
                    swing: 0, rhythmConfidence: 0.5, fakeDrop: nil)
            }, refrain: nil, refrainConfidence: 0, pulses: [], reverbSeconds: 0,
            reverbConfidence: 0, grain: 0, grainConfidence: 0, moments: moments,
            loudnessRangeDB: 0, arc: .other, arcConfidence: 0, peakSeconds: 0, units: [],
            surprise: Data(), head: edge, tail: edge)
    }

    /// `SongPlanTests`' map at 138 BPM in `parts`, one main part by default, of `duration`
    /// seconds and the character `calm`, with `deep` made from its grid and sections.
    static func map(
        duration: Double,
        _ parts: [SongPlanTests.Part] = [SongPlanTests.Part(start: 0, kind: .main, intensity: 0.9)],
        calm: Float = 0.1, deep: (SongMap) -> DeepMap?
    ) -> SongMap {
        var map = SongPlanTests.map(duration: duration, parts, calm: calm)
        map.deep = deep(map)
        return map
    }

    /// A director planning from `map`, stepped once at `seconds` with the hard music, its
    /// track's look picked.
    static func director(
        _ map: SongMap, seed: UInt32 = 1, at seconds: Double, base: TuningValues = TuningValues()
    ) -> Director {
        var director = Director()
        director.startTrack(nil, seed: seed)
        director.useMap(map)
        _ = director.step(
            features: DirectorTests.hard(seconds), occupancy: nil, dt: 0.05, base: base,
            position: seconds)
        return director
    }

    /// With no map, hard music's cuts hold the formation for three phrases under Praised
    /// Leanings and for two without them, and most of the cuts between change the palette or
    /// the camera (ADR 0502's amendment). Fails if either follows the old count.
    @Test func withNoMapTheFormationHoldsForThreePhrases() {
        /// The formations' changes and the cuts of one axis in 5 minutes.
        func changes(leaning: Bool) -> (formations: Int, cuts: Int) {
            var base = TuningValues().beforeSlowMingles
            base[.praisedLeanings] = leaning ? 1 : 0
            base[.mingleBars] = 0
            var director = Director(seed: 3)
            var (formations, cuts, count) = (0, 0, 0)
            for index in 0..<(300 * 20) {
                _ = director.step(
                    features: DirectorTests.hard(Double(index) / 20), occupancy: nil, dt: 0.05,
                    base: base)
                guard director.looks.changes != count else { continue }
                count = director.looks.changes
                if director.looks.lastReason == .section { formations += 1 }
                if director.looks.lastReason == .cut { cuts += 1 }
            }
            return (formations, cuts)
        }
        let (held, even) = (changes(leaning: true), changes(leaning: false))
        #expect(held.formations >= 5 && even.formations >= 8, "\(held), \(even)")
        #expect(Double(held.cuts) > 1.5 * Double(held.formations), "\(held)")
        #expect(Double(even.cuts) < 1.3 * Double(even.formations), "\(even)")

        let draws = (0..<800).map { Float($0) / 800 }
        func shares(leans: Bool) -> [Int] {
            let axes = draws.map { LookDirector.cutAxis($0, leans: leans) }
            return (0..<4).map { axis in axes.count { $0 == axis } }
        }
        #expect(shares(leans: false) == [200, 200, 200, 200])
        #expect(shares(leans: true) == [300, 300, 100, 100])
    }

    /// The seconds of each change of look for `reason` as `director` plays on from `from` to
    /// `to` at `fps`.
    static func changes(
        _ reason: LookDirector.Reason, _ director: inout Director, from: Double, to: Double,
        fps: Double = 20, base: TuningValues = TuningValues()
    ) -> [Double] {
        var times: [Double] = []
        var count = director.looks.changes
        for index in 1...Int((to - from) * fps) {
            let time = from + Double(index) / fps
            _ = director.step(
                features: DirectorTests.hard(time), occupancy: nil, dt: Float(1 / fps),
                base: base, position: time)
            if director.looks.changes != count, director.looks.lastReason == reason {
                times.append(time)
            }
            count = director.looks.changes
        }
        return times
    }

    /// The seconds of each phrase event, over `seconds` of the hard music at `fps`, planning
    /// from `map`.
    static func phraseEvents(_ map: SongMap, seconds: Double, fps: Double) -> [Double] {
        var director = Director()
        director.startTrack(nil, seed: 1)
        director.useMap(map)
        let base = TuningValues()
        var times: [Double] = []
        for index in 0..<Int(seconds * fps) {
            let time = Double(index) / fps
            let direction = director.step(
                features: DirectorTests.hard(time), occupancy: nil, dt: Float(1 / fps), base: base,
                position: time)
            if case .phrase = direction.event { times.append(time) }
        }
        return times
    }

    /// Phrases from the deep map's bar 3, every 8 bars, where its downbeat is sure; with a
    /// downbeat of 0.1 the director's own every 16 beats from the grid's first, as before.
    @Test func aSureMapsBarsPhraseTheDirector() {
        func bars(_ downbeat: Float) -> SongMap {
            Self.map(duration: 20) {
                Self.deep(
                    grid: $0.beats!, phraseFirstBar: 2, downbeat: downbeat, sections: $0.sections)
            }
        }
        let fps = 20.0
        let sure = Self.phraseEvents(bars(0.9), seconds: 19, fps: fps)
        let expected = [2, 10].map { Double($0 * 4) * Self.beat }
        #expect(sure.count == expected.count, "\(sure)")
        // Two frames: the grid is nudged toward the kicks, heard a frame late.
        for (heard, at) in zip(sure, expected) { #expect(abs(heard - at) <= 2 / fps, "\(sure)") }
        let unsure = Self.phraseEvents(bars(0.1), seconds: 19, fps: fps)
        #expect(unsure.count == 3, "\(unsure)")
        for (index, heard) in unsure.enumerated() {
            #expect(abs(heard - Double(16 * index) * Self.beat) <= 2 / fps, "\(unsure)")
        }
    }

    /// A free look three beats from its 60 s cap, with a sure phrase's downbeat half a beat
    /// before the cap, waits for the downbeat; with the downbeat unsure it changes two beats
    /// before the cap, on the clock's beat, as before.
    @Test func aFreeLookAtItsCapWaitsForTheSurePhrase() throws {
        func bars(_ downbeat: Float) -> SongMap {
            Self.map(duration: 20) {
                Self.deep(
                    grid: $0.beats!, phraseFirstBar: 2, downbeat: downbeat, sections: $0.sections)
            }
        }
        // The second phrase's downbeat, bar 11.
        let downbeat = 40 * Self.beat
        let from = downbeat - 2.5 * Self.beat
        for sure in [true, false] {
            let map = bars(sure ? 0.9 : 0.1)
            let seed = try #require(
                (1...40 as ClosedRange<UInt32>).first {
                    Formation.free.contains(
                        Self.director(map, seed: $0, at: from).looks.look.formation)
                })
            var director = Self.director(map, seed: seed, at: from)
            // The stretch three beats from its cap, the look long past its hold.
            director.looks.step(
                dt: FreeTime.longest - 3 * Float(Self.beat) - director.looks.band.freeStretch)
            director.sinceLook = 50
            let shares = Self.changes(.share, &director, from: from, to: from + 4 * Self.beat)
            let first = try #require(shares.first)
            if sure {
                #expect(abs(first - downbeat) <= 2 / 20, "\(shares)")
            } else {
                #expect(first < downbeat - Self.beat / 2, "\(shares)")
            }
        }
    }

    /// A free look at its cap held through its sure phrase's downbeat and the next one, as a
    /// change just made holds a look, changes once the hold lets go, on the clock's beat, a
    /// phrase past its cap: not at the third downbeat.
    /// On ambient music: a soft visit over on sharp music leaves the hold (ADR 0426).
    @Test func aFreeLookHeldOnItsDownbeatsWaitsAtMostAPhrase() throws {
        let map = Self.map(duration: 50) {
            Self.deep(grid: $0.beats!, phraseFirstBar: 2, downbeat: 0.9, sections: $0.sections)
        }
        let downbeat = 40 * Self.beat
        let from = downbeat - 2.5 * Self.beat
        let seed = try #require(
            (1...40 as ClosedRange<UInt32>).first {
                Formation.free.contains(Self.director(map, seed: $0, at: from).looks.look.formation)
            })
        var base = TuningValues()
        // The map is loud where the music here is ambient (ADR 0555).
        base[.fierceParts] = 0
        var director = Self.director(map, seed: seed, at: from)
        director.looks.step(
            dt: FreeTime.longest - 3 * Float(Self.beat) - director.looks.band.freeStretch)
        // Held until a beat past the next downbeat, beat 72; the hold lets go 9 beats later.
        let released = 73 * Self.beat
        var (first, count) = (Double?.none, director.looks.changes)
        for index in 1...Int((106 * Self.beat - from) * 20) {
            let time = from + Double(index) / 20
            if time < released { director.sinceLook = 0 }
            _ = director.step(
                features: DirectorTests.ambient(time), occupancy: nil, dt: 0.05,
                base: base, position: time)
            if first == nil, director.looks.changes != count, director.looks.lastReason == .share {
                first = time
            }
            count = director.looks.changes
        }
        let letGo = released + Double(Director.shapeFloorBeats) * Self.beat
        let at = try #require(first)
        #expect(at >= letGo - 2 / 20 && at <= letGo + Self.beat + 2 / 20, "\(at)")
    }

    /// Bars whose downbeat is sure but whose meter isn't, 0.4, are no bars to phrase on or
    /// take over by: the director counts its own 16 beats, and a drop after a breakdown bursts
    /// into a look that isn't a takeover.
    @Test func anUnsureMeterKeepsTheOldCountAndNoTakeover() throws {
        let phrased = Self.map(duration: 20) {
            var deep = Self.deep(
                grid: $0.beats!, phraseFirstBar: 2, downbeat: 0.9, sections: $0.sections)
            deep.bars?.meterConfidence = 0.4
            return deep
        }
        let events = Self.phraseEvents(phrased, seconds: 19, fps: 20)
        #expect(events.count == 3, "\(events)")
        for (index, heard) in events.enumerated() {
            #expect(abs(heard - Double(16 * index) * Self.beat) <= 2 / 20, "\(events)")
        }
        var dropped = DirectorDropTests.map(before: .breakdown)
        dropped.deep?.bars?.meterConfidence = 0.4
        let drop = try DirectorDropTests.drop(dropped)
        #expect(drop.formation != .takeover, "\(drop)")
    }

    /// On sure bars a section's look changes at the deep map's change of letter, the bar it
    /// falls in, 1.6 s before the map's section starts; on unsure bars at the section's start.
    @Test func aSectionsLookSnapsToTheDeepMapsLetter() throws {
        let start = 12.0
        let letter = 24 * Self.beat
        func bars(_ downbeat: Float) -> SongMap {
            Self.map(
                duration: 20,
                [
                    SongPlanTests.Part(start: 0, kind: .main, intensity: 0.9),
                    SongPlanTests.Part(start: start, kind: .main, intensity: 0.8),
                ]
            ) { map in
                var sections = map.sections
                sections[0].endSeconds = letter
                sections[1].startSeconds = letter
                return Self.deep(
                    grid: map.beats!, phraseFirstBar: 2, downbeat: downbeat, sections: sections)
            }
        }
        for sure in [true, false] {
            let map = bars(sure ? 0.9 : 0.1)
            var director = Self.director(map, at: 6)
            let looks = Self.changes(.section, &director, from: 6, to: 14)
            let first = try #require(looks.first)
            let at = sure ? letter : SongPlan.beatOnOrAfter(start, in: map.beat)
            #expect(abs(first - at) <= 2 / 20, "\(looks)")
        }
    }

    /// At 174 BPM, a section whose look the first part changed at its start changes it no
    /// more when the deep map, arriving half a second later, puts its change of letter
    /// 10 beats on, past the hold of the look just made.
    @Test func aSectionsLookChangesOnceWhenTheDeepMapArrivesInIt() throws {
        let fast = 60.0 / 174
        let start = 11.7
        let letter = 44 * fast
        var whole = Self.map(
            duration: 20,
            [
                SongPlanTests.Part(start: 0, kind: .main, intensity: 0.9),
                SongPlanTests.Part(start: start, kind: .main, intensity: 0.8),
            ]
        ) { _ in nil }
        let grid = BeatGrid(firstSeconds: 0, beatSeconds: fast, count: 58, confidence: 0.8)
        whole.beats = grid
        var sections = whole.sections
        sections[0].endSeconds = letter
        sections[1].startSeconds = letter
        whole.deep = Self.deep(grid: grid, phraseFirstBar: 2, downbeat: 0.9, sections: sections)
        var first = whole
        first.deep = nil
        var director = Self.director(first, at: 6)
        var looks = Self.changes(.section, &director, from: 6, to: start + 0.5)
        director.useMap(whole)
        looks += Self.changes(.section, &director, from: start + 0.5, to: 18)
        #expect(looks.count == 1, "\(looks)")
        let at = SongPlan.beatOnOrAfter(start, in: TrackBeat(grid: grid, spans: nil))
        #expect(abs(try #require(looks.first) - at) <= 2 / 20, "\(looks)")
    }

    /// A sure track started again, as the renderer's restart does, with its largest drop on
    /// beat 40, where a count of 16 beats and the phrase's 32 differ, plays as it did the first
    /// time, after the same track on unsure bars, up to the drop, whose size reads the
    /// character eased over the play before: its plan's beat count is the panel's phrase's,
    /// not the one the sure bars gave.
    @Test func aRestartedSureTrackPlaysAsItsFirstPlay() {
        let sure = DirectorDropTests.map(before: .breakdown, at: 40 * Self.beat)
        var unsure = sure
        unsure.deep?.bars?.downbeatConfidence = 0.1
        var director = Director()
        func play(_ map: SongMap) -> [String] {
            let written = director.log.written
            // A track's first look and phrase event avoid the ones before; each play starts
            // from none.
            (director.looks, director.lastPhrase) = (LookDirector(), nil)
            director.startTrack(nil, seed: 1)
            director.useMap(map)
            for index in 0..<Int(17 * 20) {
                let time = Double(index) / 20
                _ = director.step(
                    features: DirectorTests.hard(time), occupancy: nil, dt: 0.05,
                    base: TuningValues(), position: time)
            }
            return director.log.lines(after: written) ?? []
        }
        _ = play(unsure)
        let first = play(sure)
        let again = play(sure)
        let differs = zip(first, again).first { $0 != $1 }
        #expect(
            !first.isEmpty && again == first,
            "\(differs.map { "\($0)" } ?? "\(first.count) and \(again.count) lines")")
    }

    /// A calm look due to drift waits for the sure phrase's downbeat 4.4 s on; on unsure bars
    /// it drifts at once.
    @Test func aCalmDriftWaitsForTheSurePhrase() throws {
        let downbeat = 40 * Self.beat
        let from = downbeat - 10 * Self.beat
        for sure in [true, false] {
            let map = Self.map(
                duration: 20, [SongPlanTests.Part(start: 0, kind: .main, intensity: 0.3)],
                calm: 0.95
            ) {
                Self.deep(
                    grid: $0.beats!, phraseFirstBar: 2, downbeat: sure ? 0.9 : 0.1,
                    sections: $0.sections)
            }
            // Without the longer mingles (ADR 0495), whose length grows as the part eases to
            // the calm, so the fade read here is the one the drift waits for.
            var base = TuningValues()
            base[.mingleLength] = 0
            var director = Self.director(map, at: from - 3, base: base)
            // The character eases to the map's calm.
            _ = Self.changes(.drift, &director, from: from - 3, to: from, base: base)
            // A minute of one look puts the free flock's share out of its aim, so the drift
            // is due once the last change's fade and its margin have passed.
            director.looks.step(dt: 60)
            let fade = director.drift(beat: director.clock.beatSeconds, base: base).seconds
            director.sinceLook = fade + Director.driftMargin + 1
            let drifts = Self.changes(.drift, &director, from: from, to: downbeat + 0.2, base: base)
            let first = try #require(drifts.first)
            #expect(abs(first - (sure ? downbeat : from)) <= 2 / 20, "\(drifts)")
        }
    }
}
