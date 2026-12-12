import Analysis
import Foundation
import Testing

@testable import VisualizerCorpus

/// The corpus runs (ADR 0273), opt-in by `VISUALIZER_CORPUS`, through
/// `./scripts/visualizer-corpus`:
/// - `check`: proves the corpus folder is outside every watched folder, the sync folder,
///   Caches and the repository, reading only those keys of the app's config.
/// - `copy`: the check, then lists each manifest track not yet copied, as `source<TAB>copy`, in
///   `.build/visualizer-corpus/copy-list.tsv`, for the script to copy with `cp`.
/// - `timeline`: the director over each track's cached features, its results under
///   `.build/visualizer-corpus/<id>/`, the scorecard and what left its band or moved against
///   the baseline in `scorecard.txt`, the times in `timing.txt`.
/// - `baseline`: the timeline twice and with a second seed, recording the figures and the
///   noise floor in `Tests/VisualizerCorpusTests/Fixtures/corpus-baseline.json`.
/// - `reading`: the timeline, then each track's reading sheet, zoom strips and report against
///   the owner's marks in `.build/visualizer-corpus/<id>/reading/`, the reports and times in
///   `reading.txt` (ADR 0274).
/// - `survey`: the director's survey (99v-a), each track's cached features read only, in
///   `director-survey.md` and each track's `survey/`.
/// - `understanding`: `SoundAnalysis`'s labels a second over each track's copy (99v0c3), read
///   only, one track at a time so each is timed alone, in each track's `understanding/` and
///   `understanding.md`; `VISUALIZER_CORPUS_WINDOW` another window than 3 s, beside them.
/// - `lane`: each track's cached features, map and identity, and the next track's, in
///   `.build/visualizer-corpus/lane/`, for a render on a Mac without the music (`RenderLane`).
///
/// `VISUALIZER_CORPUS_TRACKS` names ids, comma-separated, for some tracks only;
/// `VISUALIZER_CORPUS_FOLDER` another corpus folder. A missing track fails the run.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_CORPUS"] != nil))
struct CorpusRunTests {
    static let environment = ProcessInfo.processInfo.environment
    static var folder: URL {
        environment["VISUALIZER_CORPUS_FOLDER"].map { URL(fileURLWithPath: $0, isDirectory: true) }
            ?? CorpusPaths.folder
    }
    static let results = CorpusPaths.results

    @Test func runTheCorpus() throws {
        let mode = try #require(Self.environment["VISUALIZER_CORPUS"])
        let manifest = try CorpusManifest.load()
        let tracks = try manifest.tracks(
            Self.environment["VISUALIZER_CORPUS_TRACKS"].flatMap {
                $0.isEmpty ? nil : $0.split(separator: ",").map(String.init)
            })
        try FileManager.default.createDirectory(at: Self.results, withIntermediateDirectories: true)
        try check()
        switch mode {
        case "check": break
        case "copy": try copyList(manifest, tracks)
        case "timeline": try timeline(tracks)
        case "baseline": try baseline(tracks)
        case "reading": try reading(manifest, tracks)
        case "lane": try lane(manifest, tracks)
        case "survey": try survey(tracks)
        case "understanding": try understanding(tracks)
        default:
            Issue.record(
                "VISUALIZER_CORPUS is check, copy, timeline, baseline, reading, lane, survey or understanding, not \(mode)"
            )
        }
    }

    /// The render lane of `tracks` and of the track after each, a full run's null, in
    /// `lane/` under the results.
    func lane(_ manifest: CorpusManifest, _ tracks: [CorpusManifest.Track]) throws {
        let hash = try FeatureCache.sourceHash()
        let lane = Self.results.appendingPathComponent("lane", isDirectory: true)
        var ids: [String] = []
        for track in tracks {
            let index = manifest.tracks.firstIndex(of: track)!
            for id in [track.id, manifest.tracks[(index + 1) % manifest.tracks.count].id]
            where !ids.contains(id) {
                ids.append(id)
            }
        }
        for track in try manifest.tracks(ids) {
            try RenderLane.export(track, folder: Self.folder, hash: hash, into: lane)
        }
        print("visualizer corpus: \(ids.count) tracks' features in \(lane.path)")
    }

    func reading(_ manifest: CorpusManifest, _ tracks: [CorpusManifest.Track]) throws {
        let hash = try FeatureCache.sourceHash()
        let marks = ListeningMarks.standard
        _ = try CorpusFolderCheck.prove(
            marks.file.deletingLastPathComponent(),
            outside: CorpusFolderCheck.fences(config: CorpusFolderCheck.appConfig()))
        let made = try marks.read()
        let folder = Self.folder
        let results = try CorpusRun.eachTrack(tracks) {
            try ReadingRun.run($0, manifest: manifest, folder: folder, hash: hash, marks: made)
        }
        let text = ReadingRun.text(results, marksFile: marks.file)
        try text.write(
            to: Self.results.appendingPathComponent("reading.txt"), atomically: true,
            encoding: .utf8)
        print(text)
    }

    /// The director's survey (99v-a) of `tracks`, read only from the cached features, in
    /// `director-survey.md` and each track's `survey/`.
    func survey(_ tracks: [CorpusManifest.Track]) throws {
        let hash = try FeatureCache.sourceHash()
        let folder = Self.folder
        let started = Date()
        let surveys = try CorpusRun.eachTrack(tracks, width: DirectorSurvey.width) {
            let (loaded, note) = try DirectorSurvey.load(
                $0, folder: folder, hash: hash, framesPerSecond: CorpusRun.framesPerSecond)
            return DirectorSurvey.survey($0, loaded: loaded, note: note)
        }
        for track in surveys {
            let out = Self.results.appendingPathComponent(track.id, isDirectory: true)
                .appendingPathComponent("survey", isDirectory: true)
            try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
            let (moves, moments) = DirectorSurveyReport.tsv(track)
            for (name, text) in [
                ("moves.tsv", moves), ("moments.tsv", moments),
                ("director-log.txt", track.log.joined(separator: "\n") + "\n"),
            ] {
                try text.write(
                    to: out.appendingPathComponent(name), atomically: true, encoding: .utf8)
            }
        }
        let text = DirectorSurveyReport.text(
            surveys, commit: Self.environment["VISUALIZER_CORPUS_COMMIT"] ?? "unknown",
            listed: DirectorSurvey.listed)
        try text.write(
            to: Self.results.appendingPathComponent("director-survey.md"), atomically: true,
            encoding: .utf8)
        print(
            String(
                format: "visualizer corpus: the survey of %d tracks in %.0f s, in %@",
                surveys.count, Date().timeIntervalSince(started),
                Self.results.appendingPathComponent("director-survey.md").path))
    }

    /// `SoundAnalysis`'s labels over `tracks`, a track at a time, in each track's
    /// `understanding/` and `understanding.md`, or with another window beside them.
    func understanding(_ tracks: [CorpusManifest.Track]) throws {
        let window =
            try Self.environment["VISUALIZER_CORPUS_WINDOW"].map {
                try #require(Double($0), "VISUALIZER_CORPUS_WINDOW is seconds, not \($0)")
            } ?? SoundClassifier.defaultWindowSeconds
        let folder = Self.folder
        let started = Date()
        let results = try CorpusRun.eachTrack(tracks, width: 1) {
            try UnderstandingRun.run($0, folder: folder, windowSeconds: window)
        }
        let text = UnderstandingRun.report(
            results, windowSeconds: window, wall: Date().timeIntervalSince(started),
            commit: Self.environment["VISUALIZER_CORPUS_COMMIT"] ?? "unknown")
        let report = Self.results.appendingPathComponent(
            UnderstandingRun.folderName(windowSeconds: window) + ".md")
        try text.write(to: report, atomically: true, encoding: .utf8)
        print(text)
        print("visualizer corpus: the understanding of \(results.count) tracks in \(report.path)")
    }

    func check() throws {
        let config = try CorpusFolderCheck.appConfig()
        let fences = try CorpusFolderCheck.prove(
            Self.folder, outside: CorpusFolderCheck.fences(config: config))
        print("visualizer corpus: \(Self.folder.path) is outside each of:")
        for fence in fences { print("  \(fence.role): \(fence.path)") }
    }

    func copyList(_ manifest: CorpusManifest, _ tracks: [CorpusManifest.Track]) throws {
        let missing = tracks.filter {
            !FileManager.default.fileExists(
                atPath: Self.folder.appendingPathComponent($0.fileName).path)
        }
        let lines = missing.map {
            (manifest.sourceRoot as NSString).appendingPathComponent($0.source) + "\t"
                + Self.folder.appendingPathComponent($0.fileName).path
        }
        try (lines.map { $0 + "\n" }.joined()).write(
            to: Self.results.appendingPathComponent("copy-list.tsv"), atomically: true,
            encoding: .utf8)
        print("visualizer corpus: \(missing.count) of \(tracks.count) tracks to copy")
    }

    func timeline(_ tracks: [CorpusManifest.Track]) throws {
        let started = Date()
        let results = try CorpusRun.runAll(
            tracks, folder: Self.folder, hash: FeatureCache.sourceHash())
        let wall = Date().timeIntervalSince(started)
        for result in results { try CorpusRun.write(result) }
        try report(results, wall: wall, baseline: ScorecardBaseline.load())
    }

    func baseline(_ tracks: [CorpusManifest.Track]) throws {
        let hash = try FeatureCache.sourceHash()
        let started = Date()
        let first = try CorpusRun.runAll(tracks, folder: Self.folder, hash: hash)
        let wall = Date().timeIntervalSince(started)
        let again = try CorpusRun.runAll(tracks, folder: Self.folder, hash: hash)
        let seeded = try CorpusRun.runAll(
            tracks, folder: Self.folder, hash: hash, secondSeed: true)
        for result in first { try CorpusRun.write(result) }
        var stored = ScorecardBaseline(
            recorded: ISO8601DateFormatter.string(
                from: Date(), timeZone: .current, formatOptions: [.withFullDate]),
            commit: Self.environment["VISUALIZER_CORPUS_COMMIT"] ?? "unknown",
            tracks: try ScorecardBaseline.load()?.tracks ?? [:])
        let names = Set(Scorecard.director.map(\.name))
        for (index, result) in first.enumerated() {
            stored.record(
                result.id, figures: result.row,
                rerun: ScorecardBaseline.spread(result.row, again[index].row),
                seeds: ScorecardBaseline.spread(result.row, seeded[index].row), replacing: names)
        }
        try stored.write()
        try noiseFloor(stored, ids: first.map(\.id))
        try report(first, wall: wall, baseline: stored)
        print("visualizer corpus: baseline recorded in \(CorpusPaths.baseline.path)")
    }

    /// The scorecard's lines, what left its band or moved, and the times.
    func report(_ results: [CorpusRun.Result], wall: Double, baseline: ScorecardBaseline?) throws {
        let manifest = try CorpusManifest.load()
        let characters = Dictionary(
            uniqueKeysWithValues: manifest.tracks.map { ($0.id, $0.character) })
        var rows: [String: Scorecard.Row] = [:]
        for result in results { rows[result.id] = result.row }
        let findings = ScorecardReport.findings(
            rows, characters: characters, definitions: Scorecard.director, baseline: baseline)
        var text = results.map { ScorecardReport.line($0.id, $0.row) }.joined(separator: "\n")
        text +=
            "\n\ngaps: "
            + Scorecard.all.compactMap { d in d.gap.map { "\(d.name) (\($0))" } }.joined(
                separator: ", ") + "\n\n"
        text += (baseline == nil ? "no baseline yet\n" : "") + ScorecardReport.text(findings)
        try text.write(
            to: Self.results.appendingPathComponent("scorecard.txt"), atomically: true,
            encoding: .utf8)
        var timing = "track                  length    features  timeline\n"
        for result in results {
            timing += String(
                format: "%@ %7.1f s %7.1f s %7.2f s\n",
                result.id.padding(toLength: 22, withPad: " ", startingAt: 0), result.run.seconds,
                result.featureSeconds, result.timelineSeconds)
        }
        timing += String(
            format:
                "total %.1f s of music; %.1f s making features, %.1f s in timelines, side by side in %.1f s of wall time\n",
            results.reduce(0) { $0 + $1.run.seconds }, results.reduce(0) { $0 + $1.featureSeconds },
            results.reduce(0) { $0 + $1.timelineSeconds }, wall)
        try timing.write(
            to: Self.results.appendingPathComponent("timing.txt"), atomically: true,
            encoding: .utf8)
        print(text + "\n" + timing)
    }

    /// Each figure's largest spread over the tracks, with nothing changed and with a second
    /// seed, in `noise-floor.txt`.
    func noiseFloor(_ stored: ScorecardBaseline, ids: [String]) throws {
        var text = "figure                      rerun max   seeds max   seeds median\n"
        for definition in Scorecard.director where definition.gap == nil {
            let reruns = ids.compactMap { stored.tracks[$0]?.rerun[definition.name] }
            let seeds = ids.compactMap { stored.tracks[$0]?.seeds[definition.name] }.sorted()
            text += String(
                format: "%@ %9.3f   %9.3f   %9.3f\n",
                definition.name.padding(toLength: 27, withPad: " ", startingAt: 0),
                reruns.max() ?? 0, seeds.last ?? 0, seeds.isEmpty ? 0 : seeds[seeds.count / 2])
        }
        try text.write(
            to: Self.results.appendingPathComponent("noise-floor.txt"), atomically: true,
            encoding: .utf8)
        print(text)
    }
}
