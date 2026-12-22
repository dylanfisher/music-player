import CacheFolder
import Foundation
import Log
import Metadata

private let logger = moduleLogger()

/// Song maps kept on disk between launches, beside the spectrograms (ADR 0249), so a track
/// played before is mapped once: about 24 kB for ten minutes, and as much again for its deep
/// map (ADR 0274), which a stored map always has, and its sound layers (ADR 0279), under 2 kB,
/// and the names SoundAnalysis gives (ADR 0310), 28 kB, once they are read: a map is stored
/// when its deep map is made and again with its layers. A cache, not app state: a file that
/// can't be read or written is logged and the song mapped again. Least recently used goes
/// first once it holds more than `capacityBytes`, 200 MB. A map of an older revision of the
/// analysis stays until the file's map of this one is stored (ADR 0436). Safe to use from any
/// thread.
public final class SongMapStore: Sendable {
    /// About 2,500 maps of ten minutes, each about 80 kB with its deep map and its sound names
    /// (ADR 0310). A trim lists the folder's few thousand files once every 20 MB written, on a
    /// utility queue.
    static let capacityBytes = 200_000_000
    /// The revision of the analysis that makes the maps. Bump it whenever a change to the
    /// analysis changes a map's values: it is part of every key, so a map made by an older
    /// revision is never a hit. One up to `keptRevisions` older is handed on while the new one
    /// is made, if it still decodes (`olderMap`, ADR 0436); the rest age out under the trim.
    static let analysisRevision = 11
    /// How many revisions back an older map is looked for.
    static let keptRevisions = 3
    /// Bytes written between trims.
    static let trimEveryBytes = capacityBytes / 10

    private let folder: CacheFolder
    private let revision: Int
    var directory: URL { folder.directory }

    public convenience init(directory: URL) {
        self.init(
            directory: directory, capacityBytes: Self.capacityBytes,
            revision: Self.analysisRevision)
    }

    init(directory: URL, capacityBytes: Int, revision: Int) {
        self.revision = revision
        folder = CacheFolder(
            directory: directory, noun: "song map", capacityBytes: capacityBytes,
            trimEveryBytes: Self.trimEveryBytes, report: { logger.error("\($0)") })
    }

    /// The stored map of `path`, made from the file as `stamp` describes it, or nil.
    func map(path: String, stamp: FileStamp) -> SongMap? {
        decoded(key(path: path, stamp: stamp))
    }

    /// The newest map of `path` as `stamp` describes the file made by one of the
    /// `keptRevisions` revisions before this one, marked stale, or nil (ADR 0436). One that
    /// doesn't decode as a map of this revision does is discarded, as `map` discards one.
    func olderMap(path: String, stamp: FileStamp) -> SongMap? {
        for older in olderRevisions {
            guard var map = decoded(key(path: path, stamp: stamp, revision: older)) else {
                continue
            }
            map.stale = true
            return map
        }
        return nil
    }

    private var olderRevisions: [Int] {
        Array((max(revision - Self.keptRevisions, 1)..<revision).reversed())
    }

    private func decoded(_ key: [String]) -> SongMap? {
        guard let bytes = folder.data(key) else { return nil }
        do {
            let map = try PropertyListDecoder().decode(SongMap.self, from: bytes)
            guard map.deep != nil else {
                folder.discard(key, because: "has no deep map")
                return nil
            }
            return map
        } catch {
            folder.discard(key, because: "doesn't decode (\(error))")
            return nil
        }
    }

    /// Stores `map`, made from `path` as `stamp` describes the file, and removes the file's
    /// maps of older revisions, which it replaces (ADR 0436).
    func store(_ map: SongMap, path: String, stamp: FileStamp) {
        precondition(map.deep != nil, "a stored map has its deep map")
        precondition(!map.stale, "a stored map is of this revision")
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        do {
            folder.store(try encoder.encode(map), key(path: path, stamp: stamp), of: path)
        } catch {
            return folder.fail("can't encode the song map of \(path): \(error)")
        }
        for older in olderRevisions {
            folder.remove(key(path: path, stamp: stamp, revision: older))
        }
    }

    /// Removes the least recently used maps until the store is within its capacity, on the
    /// calling thread.
    func trim() { folder.trim() }

    /// The file for one map, named by a hash of the path and the file's stamp.
    func fileURL(path: String, stamp: FileStamp) -> URL {
        folder.fileURL(key(path: path, stamp: stamp))
    }

    private func key(path: String, stamp: FileStamp, revision: Int? = nil) -> [String] {
        [
            "\(revision ?? self.revision)", path, "\(stamp.sizeBytes)",
            "\(stamp.modifiedSeconds.bitPattern)",
        ]
    }
}
