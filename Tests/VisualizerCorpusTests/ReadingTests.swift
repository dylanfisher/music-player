import Foundation
import ImageIO
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography
@testable import VisualizerCorpus

/// The reading sheet and the report against the owner's marks (ADR 0274), on generated audio.
@Suite(.largeStack) struct ReadingTests {
    static let framesPerSecond = 120.0

    /// At 44.1 and 48 kHz a sine lands in its row at its level, and a bass note spreads over
    /// the same rows: the window is the same length in seconds at both rates.
    @Test func theSpectrogramPutsASineInItsRowAtItsLevelAtEitherRate() throws {
        let folder = try GeneratedTrack.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        var spreads: [[Float]] = []
        for rateHz in [44_100, 48_000] {
            let file = try GeneratedTrack.sine(
                hz: 1000, amplitude: 0.5, seconds: 4, rateHz: rateHz, in: folder)
            let spectrogram = try ReadingSpectrogram.make(of: file)
            #expect(abs(spectrogram.durationSeconds - 4) < 0.01)
            #expect(spectrogram.columns == 200)
            let rows = (0..<ReadingSpectrogram.rows).map {
                spectrogram.level(column: 100, row: $0)
            }
            let loudest = rows.indices.max { rows[$0] < rows[$1] }!
            #expect(loudest == Int(ReadingSpectrogram.row(of: 1000)), "\(rateHz) Hz")
            // Half of full scale is 6 dB under it.
            #expect(abs(rows[loudest] + 6.02) < 0.5, "\(rows[loudest]) dB at \(rateHz) Hz")
            #expect(rows[Int(ReadingSpectrogram.row(of: 100))] < -80)
            let low = try GeneratedTrack.sine(
                hz: 80, amplitude: 0.5, seconds: 4, rateHz: rateHz, in: folder)
            let bass = try ReadingSpectrogram.make(of: low)
            spreads.append(
                (0..<ReadingSpectrogram.rows).map { bass.level(column: 100, row: $0) })
        }
        // The rows within 20 dB of the loudest: the main lobe's width, ±21.5 Hz to its nulls
        // for a 92.9 ms Hann window, so about ±15 Hz, 15 rows at 80 Hz; a window of 171 ms,
        // what 8,192 samples at 48 kHz are, would give about half as many.
        let widths = spreads.map { rows in rows.filter { $0 > rows.max()! - 20 }.count }
        #expect(widths.allSatisfy { (13...17).contains($0) }, "\(widths)")
        #expect(abs(widths[0] - widths[1]) <= 1, "\(widths)")
    }

    @Test func marksNearTheBoundariesAreHeardAndTheRestAreListed() {
        let gestures = [
            ReadingReport.Moment(seconds: 50, label: "burst"), .init(seconds: 80, label: "comet"),
        ]
        let report = ReadingReport.make(
            marks: [30.4, 50.5, 61, 95], boundaries: [30, 60, 120],
            events: [.init(seconds: 94, label: "peak stretch")], gestures: gestures,
            barSeconds: 2)
        // A mark only a burst is near counts for the map and plan, not for the map.
        #expect(report.heardByMap == [30.4, 61, 95])
        #expect(report.mapShare == 0.75)
        #expect(report.heard == [30.4, 50.5, 61, 95])
        #expect(report.heardShare == 1)
        #expect(report.missed == [50.5])
        #expect(report.unmarkedBoundaries == [120])
        #expect(report.unmarkedGestures == [gestures[1]])
        #expect(report.text.hasPrefix("4 marks within a bar (2.00 s) of: the map, 3 (75%);"))
        let stray = ReadingReport.make(
            marks: [10, 30.4], boundaries: [30], events: [], gestures: [], barSeconds: 2)
        #expect(stray.missed == [10])
        #expect(stray.heardShare == 0.5)
        #expect(stray.text.contains("marks the map has nothing near: 0:10.0"))
    }

    /// A generated track whose parts change at known times, mapped as the app maps it, read
    /// against marks a listener would make: a little after each change, and one where nothing
    /// changes.
    @Test func theReportReadsAMappedTrackAgainstSyntheticMarks() throws {
        let folder = try GeneratedTrack.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let track = try reading(GeneratedTrack.sections(in: folder), in: folder, marks: [])
        let known = GeneratedTrack.boundaries
        let bar = track.barSeconds
        #expect(abs(bar - 4 * 60 / GeneratedTrack.bpm) < 0.05, "\(bar) s a bar")
        for boundary in known {
            #expect(
                track.boundaries.contains { abs($0 - boundary) <= bar },
                "the map's boundaries \(track.boundaries) lack \(boundary)")
        }
        var marked = track
        let reaction = 0.4
        let stray = known[0] / 2
        marked.marks = known.map { $0 + reaction } + [stray]
        let report = ReadingReport.make(marked)
        #expect(report.heardByMap == known.map { $0 + reaction })
        #expect(report.missed == [stray])
        #expect(report.mapShare == 0.75)
        #expect(
            report.unmarkedBoundaries.allSatisfy { b in !known.contains { abs($0 - b) <= bar } },
            "\(report.unmarkedBoundaries)")
        marked.marks = [known[0] + reaction, known[2] + reaction]
        let withheld = ReadingReport.make(marked)
        #expect(withheld.unmarkedBoundaries.contains { abs($0 - known[1]) <= bar })
    }

    @Test func theSheetAndItsZoomStripsAreDrawn() throws {
        let folder = try GeneratedTrack.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let track = try reading(
            GeneratedTrack.sections(in: folder), in: folder, marks: [GeneratedTrack.boundaries[0]])
        // The trackers ran over the file, and the drums row has the groove's kicks to draw.
        #expect(track.trackers.contains { $0.drums.kickConfidence >= DrumReading.heard })
        let out = folder.appendingPathComponent("reading", isDirectory: true)
        try ReadingSheet.write(track, into: out)
        let sheet = try #require(image(out.appendingPathComponent("sheet.png")))
        #expect(sheet.width == StillImage.criticEdge)
        let names = try FileManager.default.contentsOfDirectory(atPath: out.path).sorted()
        let sections = track.map?.sections.count ?? 0
        #expect(names.filter { $0.hasPrefix("section-") }.count == sections, "\(names)")
        let zoom = try #require(image(out.appendingPathComponent("section-00.png")))
        #expect(zoom.width == StillImage.criticEdge)
        #expect(
            try String(contentsOf: out.appendingPathComponent("marks-report.txt"), encoding: .utf8)
                .hasPrefix("1 marks"))
        // At a given pixels a second, the sheet is as wide as the track asks.
        let wide = try ReadingSheet.overview(track, pixelsPerSecond: 40)
        #expect(
            wide.width == Int(ReadingSheet.gutter + ReadingSheet.rightMargin)
                + Int((40 * track.durationSeconds).rounded(.up)))
    }

    /// The deep map's rows draw the map's own bars and its sections' letters and rhythms, not
    /// a gap or the director's accents.
    @Test func theDeepMapsBarsAndLettersAreDrawn() throws {
        let folder = try GeneratedTrack.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let track = try reading(GeneratedTrack.sections(in: folder), in: folder, marks: [])
        #expect(track.map?.deep?.bars != nil)
        let context = try #require(
            CGContext(
                data: nil, width: 400, height: 40, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let canvas = ReadingCanvas(
            context: context, imageHeight: 40, left: 0, plotWidth: 400, start: 0,
            end: track.durationSeconds, top: 0, height: 40)
        #expect(ReadingRow.bars(canvas, track) == nil)
        #expect(ReadingRow.structure(canvas, track) == nil)
    }

    /// The generated file's reading: its features and map as the corpus caches them, and the
    /// director's run over them.
    private func reading(_ file: URL, in folder: URL, marks: [Double]) throws -> ReadingTrack {
        let cache = try FeatureCache.cache(
            of: file, id: "generated", in: CorpusPaths.features(in: folder), hash: "a",
            framesPerSecond: Self.framesPerSecond
        ).cache
        let identity = VisualizedTrack(title: "generated", artist: nil, genre: "techno")
        let run = DirectorTimeline.run(
            track: identity, seed: 7, map: cache.map, framesPerSecond: Self.framesPerSecond
        ) { $0 <= cache.features.count ? cache.features[$0 - 1] : nil }
        return ReadingTrack(
            id: "generated", title: "generated", spectrogram: try ReadingSpectrogram.make(of: file),
            map: cache.map, features: cache.features,
            featuresPerSecond: Self.framesPerSecond, run: run,
            trackers: try ReadingRun.trackers(of: file, beats: cache.map.beats), marks: marks)
    }

    private func image(_ url: URL) -> CGImage? {
        CGImageSourceCreateWithURL(url as CFURL, nil).flatMap {
            CGImageSourceCreateImageAtIndex($0, 0, nil)
        }
    }

    @Test func marksAreMatchedToATrackByItsSourceOrItsCopy() throws {
        let track = CorpusManifest.Track(
            id: "01-x", source: "A/B/01 X.flac", why: "", character: .hard, windows: [])
        let at = Date()
        let marks: [ListeningMarks.Mark] = [
            .init(seconds: 1, path: "/lib/A/B/01 X.flac", artist: nil, title: "X", written: at),
            .init(seconds: 2, path: "/corpus/01-x.flac", artist: nil, title: "X", written: at),
            .init(seconds: 3, path: "/lib/A/B/02 Y.flac", artist: nil, title: "Y", written: at),
            .init(seconds: 4, path: nil, artist: nil, title: "X", written: at),
        ]
        #expect(
            ReadingRun.marks(
                on: track, sourceRoot: "/lib",
                copy: URL(fileURLWithPath: "/corpus/01-x.flac", isDirectory: false), among: marks)
                == [1, 2])
    }
}
