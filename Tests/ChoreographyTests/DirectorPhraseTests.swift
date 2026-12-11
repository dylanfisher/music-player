import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// The director's phrases on the deep map's bars (99v-a), on hand-built maps of
/// `SongPlanTests`: where the bars are sure, its phrase is the map's 8 bars; where they aren't,
/// its own count of 16 beats.
@Suite struct DirectorPhraseTests {
    static let beat = SongPlanTests.beat

    /// A deep map whose bars are on `grid` from its `firstDownbeat`, its phrases from bar
    /// `phraseFirstBar`, at the downbeat's confidence `downbeat`, with `moments`, over
    /// `sections`, each its own letter.
    static func deep(
        grid: BeatGrid, firstDownbeat: Int = 0, phraseFirstBar: Int, downbeat: Float,
        moments: [DeepMap.Moment] = [], sections: [SongSection]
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
                    letter: $0, prime: false, letterConfidence: 0.7, rhythm: .fourOnTheFloor,
                    swing: 0, rhythmConfidence: 0.5, fakeDrop: nil)
            }, refrain: nil, refrainConfidence: 0, pulses: [], reverbSeconds: 0,
            reverbConfidence: 0, grain: 0, grainConfidence: 0, moments: moments,
            loudnessRangeDB: 0, arc: .other, arcConfidence: 0, peakSeconds: 0, units: [],
            surprise: Data(), head: edge, tail: edge)
    }

    /// `SongPlanTests`' map of hard music, one main part of `duration` seconds at 138 BPM,
    /// with `deep` made from its grid and sections.
    static func map(duration: Double, deep: (SongMap) -> DeepMap?) -> SongMap {
        var map = SongPlanTests.map(
            duration: duration, [SongPlanTests.Part(start: 0, kind: .main, intensity: 0.9)])
        map.deep = deep(map)
        return map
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
}
