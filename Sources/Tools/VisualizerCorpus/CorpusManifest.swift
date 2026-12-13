import Choreography
import Foundation

/// The corpus the quality rounds render (ADR 0273): each track, why it is in, what kind of
/// music it is, and the windows worth drawing. The owner confirmed the list, which is what
/// allows the read-only copies; the copies go in `CorpusPaths.folder`, named `<id>.<extension>`.
struct CorpusManifest: Codable, Equatable {
    /// The library folder the sources are under, read only.
    var sourceRoot: String
    var tracks: [Track]

    struct Track: Codable, Equatable {
        /// Short and unique, the file's name in the corpus folder and its results' folder.
        var id: String
        /// The file under `sourceRoot`.
        var source: String
        var why: String
        var character: Character
        /// The kinds the track is expected to read as (99v0d, ADR 0311), the first the one it
        /// should read most as: from the track's `why` and its genre, a hint the reading is
        /// reported beside, never a bar.
        var expectedReading: [TrackReading.Kind] = []
        var windows: [Window]
        /// The id of the track this one runs into without a gap, if any.
        var runsInto: String?

        /// The corpus copy's name.
        var fileName: String { id + "." + (source as NSString).pathExtension }
    }

    /// Which world's bands the scorecard holds a track to (rule 6).
    enum Character: String, Codable, CaseIterable {
        case calm, hard, mixed
    }

    struct Window: Codable, Equatable {
        var startSeconds: Double
        var seconds: Double
        var why: String
    }

    static func load(_ url: URL = CorpusPaths.manifest) throws -> CorpusManifest {
        let manifest = try JSONDecoder().decode(CorpusManifest.self, from: Data(contentsOf: url))
        let ids = manifest.tracks.map(\.id)
        guard Set(ids).count == ids.count else { throw CorpusError.badManifest("repeated ids") }
        for track in manifest.tracks {
            if let next = track.runsInto, !ids.contains(next) {
                throw CorpusError.badManifest("\(track.id) runs into \(next), which isn't listed")
            }
        }
        return manifest
    }

    /// The tracks `ids` names, in the manifest's order; all of them for nil.
    func tracks(_ ids: [String]?) throws -> [Track] {
        guard let ids else { return tracks }
        for id in ids where !tracks.contains(where: { $0.id == id }) {
            throw CorpusError.unknownTrack(id)
        }
        return tracks.filter { ids.contains($0.id) }
    }

    /// The copy of `track` in `folder`; a missing one fails.
    static func file(of track: Track, in folder: URL) throws -> URL {
        let url = folder.appendingPathComponent(track.fileName, isDirectory: false)
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw CorpusError.missingTrack(id: track.id, path: url.path)
        }
        return url
    }
}
