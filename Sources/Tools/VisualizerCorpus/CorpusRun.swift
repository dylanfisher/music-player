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

    /// A track ready to run: its copy, its cached features, what the app would hand the
    /// visualizer, and its seed.
    struct Loaded {
        var file: URL
        var cache: FeatureCache
        var identity: VisualizedTrack
        var seed: UInt32
        /// Seconds making the features, zero for a kept cache.
        var featureSeconds: Double
    }

    /// `track`, from its copy in `folder`, with its seed or the second one; its features made
    /// first if stale.
    static func load(
        _ track: CorpusManifest.Track, folder: URL, hash: String, secondSeed second: Bool = false
    ) throws -> Loaded {
        let file = try CorpusManifest.file(of: track, in: folder)
        let started = Date()
        let (cache, made) = try FeatureCache.cache(
            of: file, id: track.id, in: CorpusPaths.features(in: folder), hash: hash,
            framesPerSecond: framesPerSecond)
        let featureSeconds = made ? Date().timeIntervalSince(started) : 0
        let identity = try RealTrack.track(at: file)
        return Loaded(
            file: file, cache: cache, identity: identity,
            seed: RealTrack.seed(identity) ^ (second ? secondSeed : 0),
            featureSeconds: featureSeconds)
    }

    /// The run of `track`, from its copy in `folder`, with its seed or the second one.
    static func run(
        _ track: CorpusManifest.Track, folder: URL, hash: String, secondSeed second: Bool = false
    ) throws -> Result {
        try run(track, loaded: load(track, folder: folder, hash: hash, secondSeed: second))
    }

    /// The run of `track`, `loaded`.
    static func run(_ track: CorpusManifest.Track, loaded: Loaded) -> Result {
        let started = Date()
        let cache = loaded.cache
        let run = DirectorTimeline.run(
            track: loaded.identity, seed: loaded.seed, map: cache.map,
            framesPerSecond: framesPerSecond, windows: track.windows
        ) { frame in frame <= cache.features.count ? cache.features[frame - 1] : nil }
        return Result(
            id: track.id, run: run, row: Scorecard.row(run), featureSeconds: loaded.featureSeconds,
            timelineSeconds: Date().timeIntervalSince(started))
    }

    /// The runs of `tracks`, `width` at a time, in the manifest's order. The first error
    /// fails them all.
    static func runAll(
        _ tracks: [CorpusManifest.Track], folder: URL, hash: String, secondSeed: Bool = false,
        width: Int = max(ProcessInfo.processInfo.activeProcessorCount - 2, 1)
    ) throws -> [Result] {
        try eachTrack(tracks, width: width) {
            try run($0, folder: folder, hash: hash, secondSeed: secondSeed)
        }
    }

    /// The stack of each track's thread, as the app's frames' (ADR 0288): an operation queue's
    /// thread has 512 KB, which a debug build's director fills on a beat that changes the look.
    static let stackBytes = 8 << 20

    /// `body` over `tracks`, `width` at a time, each on a thread of its own with `stackBytes`,
    /// its values in the tracks' order. The first error fails them all.
    static func eachTrack<Value: Sendable>(
        _ tracks: [CorpusManifest.Track],
        width: Int = max(ProcessInfo.processInfo.activeProcessorCount - 2, 1),
        _ body: @escaping @Sendable (CorpusManifest.Track) throws -> Value
    ) throws -> [Value] {
        let results = Results<Value>(count: tracks.count)
        let slots = DispatchSemaphore(value: max(width, 1))
        let running = DispatchGroup()
        for (index, track) in tracks.enumerated() {
            slots.wait()
            running.enter()
            let thread = Thread {
                results.set(index, Swift.Result { try body(track) })
                slots.signal()
                running.leave()
            }
            thread.stackSize = stackBytes
            thread.start()
        }
        running.wait()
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

    /// The runs' values, set from the queue's threads.
    private final class Results<Value: Sendable>: @unchecked Sendable {
        // Every access holds `lock`.
        private let lock = NSLock()
        private var slots: [Swift.Result<Value, any Error>?]

        init(count: Int) { slots = Array(repeating: nil, count: count) }

        func set(_ index: Int, _ result: Swift.Result<Value, any Error>) {
            lock.withLock { slots[index] = result }
        }

        func all() throws -> [Value] {
            try lock.withLock { try slots.map { try $0!.get() } }
        }
    }
}
