import CoreGraphics
import Foundation
import Testing

@testable import Analysis
@testable import Choreography
@testable import VisualizerCorpus

/// Apple's Music Understanding (99v0c2, ADR 0274): its recorded results read back, compared
/// with a hand-built deep map, summed up in the report's section, drawn on the sheet, and one
/// run of the framework on a generated track on macOS 27.
struct MusicReadingTests {
    /// Results recorded on mbp2021 from a generated click track, trimmed by hand.
    static let fixture = CorpusPaths.fixtures.appendingPathComponent(
        "music-understanding.json", isDirectory: false)

    static func reading() throws -> MusicReading {
        try MusicReading.decode(Data(contentsOf: fixture))
    }

    static let facts = MusicReading.RunFacts(
        durationSeconds: 60, wallSeconds: 3, cpuSeconds: 1.5, system: "Version 27.2",
        machine: "MacBookPro18,2")

    /// A reading at 120 BPM over 60 s, its bars every 2 s from `barStart`, its sections
    /// starting at `sections`, its vocals over `vocal`.
    static func reading(
        bpm: Double = 120, barStart: Double = 0, sections: [Double], vocal: [MusicReading.Span]
    ) -> MusicReading {
        let beat = 60 / bpm
        let beats = stride(from: barStart.truncatingRemainder(dividingBy: beat), to: 60, by: beat)
            .map { $0 }
        let starts = sections + [60]
        return MusicReading(
            beats: beats, bars: stride(from: barStart, to: 60, by: 4 * beat).map { $0 },
            beatsPerMinute: bpm,
            sections: zip(starts, starts.dropFirst()).map { MusicReading.Span(start: $0, end: $1) },
            segments: [], phrases: [], keys: [], pace: [],
            instruments: [
                MusicReading.Instrument(name: MusicReading.vocal, ranges: vocal, activity: []),
                MusicReading.Instrument(
                    name: MusicReading.drum, ranges: [.init(start: 0, end: 30)], activity: []),
            ], integratedLUFS: -9)
    }

    /// The deep map's: 120 BPM, bars of four from 0 s, sections at 0, 20 and 40 s.
    static var map: SongMap {
        let sections = [0.0, 20, 40].map {
            SongSection(
                startSeconds: $0, endSeconds: $0 + 20, kind: .main, intensity: 0.5, rise: 0.5)
        }
        return DirectorSurveyTests.map(
            duration: 60, [(0, .main, 0.5)],
            deep: DirectorSurveyTests.deep([], sections: sections))
    }

    /// The kinds table says whether the map's top kind is among the manifest's expected
    /// kinds, and counts the tracks where it is. Fails if `kinds` reads `contains` the wrong
    /// way round (`!contains`).
    @Test func theKindsTableSaysWhetherTheReadingIsAmongTheExpected() throws {
        var comparison = MusicComparison.make(
            id: "t", reading: Self.reading(sections: [0], vocal: []), facts: Self.facts,
            map: Self.map, marks: [], sounds: nil)
        let top = try #require(comparison.reading?.top)
        comparison.expectedReading = [top]
        var other = comparison
        other.expectedReading = TrackReading.Kind.allCases.filter { $0 != top }
        let table = MusicReport.kinds([comparison, other])
        #expect(
            table.contains(
                MusicReport.line(["t", top.rawValue, comparison.reading!.summary, "yes"])))
        #expect(table.contains("Top kind among the expected on 1 of 2 tracks"))
    }

    /// The same grid at the same phase: every beat hit, every bar on our downbeat; a boundary
    /// a bar off is a hit, three bars off isn't; marks count against each source.
    @Test func theSameGridAgreesAndBoundariesHitWithinABar() {
        let comparison = MusicComparison.make(
            id: "t", reading: Self.reading(sections: [0, 21.5, 46], vocal: []), facts: Self.facts,
            map: Self.map, marks: [20.5, 46.5, 10], sounds: nil)
        #expect(comparison.deepBPM == 120)
        #expect(comparison.ratio == 1)
        #expect(comparison.beatHits == 1)
        #expect(comparison.barRatio == 1)
        #expect(comparison.barsOnBeat == 1)
        #expect(comparison.downbeatAgreement == 1)
        #expect(comparison.commonOffset == 0)
        #expect(comparison.barSeconds == 2)
        #expect(comparison.theirBoundaries == [21.5, 46])
        #expect(comparison.ourBoundaries == [20, 40])
        #expect(comparison.theirsHit == 1)
        #expect(comparison.oursHit == 1)
        #expect(comparison.marksNearTheirs == 2)
        #expect(comparison.marksNearOurs == 1)
        #expect(comparison.beatOffset == 0)
        #expect(abs((comparison.beatChance ?? 0) - 0.28) < 1e-9)
        #expect(comparison.downbeatChance == 0.25)
        #expect(abs(comparison.chanceNearTheirs - 8.0 / 60) < 1e-9)
        #expect(MusicComparison.coverage([1, 2], within: 2, duration: 10) == 0.4)
        #expect(comparison.instrumentShares[MusicReading.drum] == 0.5)
    }

    /// Double the tempo still hits every beat; bars started on our third beat are on a beat,
    /// none on the downbeat, offset 2.
    @Test func doubleTimeAndAShiftedDownbeatAreNamed() {
        let double = MusicComparison.make(
            id: "t", reading: Self.reading(bpm: 240, sections: [0], vocal: []),
            facts: Self.facts, map: Self.map, marks: [], sounds: nil)
        #expect(double.ratio.flatMap(MusicComparison.ratioName) == "2")
        #expect(double.beatHits == 1)
        #expect(abs((double.beatChance ?? 0) - 0.56) < 1e-9)
        let shifted = MusicComparison.make(
            id: "t", reading: Self.reading(barStart: 1, sections: [0], vocal: []),
            facts: Self.facts, map: Self.map, marks: [], sounds: nil)
        #expect(shifted.barsOnBeat == 1)
        #expect(shifted.downbeatAgreement == 0)
        #expect(shifted.commonOffset == 2)
        #expect(MusicComparison.ratioName(1.3) == nil)
        #expect(MusicComparison.ratioName(0.67) == "2/3")
    }

    /// Of the seconds `SoundAnalysis` hears a voice in, the share inside a vocal range, and of
    /// those inside one, the share it hears a voice in.
    @Test func theVoiceIsComparedSecondBySecond() throws {
        let windows = SoundScoresTests.windows(11) { start, label in
            label == "singing" && start < 4 ? 0.9 : 0
        }
        let sounds = try SoundScores.make(
            windows, durationSeconds: 10, labels: SoundScoresTests.labels,
            windowSeconds: 3, hopSeconds: 1)
        // Window n is centered on second n + 1, so seconds 0 to 4 hear the voice.
        let (share, called, heard) = MusicComparison.voice(
            sounds, vocal: [MusicReading.Span(start: 2, end: 8)])
        #expect(share == 0.5)
        #expect(called == 3.0 / 5)
        #expect(heard == 3.0 / 6)
        #expect(MusicComparison.voice(sounds, vocal: []).2 == nil)
    }

    /// Beats at 120 BPM on the deep grid's for 40 beats, then 60 half a beat later, then 10 at
    /// another tempo: two spans and a short one dropped.
    static var candidateReading: MusicReading {
        var reading = Self.reading(sections: [0], vocal: [])
        reading.beats =
            (0..<40).map { Double($0) * 0.5 } + (40..<100).map { Double($0) * 0.5 + 0.25 }
            + (0..<10).map { 50.5 + Double($0) * 0.4 }
        return reading
    }

    /// `map` without a grid, at `calm`, its one tempo span at `bpm`.
    static func gridless(calm: Float, bpm: Double) -> SongMap {
        var map = Self.map
        map.beats = nil
        map.deep?.bars = nil
        map.deep?.tempoSpans = [
            DeepMap.TempoSpan(startSeconds: 0, endSeconds: 60, bpm: bpm, confidence: 0.5)
        ]
        map.character.calm = calm
        return map
    }

    /// The candidate's spans, steadiness and confidence: a tempo span at half its tempo
    /// agrees and passes; another tempo, or calm, fails. On a deep grid the second span is
    /// counted half a beat off, which the gate passes; the report says so. With low peaks on
    /// the first span's beats the phase check keeps that one only (ADR 0301), and the report's
    /// kept column says 1 of 2. Fails if `kept` counts the spans that pass the gate, not
    /// those `BeatSpans.make` keeps.
    @Test func theCandidateGridIsMeasured() {
        let reading = Self.candidateReading
        let candidate = BeatCandidate.make(reading: reading, map: Self.gridless(calm: 0.1, bpm: 60))
        #expect(candidate.spans.map(\.count) == [40, 60])
        #expect(abs(candidate.spans[1].firstSeconds - 20.25) < 1e-9)
        #expect(abs(candidate.spans[1].beatSeconds - 0.5) < 1e-9)
        #expect(candidate.steadiness == 100.0 / 110)
        #expect(candidate.agreement == 1)
        #expect(candidate.confidence == 100.0 / 110)
        #expect(candidate.passes && !candidate.hasGrid && candidate.onBeat == nil)
        let other = BeatCandidate.make(reading: reading, map: Self.gridless(calm: 0.1, bpm: 90))
        #expect(other.agreement == 0 && !other.passes)
        let calm = BeatCandidate.make(reading: reading, map: Self.gridless(calm: 0.5, bpm: 60))
        #expect(calm.confidence == 0)
        var gridded = Self.map
        gridded.character.calm = 0.1
        gridded.deep?.tempoSpans = Self.gridless(calm: 0.1, bpm: 120).deep!.tempoSpans
        let deep = gridded.deep
        gridded = SongMap(
            durationSeconds: gridded.durationSeconds,
            frames: (0..<gridded.frameCount).map(gridded.frame), beats: gridded.beats,
            sections: gridded.sections, character: gridded.character,
            lowPeaks: (0..<100).map { Double($0) * 0.5 })
        gridded.deep = deep
        let checked = BeatCandidate.make(reading: reading, map: gridded)
        #expect(checked.passes && checked.hasGrid)
        #expect(checked.kept == 1)
        #expect(checked.onBeat == 0.4)
        #expect(checked.halfBeatOff == 0.6)
        let section = MusicReport.candidates([
            MusicComparison.make(
                id: "01-a", reading: reading, facts: Self.facts, map: gridded, marks: [],
                sounds: nil),
            MusicComparison.make(
                id: "02-b", reading: reading, facts: Self.facts,
                map: Self.gridless(calm: 0.1, bpm: 60), marks: [], sounds: nil),
        ])
        #expect(
            section.contains(
                "| 02-b | 0.10 | 120.0 | 2 | 120–120 | 91% | 100% | 0.91 | yes | – | – | – |"),
            "\(section)")
        #expect(section.contains("| 40% | 60% | 1 of 2 |"), "\(section)")
        #expect(section.contains("keeps every span on –, some on 01-a, none on –."), "\(section)")
        #expect(section.contains("Without a deep grid, 1 of 1 pass: 02-b."), "\(section)")
        #expect(section.contains("half a beat off on: 01-a."), "\(section)")
    }

    /// The section replaces only itself: what comes before it, and a section after it, stay.
    @Test func theReportsSectionReplacesOnlyItself() {
        let section = MusicReport.section(
            [
                MusicComparison.make(
                    id: "01-a", reading: Self.reading(sections: [0, 20], vocal: []),
                    facts: Self.facts, map: Self.map, marks: [], sounds: nil)
            ], missing: ["02-b"], commit: "abc")
        #expect(section.hasPrefix(MusicReport.heading))
        #expect(
            section.contains("| 01-a | 138.0 | 120.0 | 120.0 | 1 | 100% | 28% |"), "\(section)")
        // Their one boundary hits, against 8 s of 60 near ours; ours, 2 times 4 s of 60.
        #expect(section.contains("| 1 (0.1) | 1 (0.1) |"), "\(section)")
        #expect(section.contains("No results for: 02-b."))
        let sounds = "# Report\n\n## SoundAnalysis\n\n### by hand\n\nkept\n"
        let merged = MusicReport.merge(section, into: sounds)
        #expect(merged.hasPrefix(sounds + "\n" + MusicReport.heading))
        #expect(MusicReport.extract(from: merged) == section)
        let again = MusicReport.merge(
            "\(MusicReport.heading)\n\nnew\n", into: merged + "\n## After\n\nstays\n")
        #expect(again == sounds + "\n\(MusicReport.heading)\n\nnew\n\n## After\n\nstays\n")
        #expect(MusicReport.extract(from: sounds) == nil)
    }

    /// The recorded JSON reads as seconds: a 120 BPM grid from 9 ms, a range for bass and drum
    /// but none for the vocal, an A minor key; the summary says so.
    @Test func theRecordedResultsRead() throws {
        let reading = try Self.reading()
        #expect(reading.beats.count == 6)
        #expect(abs(reading.beats[0] - 410.0 / 44_100) < 1e-9)
        #expect(abs(reading.bars[1] - 88_191.0 / 44_100) < 1e-9)
        #expect(abs((reading.beatsPerMinute ?? 0) - 120.14) < 0.01)
        #expect(reading.gridBPM(leastBeats: 16) == nil)
        #expect(abs((reading.medianBarSeconds ?? 0) - 2) < 0.01)
        #expect(reading.sections.count == 1)
        #expect(abs(reading.sections[0].end - 8) < 0.01)
        #expect(reading.keys.map(\.name) == ["a minor"])
        #expect(reading.pace.map(\.value) == [30.02])
        #expect(reading.instruments.map(\.name) == MusicReading.instrumentOrder)
        #expect(reading.instrument(MusicReading.vocal)?.ranges == [])
        #expect(reading.instrument(MusicReading.drum)?.activity.count == 3)
        let shares = reading.instrumentShares(durationSeconds: 8)
        #expect(shares[MusicReading.bass] == 1)
        #expect(abs((shares[MusicReading.drum] ?? 0) - 0.95) < 1e-9)
        let summary = reading.summary(Self.facts)
        #expect(summary.contains("tempo 120.14 BPM, 6 beats, 3 bars"), "\(summary)")
        #expect(summary.contains("keys: 0:00.0 a minor"), "\(summary)")
    }

    /// An analysis it gave no result for is named, its values empty; a time that isn't valid
    /// fails the read.
    @Test func aMissingResultIsNamedAndABadTimeFails() throws {
        #expect(try Self.reading().missing.isEmpty)
        var json = try #require(
            JSONSerialization.jsonObject(with: Data(contentsOf: Self.fixture)) as? [String: Any])
        json["key"] = nil
        json["rhythm"] = nil
        let reading = try MusicReading.decode(JSONSerialization.data(withJSONObject: json))
        #expect(reading.missing == ["rhythm", "key"])
        #expect(reading.keys.isEmpty && reading.beats.isEmpty)
        #expect(reading.summary(Self.facts).contains("no result for: rhythm, key"))
        // Silence's loudness, stored as a string.
        let silent = try String(contentsOf: Self.fixture, encoding: .utf8).replacingOccurrences(
            of: "\"value\": -19.387457", with: "\"value\": \"-inf\"")
        #expect(try MusicReading.decode(Data(silent.utf8)).integratedLUFS == -.infinity)
        var text = try String(contentsOf: Self.fixture, encoding: .utf8)
        text = text.replacingOccurrences(of: "\"flags\": 1", with: "\"flags\": 0")
        #expect(throws: CorpusError.self) { try MusicReading.decode(Data(text.utf8)) }
    }

    /// The instruments' lanes: drums in the top lane where its activity is high, nothing where
    /// it is 0 or in the lanes of instruments it doesn't name. The label is drawn at the left.
    @Test func theSheetDrawsTheInstrumentsInLanes() throws {
        let reading = MusicReading(
            beats: [], bars: [], beatsPerMinute: nil, sections: [], segments: [], phrases: [],
            keys: [], pace: [],
            instruments: [
                MusicReading.Instrument(
                    name: MusicReading.drum, ranges: [],
                    activity: [.init(seconds: 0, value: 1), .init(seconds: 4, value: 0)])
            ], integratedLUFS: -9)
        let context = try StillImage.context(width: 80, height: 30)
        var canvas = ReadingCanvas(
            context: context, imageHeight: 30, left: 0, plotWidth: 80, start: 0, end: 8)
        canvas.height = 30
        ReadingRow.instrumentLanes(canvas, reading)
        let image = try #require(context.makeImage())
        let pixels = try #require(image.dataProvider?.data as Data?)
        func pixel(x: Int, y: Int) -> [UInt8] {
            Array(pixels[(y * image.bytesPerRow + x * 4)..<(y * image.bytesPerRow + x * 4 + 3)])
        }
        #expect(pixel(x: 30, y: 4) != [0, 0, 0])
        #expect(pixel(x: 60, y: 4) == [0, 0, 0])
        #expect(pixel(x: 70, y: 25) == [0, 0, 0])
    }
}

/// The framework's timed run, in a suite whose name ends in `Alone`: scripts/test runs it after
/// every other test of the run has ended, so the 5 s bound measures the framework and not the
/// tests beside it (ADR 0376).
struct MusicTimingAlone {
    static var hasMusicUnderstanding: Bool {
        if #available(macOS 27, *) { return true }
        return false
    }

    /// The framework runs on 8 s of a generated track in a temporary folder, under 5 s, and
    /// its JSON reads back. No real music is read.
    @Test(.enabled(if: hasMusicUnderstanding)) func theFrameworkRunsOnAGeneratedTrack()
        async throws
    {
        #if canImport(MusicUnderstanding)
            guard #available(macOS 27, *) else { return }
            let folder = try GeneratedTrack.folder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let file = try GeneratedTrack.make(rateHz: 44_100, seconds: 8, in: folder)
            // The first run on a Mac compiles the models, about 12 s, so only the second is
            // timed.
            for bound in [120.0, 5] {
                let started = Date()
                let run = try await MusicAnalyzer.run(file)
                #expect(Date().timeIntervalSince(started) < bound)
                #expect(abs(run.facts.durationSeconds - 8) < 0.01)
                let reading = try MusicReading.decode(run.json)
                #expect(reading.beats.allSatisfy { (0...8).contains($0) })
                #expect(
                    reading.instruments.map(\.name).starts(with: MusicReading.instrumentOrder))
            }
        #endif
    }
}
