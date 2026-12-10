import Analysis
import Choreography
import Foundation

/// The second render lane (ADR 0273): what a sheets or full run needs of a track without its
/// music, for another Mac. Each track is its cached features and map, copied, and what the app
/// would hand the visualizer, as `<id>.track.json`; a music file is never in it. On the other
/// Mac, the renders read the lane in place of the corpus folder.
enum RenderLane {
    /// The track's identity as the lane keeps it.
    struct Identity: Codable, Equatable {
        var title: String
        var artist: String?
        var genre: String?
        var styles: String?
        /// The cache's base name, so the lane's files are found by the track's id alone.
        var cache: String

        var track: VisualizedTrack {
            VisualizedTrack(title: title, artist: artist, genre: genre, styles: styles)
        }
    }

    static func identityURL(_ id: String, in lane: URL) -> URL {
        lane.appendingPathComponent("\(id).track.json", isDirectory: false)
    }

    /// Copies `track`'s cache, made first if stale, and its identity from the corpus `folder`
    /// into `lane`, replacing any older copy of it.
    static func export(
        _ track: CorpusManifest.Track, folder: URL, hash: String, into lane: URL
    ) throws {
        let file = try CorpusManifest.file(of: track, in: folder)
        let features = CorpusPaths.features(in: folder)
        _ = try FeatureCache.cache(
            of: file, id: track.id, in: features, hash: hash,
            framesPerSecond: CorpusRun.framesPerSecond)
        let base = FeatureCache.baseName(track.id, stamp: try fileStamp(file.path), hash: hash)
        let manager = FileManager.default
        try manager.createDirectory(at: lane, withIntermediateDirectories: true)
        for name in try manager.contentsOfDirectory(atPath: lane.path)
        where name.hasPrefix(track.id + "-") || name == "\(track.id).track.json" {
            try manager.removeItem(at: lane.appendingPathComponent(name))
        }
        let (from, to) = (FeatureCache.urls(base, in: features), FeatureCache.urls(base, in: lane))
        try manager.copyItem(at: from.features, to: to.features)
        try manager.copyItem(at: from.map, to: to.map)
        let identity = try RealTrack.track(at: file)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(
            Identity(
                title: identity.title, artist: identity.artist, genre: identity.genre,
                styles: identity.styles, cache: base)
        ).write(to: identityURL(track.id, in: lane), options: .atomic)
    }

    /// `track` from `lane`, with its seed or the second one.
    static func load(_ track: CorpusManifest.Track, lane: URL, hash: String, secondSeed: Bool)
        throws -> CorpusRun.Loaded
    {
        let url = identityURL(track.id, in: lane)
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw CorpusError.missingTrack(id: track.id, path: url.path)
        }
        let identity = try JSONDecoder().decode(Identity.self, from: Data(contentsOf: url))
        let files = FeatureCache.urls(identity.cache, in: lane)
        let cache = try FeatureCache.read(features: files.features, map: files.map, hash: hash)
        return CorpusRun.Loaded(
            file: url, cache: cache, identity: identity.track,
            seed: RealTrack.seed(identity.track) ^ (secondSeed ? CorpusRun.secondSeed : 0),
            featureSeconds: 0)
    }
}
