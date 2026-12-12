import Foundation

/// The understanding run over corpus tracks (99v0c2 and 99v0c3, ADR 0274): what Apple's
/// frameworks read in each track, read only, in `results/<id>/understanding/` and
/// `understanding.md`. `SoundAnalysis`'s labels are its one source so far; Music
/// Understanding, on macOS 27, is a second section beside it.
enum UnderstandingRun {
    /// What one track's run gave and cost.
    struct Result {
        var id: String
        var title: String
        var scores: SoundScores
        var durationSeconds: Double
        var wallSeconds: Double
        var cpuSeconds: Double
        /// The median distance between the classifier's windows' starts.
        var measuredHopSeconds: Double
        var allowedWindow: ClosedRange<Double>
        var knownLabels: Int
    }

    /// The folder a run of `windowSeconds` writes in, under a track's results; another window
    /// than the default writes beside it.
    static func folderName(windowSeconds: Double) -> String {
        windowSeconds == SoundClassifier.defaultWindowSeconds
            ? "understanding" : String(format: "understanding-%gs", windowSeconds)
    }

    /// The labels of `track` from its copy in `folder`, written under `results`.
    static func run(
        _ track: CorpusManifest.Track, folder: URL, windowSeconds: Double,
        results: URL = CorpusPaths.results
    ) throws -> Result {
        let file = try CorpusManifest.file(of: track, in: folder)
        let run = try SoundClassifier.run(file, windowSeconds: windowSeconds)
        let scores = try SoundScores.make(
            run.windows, durationSeconds: run.durationSeconds, windowSeconds: windowSeconds,
            hopSeconds: SoundClassifier.hopSeconds)
        let out = results.appendingPathComponent(track.id, isDirectory: true)
            .appendingPathComponent(folderName(windowSeconds: windowSeconds), isDirectory: true)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        try JSONEncoder().encode(scores).write(
            to: out.appendingPathComponent("sounds.json"), options: .atomic)
        for (name, text) in [
            ("sounds.tsv", scores.tsv), ("sounds-summary.tsv", scores.summaryText),
        ] {
            try text.write(to: out.appendingPathComponent(name), atomically: true, encoding: .utf8)
        }
        let starts = run.windows.map(\.startSeconds).sorted()
        let hops = zip(starts.dropFirst(), starts).map { $0 - $1 }.sorted()
        return Result(
            id: track.id, title: title(of: track), scores: scores,
            durationSeconds: run.durationSeconds, wallSeconds: run.wallSeconds,
            cpuSeconds: run.cpuSeconds, measuredHopSeconds: hops.isEmpty ? 0 : hops[hops.count / 2],
            allowedWindow: run.allowed, knownLabels: run.known.count)
    }

    /// The labels a last run stored for `id`, for the reading sheet; nil before any run.
    static func storedScores(of id: String, results: URL = CorpusPaths.results) throws
        -> SoundScores?
    {
        let file = results.appendingPathComponent(id, isDirectory: true)
            .appendingPathComponent(
                folderName(windowSeconds: SoundClassifier.defaultWindowSeconds),
                isDirectory: true
            ).appendingPathComponent("sounds.json")
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        return try JSONDecoder().decode(SoundScores.self, from: Data(contentsOf: file))
    }

    /// Music Understanding's files in a track's `understanding/`: its results as it encodes
    /// them, what the run cost, and the summary.
    static let musicResults = "music-understanding.json"
    static let musicFacts = "music-run.json"
    static let musicSummary = "music-summary.txt"

    static func musicFolder(of id: String, results: URL) -> URL {
        results.appendingPathComponent(id, isDirectory: true).appendingPathComponent(
            folderName(windowSeconds: SoundClassifier.defaultWindowSeconds), isDirectory: true)
    }

    /// Writes one track's Music Understanding results, cost and summary; returns the reading.
    @discardableResult
    static func writeMusic(
        _ json: Data, facts: MusicReading.RunFacts, of id: String,
        results: URL = CorpusPaths.results
    ) throws -> MusicReading {
        let reading = try MusicReading.decode(json)
        let out = musicFolder(of: id, results: results)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        try json.write(to: out.appendingPathComponent(musicResults), options: .atomic)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(facts).write(
            to: out.appendingPathComponent(musicFacts), options: .atomic)
        try reading.summary(facts).write(
            to: out.appendingPathComponent(musicSummary), atomically: true, encoding: .utf8)
        return reading
    }

    /// The Music Understanding results a last run stored for `id`; nil before any run, and a
    /// failure for results without their run's facts.
    static func storedMusic(of id: String, results: URL = CorpusPaths.results) throws
        -> (reading: MusicReading, facts: MusicReading.RunFacts)?
    {
        let folder = musicFolder(of: id, results: results)
        let json = folder.appendingPathComponent(musicResults)
        guard FileManager.default.fileExists(atPath: json.path) else { return nil }
        let facts = try JSONDecoder().decode(
            MusicReading.RunFacts.self,
            from: Data(contentsOf: folder.appendingPathComponent(musicFacts)))
        return (try MusicReading.decode(Data(contentsOf: json)), facts)
    }

    /// The artist folder and the file's name, from the manifest's source path.
    static func title(of track: CorpusManifest.Track) -> String {
        let parts = track.source.split(separator: "/").map(String.init)
        let name = ((parts.last ?? track.source) as NSString).deletingPathExtension
        return [parts.first, name].compactMap { $0 }.joined(separator: " — ")
    }

    static let topLabels = 6

    /// `understanding.md`: per track, the top labels by share, the cost, and the voice labels'
    /// shares; then the labels no track reached.
    static func report(_ results: [Result], windowSeconds: Double, wall: Double, commit: String)
        -> String
    {
        let music = results.reduce(0) { $0 + $1.durationSeconds }
        let compute = results.reduce(0) { $0 + $1.wallSeconds }
        var text = "# What Apple's frameworks read in the corpus\n\n"
        text +=
            "Commit \(commit), \(results.count) tracks, \(ReadingReport.clock(music)) of music.\n\n"
        text += "## SoundAnalysis: `SNClassifySoundRequest(classifierIdentifier: .version1)`\n\n"
        if let first = results.first {
            text += String(
                format:
                    "Window %g s, hop %g s asked for, %g s measured; windows of %g to %g s allowed; %d labels known, %d kept.\n\n",
                windowSeconds, SoundClassifier.hopSeconds, first.measuredHopSeconds,
                first.allowedWindow.lowerBound, first.allowedWindow.upperBound,
                first.knownLabels, first.scores.labels.count)
        }
        text += String(
            format:
                "Analysis %.1f s of wall clock over all tracks, one at a time, %.2f s per minute of audio; the whole run %.1f s.\n\n",
            compute, music > 0 ? compute / music * 60 : 0, wall)
        text += "### Top labels, share of seconds over 0.3 (`music` left out)\n\n"
        text +=
            "| track | length | wall s | CPU s | s/min | top labels |\n|---|---|---|---|---|---|\n"
        for result in results {
            let top = result.scores.summary().filter {
                $0.label != SoundScores.music && $0.shares[0] > 0
            }
            .sorted { $0.shares[0] > $1.shares[0] }.prefix(topLabels)
            .map { String(format: "%@ %.0f%%", $0.label, $0.shares[0] * 100) }
            text +=
                "| \(result.id) | \(ReadingReport.clock(result.durationSeconds)) | "
                + String(
                    format: "%.2f | %.2f | %.2f | ", result.wallSeconds, result.cpuSeconds,
                    result.durationSeconds > 0
                        ? result.wallSeconds / result.durationSeconds * 60 : 0)
                + top.joined(separator: ", ") + " |\n"
        }
        text += "\n### The voice labels, share of seconds over 0.3 (over 0.6)\n\n"
        text +=
            "| track | " + SoundScores.voice.joined(separator: " | ") + " |\n|---|"
            + String(repeating: "---|", count: SoundScores.voice.count) + "\n"
        for result in results {
            let summary = result.scores.summary()
            text +=
                "| \(result.id) | "
                + SoundScores.voice.map { label in
                    guard let found = summary.first(where: { $0.label == label }) else {
                        return "–"
                    }
                    return String(
                        format: "%.0f%% (%.0f%%)", found.shares[0] * 100, found.shares[1] * 100)
                }.joined(separator: " | ") + " |\n"
        }
        let reached = Set(
            results.flatMap { $0.scores.summary().filter { $0.shares[0] > 0 }.map(\.label) })
        let never = SoundScores.listed.filter { !reached.contains($0) }
        if !never.isEmpty {
            text += "\n### Labels never over 0.3 on any track\n\n"
            text += never.joined(separator: ", ") + "\n"
        }
        return text
    }
}
