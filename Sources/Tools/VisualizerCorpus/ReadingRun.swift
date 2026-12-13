import Analysis
import Foundation

/// The reading run over corpus tracks (ADR 0274): each track's timeline run, as `timeline`
/// writes it, then its spectrogram, its reading sheet and its report against the owner's
/// marks, in `results/<id>/reading/`.
enum ReadingRun {
    /// What one track's run gave and cost.
    struct Result {
        var id: String
        var report: ReadingReport
        var seconds: Double
        var spectrogramSeconds: Double
        var sheetSeconds: Double
    }

    /// The marks on `track`: those made playing its source in the library or its copy.
    static func marks(
        on track: CorpusManifest.Track, sourceRoot: String, copy: URL,
        among marks: [ListeningMarks.Mark]
    ) -> [Double] {
        let paths = [(sourceRoot as NSString).appendingPathComponent(track.source), copy.path]
        return marks.filter { $0.path.map(paths.contains) ?? false }.map(\.seconds)
    }

    /// The reading of `track` from its copy in `folder`, its files written under `results`.
    static func run(
        _ track: CorpusManifest.Track, manifest: CorpusManifest, folder: URL, hash: String,
        marks: [ListeningMarks.Mark], results: URL = CorpusPaths.results
    ) throws -> Result {
        let loaded = try CorpusRun.load(track, folder: folder, hash: hash)
        let timeline = CorpusRun.run(track, loaded: loaded)
        try CorpusRun.write(timeline, to: results)
        let started = Date()
        let spectrogram = try ReadingSpectrogram.make(of: loaded.file)
        let drawn = Date()
        let reading = ReadingTrack(
            id: track.id,
            title: [loaded.identity.artist, loaded.identity.title].compactMap { $0 }.joined(
                separator: " — "),
            spectrogram: spectrogram, map: loaded.cache.map,
            features: loaded.cache.features,
            featuresPerSecond: loaded.cache.framesPerSecond, run: timeline.run,
            trackers: try trackers(of: loaded.file, beats: loaded.cache.map.beats),
            marks: Self.marks(
                on: track, sourceRoot: manifest.sourceRoot, copy: loaded.file, among: marks),
            sounds: try UnderstandingRun.storedScores(of: track.id, results: results),
            music: try UnderstandingRun.storedMusic(of: track.id, results: results)?.reading)
        try ReadingSheet.write(
            reading,
            into: results.appendingPathComponent(track.id, isDirectory: true)
                .appendingPathComponent("reading", isDirectory: true))
        return Result(
            id: track.id, report: ReadingReport.make(reading), seconds: timeline.run.seconds,
            spectrogramSeconds: drawn.timeIntervalSince(started),
            sheetSeconds: Date().timeIntervalSince(drawn))
    }

    /// The trackers over `file`, the riff and the drums' pattern counted on `beats`.
    static func trackers(of file: URL, beats: BeatGrid?) throws -> [TrackerHop] {
        try drums(of: file, beats: beats).hops
    }

    /// The trackers over `file`, and how far before a hop's seconds its drum hits sound.
    static func drums(of file: URL, beats: BeatGrid?) throws
        -> (hops: [TrackerHop], lagSeconds: Double)
    {
        let source = try TrackFeatures(url: file)
        var run: TrackerRun?
        try source.readMono { mono, rateHz in
            if run == nil { run = TrackerRun(rateHz: rateHz) }
            run?.add(mono)
        }
        return (run?.finish(beats: beats) ?? [], run?.drumLagSeconds ?? 0)
    }

    /// Each track's report and times, as `reading.txt` holds them.
    static func text(_ results: [Result], marksFile: URL) -> String {
        var text = "the owner's marks: \(marksFile.path)\n\n"
        for result in results {
            text +=
                "\(result.id)\n"
                + result.report.text.split(separator: "\n").map {
                    "  " + $0 + "\n"
                }.joined()
        }
        text += "\ntrack                  length    spectrogram  sheet\n"
        for result in results {
            text += String(
                format: "%@ %7.1f s %9.1f s %7.1f s\n",
                result.id.padding(toLength: 22, withPad: " ", startingAt: 0), result.seconds,
                result.spectrogramSeconds, result.sheetSeconds)
        }
        let music = results.reduce(0) { $0 + $1.seconds }
        let work = results.reduce(0) { $0 + $1.spectrogramSeconds + $1.sheetSeconds }
        text += String(
            format:
                "total %.1f s of music; %.1f s of cores for the spectrograms and sheets, %.1f s per 10 minutes of music\n",
            music, work, music > 0 ? work / music * 600 : 0)
        return text
    }
}
