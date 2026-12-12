import CacheFolder
import Foundation
import Log
import Metadata

private let logger = moduleLogger()

/// Song maps kept on disk between launches, beside the spectrograms (ADR 0249), so a track
/// played before is mapped once: about 24 kB for ten minutes, and as much again for its deep
/// map (ADR 0274), which a stored map always has, as it has its sound layers (ADR 0279), under
/// 2 kB. A cache, not app state: a file
/// that can't be read or written is logged and the song mapped again. Least recently used goes
/// first once it holds more than `capacityBytes`. Safe to use from any thread.
public final class SongMapStore: Sendable {
    /// About 800 maps of ten minutes.
    static let capacityBytes = 20_000_000
    /// The revision of the analysis that makes the maps. Bump it whenever a change to the
    /// analysis changes a map's values: it is part of every key, so maps made by an older
    /// revision are never found and age out under the trim.
    static let analysisRevision = 2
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
        let key = key(path: path, stamp: stamp)
        guard let bytes = folder.data(key) else { return nil }
        do {
            let map = try PropertyListDecoder().decode(SongMap.self, from: bytes)
            guard map.deep != nil else {
                folder.discard(key, because: "has no deep map")
                return nil
            }
            guard map.layers != nil else {
                folder.discard(key, because: "has no sound layers")
                return nil
            }
            return map
        } catch {
            folder.discard(key, because: "doesn't decode (\(error))")
            return nil
        }
    }

    /// Stores `map`, made from `path` as `stamp` describes the file.
    func store(_ map: SongMap, path: String, stamp: FileStamp) {
        precondition(map.deep != nil, "a stored map has its deep map")
        precondition(map.layers != nil, "a stored map has its sound layers")
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        do {
            folder.store(try encoder.encode(map), key(path: path, stamp: stamp), of: path)
        } catch {
            folder.fail("can't encode the song map of \(path): \(error)")
        }
    }

    /// Removes the least recently used maps until the store is within its capacity, on the
    /// calling thread.
    func trim() { folder.trim() }

    /// The file for one map, named by a hash of the path and the file's stamp.
    func fileURL(path: String, stamp: FileStamp) -> URL {
        folder.fileURL(key(path: path, stamp: stamp))
    }

    private func key(path: String, stamp: FileStamp) -> [String] {
        ["\(revision)", path, "\(stamp.sizeBytes)", "\(stamp.modifiedSeconds.bitPattern)"]
    }
}
