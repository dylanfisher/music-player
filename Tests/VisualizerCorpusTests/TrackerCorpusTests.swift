import Foundation
import Testing

@testable import Analysis
@testable import VisualizerCorpus

/// The trackers over the corpus (ADR 0261), opt-in by `VISUALIZER_TRACKERS`, its value the
/// ids, comma-separated, or `all`: each track read once through the trackers' offline run
/// and its beat grid from its map, the figures per track in
/// `.build/visualizer-corpus/trackers.txt` and each track's per-second readings in
/// `trackers/<id>.txt`. Published accuracy on dance music doesn't exist, so these are ours.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_TRACKERS"] != nil))
struct TrackerCorpusTests {
    @Test func measureTheTrackers() throws {
        let asked = try #require(ProcessInfo.processInfo.environment["VISUALIZER_TRACKERS"])
        let manifest = try CorpusManifest.load()
        let tracks = try manifest.tracks(
            asked == "all" ? nil : asked.split(separator: ",").map(String.init))
        let folder = CorpusPaths.results.appendingPathComponent("trackers", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var lines = [TrackerFigures.header]
        for track in tracks {
            let url = try CorpusManifest.file(of: track, in: CorpusPaths.folder)
            let started = Date()
            let source = try TrackFeatures(url: url)
            var run: TrackerRun?
            try source.readMono { mono, rateHz in
                if run == nil { run = TrackerRun(rateHz: rateHz) }
                run!.add(mono)
            }
            let hops = try #require(run).finish()
            let seconds = Date().timeIntervalSince(started)
            let figures = TrackerFigures(id: track.id, hops: hops)
            lines.append(figures.line + String(format: "  (%.0f s for %.0f s)", seconds, source.durationSeconds))
            try figures.timeline.write(
                to: folder.appendingPathComponent(track.id + ".txt"), atomically: true,
                encoding: .utf8)
            print(lines.last!)
        }
        try (lines.joined(separator: "\n") + "\n").write(
            to: CorpusPaths.results.appendingPathComponent("trackers.txt"), atomically: true,
            encoding: .utf8)
    }
}

/// A track's tracker figures, as the corpus run reports them.
struct TrackerFigures {
    static let header = "track                          melody conf  key p10/50/p90"
    var id: String
    var hops: [TrackerHop]

    /// The keys of the hops whose melody is at least `clear` confident.
    static let clear: Float = 0.5

    var line: String {
        let confident = hops.filter { $0.melody.confidence >= Self.clear }.map(\.melody.key)
            .sorted()
        let share = hops.isEmpty ? 0 : Double(confident.count) / Double(hops.count)
        func at(_ p: Double) -> Float {
            confident.isEmpty ? 0 : confident[Int(p * Double(confident.count - 1))]
        }
        return id.padding(toLength: 30, withPad: " ", startingAt: 0)
            + String(format: " %5.1f%%      %4.1f/%4.1f/%4.1f", 100 * share, at(0.1), at(0.5), at(0.9))
    }

    /// Each second: the share of its hops with a confident melody, and their median key.
    var timeline: String {
        var lines = ["second  melody-share  key"]
        var second = 0
        var index = 0
        while index < hops.count {
            var keys: [Float] = []
            var count = 0
            while index < hops.count, hops[index].seconds < Double(second + 1) {
                if hops[index].melody.confidence >= Self.clear { keys.append(hops[index].melody.key) }
                count += 1
                index += 1
            }
            keys.sort()
            lines.append(
                String(
                    format: "%5d   %5.2f   %5.1f", second, Double(keys.count) / Double(max(count, 1)),
                    keys.isEmpty ? 0 : keys[keys.count / 2]))
            second += 1
        }
        return lines.joined(separator: "\n") + "\n"
    }
}
