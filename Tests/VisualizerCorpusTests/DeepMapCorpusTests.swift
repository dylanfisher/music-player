import Foundation
import Testing

@testable import Analysis
@testable import VisualizerCorpus

/// The deep map over the corpus (ADR 0274), opt-in by `VISUALIZER_CORPUS_MAP`: each track
/// mapped from its file, no cache and no GPU, and per track its tempo, bars, sections and what
/// else the map read, in `.build/visualizer-corpus/deep-map.txt`, with the seconds the mapping
/// took per 10 minutes of audio. `VISUALIZER_CORPUS_TRACKS` names ids for some tracks only.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_CORPUS_MAP"] != nil))
struct DeepMapCorpusTests {
    @Test func mapTheCorpus() throws {
        let environment = ProcessInfo.processInfo.environment
        let manifest = try CorpusManifest.load()
        let tracks = try manifest.tracks(
            environment["VISUALIZER_CORPUS_TRACKS"].flatMap {
                $0.isEmpty ? nil : $0.split(separator: ",").map(String.init)
            })
        let folder = CorpusPaths.folder
        let files = try tracks.map { try CorpusManifest.file(of: $0, in: folder) }
        let results = Mutex([String](repeating: "", count: tracks.count))
        let times = Mutex(
            [(audio: Double, seconds: Double, deep: Double)](
                repeating: (0, 0, 0), count: tracks.count))
        let maps = Mutex([SongMap?](repeating: nil, count: tracks.count))
        DispatchQueue.concurrentPerform(iterations: tracks.count) { index in
            let started = Date()
            var firstArrived = started
            let map: SongMap
            do {
                map = try mapFile(at: files[index], first: { _ in firstArrived = Date() })
            } catch {
                results.withLock { $0[index] = "\(tracks[index].id): \(error)\n" }
                return
            }
            let finished = Date()
            let seconds = finished.timeIntervalSince(started)
            let deep = finished.timeIntervalSince(firstArrived)
            times.withLock { $0[index] = (map.durationSeconds, seconds, deep) }
            maps.withLock { $0[index] = map }
            results.withLock {
                $0[index] = DeepMapReport.text(tracks[index].id, map, seconds: seconds)
            }
        }
        var text = results.withLock { $0.joined() }
        let mapped = maps.withLock { $0 }
        for (index, track) in tracks.enumerated() {
            guard let next = track.runsInto,
                let nextIndex = tracks.firstIndex(where: { $0.id == next }),
                let from = mapped[index], let to = mapped[nextIndex]
            else { continue }
            text += DeepMapReport.join(track.id, next, from, to)
        }
        let total = times.withLock { $0 }
        let audio = total.reduce(0) { $0 + $1.audio }
        let spent = total.reduce(0) { $0 + $1.seconds }
        let deep = total.reduce(0) { $0 + $1.deep }
        text += String(
            format: "\n%.1f min of audio mapped in %.1f s of thread time, %.2f s per 10 min, "
                + "of which the deep map %.2f s\n",
            audio / 60, spent, spent / audio * 600, deep / audio * 600)
        try FileManager.default.createDirectory(
            at: CorpusPaths.results, withIntermediateDirectories: true)
        try text.write(
            to: CorpusPaths.results.appendingPathComponent("deep-map.txt"), atomically: true,
            encoding: .utf8)
        print(text)
        #expect(!text.contains("Error"))
    }
}

/// A lock around a value, for the corpus's threads.
private final class Mutex<Value>: @unchecked Sendable {
    private var value: Value
    private let lock = NSLock()
    init(_ value: Value) { self.value = value }
    func withLock<T>(_ body: (inout Value) -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body(&value)
    }
}

/// The lines of the corpus's deep-map report.
enum DeepMapReport {
    static func text(_ id: String, _ map: SongMap, seconds: Double) -> String {
        var text =
            "\(id)  \(String(format: "%.0f s, mapped in %.2f s", map.durationSeconds, seconds))\n"
        if let beats = map.beats {
            text += String(
                format: "  tempo %.2f BPM, confidence %.2f, %d beats from %.2f s\n", beats.bpm,
                beats.confidence, beats.count, beats.firstSeconds)
        } else {
            text += "  no grid\n"
        }
        guard let deep = map.deep else { return text + "  no deep map\n" }
        if let bars = deep.bars {
            text += String(
                format:
                    "  bars at %.2f BPM, of %d from beat %d, meter %.2f, downbeat %.2f; phrase %d bars from bar %d, confidence %.2f; doubled by mids %.2f; half-time feel %.2f\n",
                bars.grid.bpm, bars.beatsPerBar, bars.firstDownbeat, bars.meterConfidence,
                bars.downbeatConfidence,
                bars.phraseBars,
                bars.phraseFirstBar, bars.phraseConfidence, bars.doubledByMids, bars.halfTimeFeel)
        }
        text +=
            "  tempo spans: "
            + deep.tempoSpans.map {
                String(
                    format: "%.0f-%.0f %.1f (%.2f)", $0.startSeconds, $0.endSeconds, $0.bpm,
                    $0.confidence)
            }.joined(separator: ", ") + "\n"
        let names = ["C", "C#", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B"]
        text +=
            "  keys: "
            + deep.keys.map {
                String(
                    format: "%.0f %@%@ (%.2f)", $0.startSeconds, names[$0.tonic],
                    $0.minor ? "m" : "", $0.confidence)
            }.joined(separator: ", ")
        text += String(
            format: "; chords %.2f a bar (%.2f)\n", deep.chordChangesPerBar, deep.chordConfidence)
        let letters = "ABCDEFGHIJKLMNOPQRSTUVWXYZ".map(String.init)
        text += "  \(deep.sections.count) sections: "
        text += zip(deep.sections, deep.readings).map { section, reading in
            String(
                format: "%.1f %@ %@%@ %@%@", section.startSeconds, section.kind.rawValue,
                reading.letter < 26 ? letters[reading.letter] : "\(reading.letter)",
                reading.prime ? "'" : "", reading.rhythm.rawValue,
                reading.fakeDrop.map { String(format: " fake %.2f", $0) } ?? "")
        }.joined(separator: ", ")
        text +=
            deep.refrain.map {
                String(format: "; refrain %@ (%.2f)", letters[min($0, 25)], deep.refrainConfidence)
            } ?? ""
        text += "\n"
        text +=
            "  pulses: "
            + deep.pulses.filter { $0.confidence >= 0.3 }.map {
                String(
                    format: "%.0f-%.0f %@ groups %d %.1f dB %@ (%.2f)", $0.startSeconds,
                    $0.endSeconds,
                    $0.kind.rawValue, $0.groups, $0.depthDB,
                    $0.periodBeats.map { String(format: "%.2f beats", $0) }
                        ?? String(format: "%.2f Hz", $0.rateHz),
                    $0.confidence)
            }.joined(separator: ", ") + "\n"
        text += String(
            format:
                "  reverb %.2f s (%.2f), grain %.2f (%.2f), loudness range %.1f dB, arc %@ (%.2f) peak %.0f s\n",
            deep.reverbSeconds, deep.reverbConfidence, deep.grain, deep.grainConfidence,
            deep.loudnessRangeDB, deep.arc.rawValue, deep.arcConfidence, deep.peakSeconds)
        text +=
            "  moments: "
            + deep.moments.filter { $0.confidence >= 0.4 }.map {
                String(format: "%@ %.1f", $0.kind.rawValue, $0.seconds)
            }.joined(separator: ", ") + "\n"
        return text
    }

    static func join(_ from: String, _ to: String, _ a: SongMap, _ b: SongMap) -> String {
        guard let join = TrackJoin.between(a, b), let tail = a.deep?.tail, let head = b.deep?.head
        else { return "\(from) -> \(to): no deep map\n" }
        let bands = head.bands.map { String(format: "%.2f", $0) }.joined(separator: " ")
        return String(
            format: "%@ -> %@: join confidence %.2f, keeps the beat clock %@; level %.2f to %.2f, "
                + "bands %@ to %@\n", from, to,
            join.confidence, join.keepsBeatClock ? "yes" : "no", tail.level, head.level,
            tail.bands.map { String(format: "%.2f", $0) }.joined(separator: " "), bands)
    }
}
