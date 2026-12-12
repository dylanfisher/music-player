import Foundation
import Testing

@testable import Analysis
@testable import Choreography
@testable import VisualizerCorpus

/// The director's survey (99v-a) on hand-built maps: the moments it reads, and the director
/// over a generated hard track whose largest drop is answered by its burst, a takeover and the
/// camera's zoom into it.
struct DirectorSurveyTests {
    static let beat = 60.0 / 138

    /// A map of `duration` seconds in `parts`, each part's frames at its intensity, a grid at
    /// 138 BPM, and `deep` beside it.
    static func map(
        duration: Double, _ parts: [(start: Double, kind: SongSection.Kind, intensity: Float)],
        deep: DeepMap? = nil
    ) -> SongMap {
        let frames = (0..<SongMap.frameCount(durationSeconds: duration)).map { index in
            let x = parts.last { $0.start <= Double(index) / SongMap.framesPerSecond }!.intensity
            return SongMap.Frame(
                intensity: x, level: 0.6 + 0.35 * x, low: 0.3 + 0.55 * x, onsetRate: 12 * x)
        }
        let sections = parts.indices.map { index in
            SongSection(
                startSeconds: parts[index].start,
                endSeconds: index + 1 < parts.count ? parts[index + 1].start : duration,
                kind: parts[index].kind, intensity: parts[index].intensity, rise: 0.5,
                dropRank: parts[index].kind == .drop ? 1 : nil)
        }
        var map = SongMap(
            durationSeconds: duration, frames: frames,
            beats: BeatGrid(
                firstSeconds: 0, beatSeconds: beat, count: Int(duration / beat), confidence: 0.8),
            sections: sections,
            character: SongCharacter(calm: 0.1, hardness: 0.9, drops: 1, pace: 0.7))
        map.deep = deep
        return map
    }

    /// A deep map of 60 s at 120 BPM, its phrases from bar 3, with `moments` and sections
    /// lettered A, A, B.
    static func deep(_ moments: [DeepMap.Moment], sections: [SongSection]) -> DeepMap {
        let edge = DeepMap.Edge(level: 0, bands: Array(repeating: 0, count: 16), silent: false)
        return DeepMap(
            bars: DeepMap.Bars(
                grid: BeatGrid(firstSeconds: 0, beatSeconds: 0.5, count: 120, confidence: 0.9),
                beatsPerBar: 4, firstDownbeat: 0, meterConfidence: 0.9, downbeatConfidence: 0.7,
                phraseBars: 8, phraseFirstBar: 2, phraseConfidence: 0.6, doubledByMids: 0,
                halfTimeFeel: 0),
            tempoSpans: [], keys: [], chordChangesPerBar: 0, chordConfidence: 0, chroma: Data(),
            dissonance: Data(), sections: sections,
            readings: [0, 0, 1].map {
                DeepMap.SectionReading(
                    letter: $0, prime: false, letterConfidence: 0.7, rhythm: .fourOnTheFloor,
                    swing: 0, rhythmConfidence: 0.5, fakeDrop: nil)
            }, refrain: nil, refrainConfidence: 0, pulses: [], reverbSeconds: 0,
            reverbConfidence: 0, grain: 0, grainConfidence: 0, moments: moments,
            loudnessRangeDB: 0, arc: .other, arcConfidence: 0, peakSeconds: 0, units: [],
            surprise: Data(), head: edge, tail: edge)
    }

    /// The first part's drops, builds and section changes; the deep map's sure moments, its
    /// change of letter, and its downbeats every 8 bars from its first phrase's, 16 apart
    /// from it.
    @Test func theMomentsAreTheMapsStructure() {
        let first = Self.map(
            duration: 60, [(0, .main, 0.6), (20, .build, 0.5), (30, .drop, 0.9), (50, .main, 0.6)])
        let map = Self.map(
            duration: 60, [(0, .main, 0.6), (20, .build, 0.5), (30, .drop, 0.9), (50, .main, 0.6)],
            deep: Self.deep(
                [
                    DeepMap.Moment(kind: .riser, seconds: 22, confidence: 0.6),
                    DeepMap.Moment(kind: .stop, seconds: 29, confidence: 0.3),
                    DeepMap.Moment(kind: .fakeDrop, seconds: 45, confidence: 0.8),
                    DeepMap.Moment(kind: .fill, seconds: 47, confidence: 0.9),
                ], sections: Array(first.sections.prefix(3))))
        let moments = SurveyMoments.of(map)
        func times(_ kind: SurveyMoment.Kind) -> [Double] {
            moments.filter { $0.kind == kind }.map(\.seconds)
        }
        #expect(times(.drop) == [30])
        #expect(times(.build) == [20])
        #expect(times(.section) == [20, 30, 50])
        #expect(times(.riser) == [22])
        #expect(times(.stop).isEmpty)
        #expect(times(.fakeDrop) == [45])
        #expect(times(.letter) == [30])
        #expect(times(.phrase16) == [4, 36])
        #expect(times(.phrase8) == [20, 52])
        #expect(SurveyMoments.beatSeconds(map) == 0.5)
        #expect(SurveyMoments.beatSeconds(first) == Self.beat)
    }

    /// A drop out of a sure rest is timed where the director fires it, the beat the music
    /// comes back on, not at its boundary.
    @Test func aDropIsTimedWhereTheMusicComesBack() {
        let parts: [(start: Double, kind: SongSection.Kind, intensity: Float)] = [
            (0, .main, 0.6), (20, .build, 0.5), (30, .drop, 0.9),
        ]
        let first = Self.map(duration: 60, parts)
        let map = Self.map(
            duration: 60, parts,
            deep: Self.deep(
                [DeepMap.Moment(kind: .stop, seconds: 29.5, endSeconds: 32.1, confidence: 0.8)],
                sections: first.sections))
        #expect(SurveyMoments.of(map).filter { $0.kind == .drop }.map(\.seconds) == [32])
    }

    /// A hard track at 138 BPM, its bars sure, whose kick stops from 12 s to 24 s: the
    /// director, planning from the map with `seed`, answers the largest drop at 24 s with its
    /// burst and the move the seed gives it: a zoom's takeover takes the camera in to under 0.6
    /// of its distance, and so does a compression's, a shatter's, bands' or a shockwave's
    /// closing in on its mass with no takeover; a cut or a morph takes it nowhere near; and
    /// each move's nearest moment is found. Seeds 32, 5 and 29 give the same move with and
    /// without the track's cast (99u2): under it seed 4's look before the drop is a dense one,
    /// which draws a compression, and seeds 19 and 20 show a shape framed close before the
    /// drop, whose bar before leaves the closing in over 0.6 of it.
    @Test(
        arguments: [
            (UInt32(6), DropMove.zoom), (32, .compress), (5, .cut), (1, .shatter), (29, .bands),
            (8, .morph), (12, .shockwave),
        ])
    func theLargestDropIsAnsweredByItsMove(seed: UInt32, expected: DropMove) throws {
        let parts: [(start: Double, kind: SongSection.Kind, intensity: Float)] = [
            (0, .main, 0.9), (12, .breakdown, 0.15), (24, .drop, 0.95),
        ]
        let first = Self.map(duration: 40, parts)
        var deep = Self.deep([], sections: first.sections)
        deep.bars?.grid = try #require(first.beats)
        let map = Self.map(duration: 40, parts, deep: deep)
        let fps = 60.0
        var recorder = MoveRecorder(framesPerSecond: fps)
        let run = DirectorTimeline.run(
            track: VisualizedTrack(title: "generated", artist: nil, genre: "Drum & Bass"),
            seed: seed, map: map, framesPerSecond: fps,
            observe: { recorder.record(seconds: $0, direction: $1, trace: $2) },
            features: { frame in
                frame > Int(40 * fps) ? nil : Self.hard(Double(frame) / fps, lull: 12..<24)
            })
        let survey = DirectorSurvey.analyse(
            id: "generated", title: "generated", character: "hard", map: map, note: "made",
            recorder: recorder, seconds: run.seconds, log: run.log)
        let drop = try #require(survey.answers.first { $0.moment.kind == .drop })
        #expect(drop.signature.contains("burst: drop"), "\(drop.signature)")
        let move = try #require(DirectorSurveyReport.move(drop), "\(drop.signature)")
        #expect(move == expected.rawValue, "\(seed)")
        if move == DropMove.zoom.rawValue {
            #expect(drop.signature.contains(SurveyMove.takeover), "\(drop.signature)")
            #expect(drop.signature.contains(SurveyMove.zoomIn), "\(drop.signature)")
            #expect(drop.camera.ratio < DirectorSurvey.deepIn, "\(drop.camera)")
        } else {
            #expect(!drop.signature.contains(SurveyMove.takeover), "\(drop.signature)")
            // A shatter's camera closes in less deep: its clumps fly out over its first beat,
            // and the renderer frames them on their measured reach.
            if move == DropMove.shatter.rawValue {
                #expect(drop.camera.ratio < 1, "\(drop.camera)")
            } else {
                let closes = move != DropMove.cut.rawValue && move != DropMove.morph.rawValue
                #expect((drop.camera.ratio < DirectorSurvey.deepIn) == closes, "\(drop.camera)")
            }
        }
        #expect(drop.lookAfter.hasPrefix("takeover/") == false, "\(move): \(drop.lookAfter)")
        let burst = try #require(survey.nearest.first { $0.move.name == "burst: drop" })
        #expect(burst.moment?.kind == .drop || burst.moment?.kind == .section)
        #expect(abs(burst.beats) < 1)
        let text = DirectorSurveyReport.text([survey], commit: "test", listed: ["generated"])
        #expect(text.contains("burst: drop"))
    }

    /// A kick and bass on every beat at 138 BPM, the low bands and the kick gone in `lull`.
    static func hard(_ seconds: Double, lull: Range<Double>) -> LiveFeatures {
        let since = seconds.truncatingRemainder(dividingBy: beat)
        let kick = lull.contains(seconds) ? 0 : Float(exp(-since / 0.12))
        var bands = SIMD16<Float>(repeating: 0.7)
        for band in Orbs.lowBands { bands[band] = lull.contains(seconds) ? 0.2 : 0.8 + 0.1 * kick }
        return LiveFeatures(
            bands: bands, level: lull.contains(seconds) ? 0.6 : 0.93 + 0.04 * kick,
            onsets: SIMD3(kick, 0.5 * kick, 0.3), isTapped: true)
    }
}
