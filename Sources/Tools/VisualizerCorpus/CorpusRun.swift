import Choreography
import Foundation

/// A timeline run over corpus tracks (ADR 0273): each track's cached features, made first if
/// stale, replayed into the director, and its results written under `results/<id>/`: the
/// causes, the flagged moments, the director's log, a timeline twice a second and the
/// scorecard's row.
enum CorpusRun {
    static let framesPerSecond = 120.0
    /// Mixed into a track's seed for the noise floor's second seed.
    static let secondSeed: UInt32 = 0x9E37_79B9

    /// One track's run and what it cost.
    struct Result {
        var id: String
        var run: DirectorTimeline.Run
        var row: Scorecard.Row
        /// Seconds making the features, zero for a kept cache, and running the director.
        var featureSeconds: Double
        var timelineSeconds: Double
    }

    /// The run of `track`, from its copy in `folder`, with its seed or the second one.
    static func run(
        _ track: CorpusManifest.Track, folder: URL, hash: String, secondSeed second: Bool = false
    ) throws -> Result {
        let file = try CorpusManifest.file(of: track, in: folder)
        let started = Date()
        let (cache, made) = try FeatureCache.cache(
            of: file, id: track.id, in: CorpusPaths.features(in: folder), hash: hash,
            framesPerSecond: framesPerSecond)
        let decoded = Date()
        let identity = try RealTrack.track(at: file)
        let seed = RealTrack.seed(identity) ^ (second ? secondSeed : 0)
        let run = DirectorTimeline.run(
            track: identity, seed: seed, map: cache.map, framesPerSecond: framesPerSecond,
            windows: track.windows
        ) { frame in frame <= cache.features.count ? cache.features[frame - 1] : nil }
        return Result(
            id: track.id, run: run, row: Scorecard.row(run),
            featureSeconds: made ? decoded.timeIntervalSince(started) : 0,
            timelineSeconds: Date().timeIntervalSince(decoded))
    }

    /// The runs of `tracks`, `width` at a time, in the manifest's order. The first error
    /// fails them all.
    static func runAll(
        _ tracks: [CorpusManifest.Track], folder: URL, hash: String, secondSeed: Bool = false,
        width: Int = max(ProcessInfo.processInfo.activeProcessorCount - 2, 1)
    ) throws -> [Result] {
        let results = Results(count: tracks.count)
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = width
        for (index, track) in tracks.enumerated() {
            queue.addOperation {
                results.set(
                    index,
                    Swift.Result {
                        try run(track, folder: folder, hash: hash, secondSeed: secondSeed)
                    })
            }
        }
        queue.waitUntilAllOperationsAreFinished()
        return try results.all()
    }

    /// Writes `result`'s files under `results/<id>/`.
    static func write(_ result: Result, to results: URL = CorpusPaths.results) throws {
        let folder = results.appendingPathComponent(result.id, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        func file(_ name: String, _ text: String) throws {
            try text.write(
                to: folder.appendingPathComponent(name, isDirectory: false), atomically: true,
                encoding: .utf8)
        }
        try file("causes.tsv", CauseLog.text(result.run.causes))
        try file("moments.tsv", FlaggedMoments.text(result.run.moments))
        try file("director-log.txt", result.run.log.joined(separator: "\n") + "\n")
        try file("timeline.tsv", result.run.recorder.rows.joined(separator: "\n") + "\n")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(result.row).write(
            to: folder.appendingPathComponent("scorecard.json", isDirectory: false),
            options: .atomic)
    }

    /// The runs' results, set from the queue's threads.
    private final class Results: @unchecked Sendable {
        // Every access holds `lock`.
        private let lock = NSLock()
        private var slots: [Swift.Result<Result, any Error>?]

        init(count: Int) { slots = Array(repeating: nil, count: count) }

        func set(_ index: Int, _ result: Swift.Result<Result, any Error>) {
            lock.withLock { slots[index] = result }
        }

        func all() throws -> [Result] {
            try lock.withLock { try slots.map { try $0!.get() } }
        }
    }
}
