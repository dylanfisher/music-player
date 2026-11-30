import Darwin
import Foundation
import Library
import Log
import Settings

private let logger = moduleLogger()

/// Held through each snapshot write, so two never run at once: the daily job, Back Up Now
/// and a restore's snapshot can come from different queues.
private let writing = NSLock()
/// How old a write's file has to be before another write takes it for one stopped partway,
/// rather than a write of another copy of the app still under way.
private let leftoverSeconds = 3600.0

/// A snapshot in the snapshot folder, as Settings lists it.
public struct SnapshotFile: Equatable, Sendable {
    let name: SnapshotName
    /// Its folder.
    public let url: URL
    /// The index's size on disk, compressed.
    public let bytes: Int
    /// When it was written, from the index's file.
    public let written: Date

    /// The local day it's of, `YYYY-MM-DD`.
    public var day: String { name.day }
    /// Whether a restore wrote it, of the index it replaced.
    public var isBeforeRestore: Bool { name.beforeRestoreTime != nil }
}

/// Writes the index as `YYYY-MM-DD/library.sqlite.gz` in `folder`, for the local day `date`
/// falls on, replacing that day's snapshot if there is one, or with `beforeRestore` under a
/// name of its own for that second, then deletes the snapshots rotation no longer keeps, and
/// returns the snapshot's folder (ADR 0142, 0226). The index is copied with `VACUUM INTO`, a
/// read, which leaves it as it was. The copy is compressed in a hidden folder of the write's
/// own, beside it go copies of the state and config files in `paths`, the config file's without
/// its secrets (ADR 0181), and only then is that folder renamed to the snapshot's name, so the
/// folder never holds a snapshot cut short under a snapshot's name. The day's earlier snapshot
/// is moved aside for that rename and deleted after it. When only the rotation fails, it throws
/// `SnapshotError.notRotated`, with the snapshot written.
@discardableResult
func writeSnapshot(
    of index: LibraryIndex, keeping paths: AppPaths, into folder: URL, on date: Date,
    beforeRestore: Bool = false, calendar: Calendar = .current
) throws -> URL {
    try writing.withLock {
        let name = SnapshotName(of: date, beforeRestore: beforeRestore, calendar: calendar)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try requireLocal(
            folder, isLocal: try folder.resourceValues(forKeys: [.volumeIsLocalKey]).volumeIsLocal)
        try removePartials(in: folder, olderThan: Date().addingTimeInterval(-leftoverSeconds))
        let partial = folder.appendingPathComponent(
            name.partialFolderName(UUID().uuidString), isDirectory: true)
        let snapshot = folder.appendingPathComponent(name.folderName, isDirectory: true)
        do {
            try FileManager.default.createDirectory(
                at: partial, withIntermediateDirectories: false)
            let copy = libraryFileURL(in: partial)
            try index.copy(to: copy)
            try GzipFile.compress(
                copy,
                to: partial.appendingPathComponent(SnapshotName.indexFileName, isDirectory: false))
            try FileManager.default.removeItem(at: copy)
            for part in SnapshotPart.allCases {
                guard let data = try keptCopy(of: part, at: part.liveFile(paths)) else { continue }
                try writePrivate(
                    data, to: partial.appendingPathComponent(part.fileName, isDirectory: false))
            }
            try replaceFolder(snapshot, with: partial, name: name)
        } catch {
            removeLeftover(partial)
            throw error
        }
        do {
            try rotateSnapshots(in: folder, calendar: calendar)
        } catch {
            throw SnapshotError.notRotated("\(error)")
        }
        return snapshot
    }
}

/// Renames the folder `partial` to `snapshot`, moving the folder there aside first and
/// deleting it after, as `rename(2)` doesn't replace a folder with files in it. When the
/// rename fails, the folder moved aside goes back.
private func replaceFolder(_ snapshot: URL, with partial: URL, name: SnapshotName)
    throws(SnapshotError)
{
    let aside = snapshot.deletingLastPathComponent().appendingPathComponent(
        name.partialFolderName(UUID().uuidString), isDirectory: true)
    let replacing = FileManager.default.fileExists(atPath: snapshot.path)
    if replacing { try rename(snapshot, to: aside) }
    do {
        try rename(partial, to: snapshot)
    } catch {
        if replacing {
            do {
                try rename(aside, to: snapshot)
            } catch let putBack {
                logger.error("the day's earlier snapshot is left at \(aside.path): \(putBack)")
            }
        }
        throw error
    }
    if replacing { removeLeftover(aside) }
}

/// What a snapshot keeps of `part`'s file at `url`: the state file as it is, the config file
/// without its secrets. Nil when there's no file, and for a config file that isn't a JSON
/// object, which is logged: its secrets can't be told from the rest, so none of it is copied.
private func keptCopy(of part: SnapshotPart, at url: URL) throws -> Data? {
    guard let data = try readIfThere(url) else { return nil }
    switch part {
    case .state: return data
    case .config:
        do {
            return Data(
                try ConfigSecrets.removed(from: String(decoding: data, as: UTF8.self)).utf8)
        } catch {
            logger.error("the snapshot keeps no copy of \(url.path), which doesn't read: \(error)")
            return nil
        }
    }
}

/// The snapshots in `folder`, the newest written first, and none while there is no folder.
/// Each is a folder named as a snapshot; anything else there is left out, and so is a
/// snapshot whose index's size or date can't be read, which is logged. The size and date are
/// the index's file's.
public func snapshots(in folder: URL) throws -> [SnapshotFile] {
    let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey]
    let kinds: Set<URLResourceKey> = [.isDirectoryKey, .isSymbolicLinkKey]
    let urls: [URL]
    do {
        urls = try FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: Array(kinds))
    } catch CocoaError.fileReadNoSuchFile {
        return []
    }
    return urls.compactMap { url in
        guard let name = SnapshotName(folderName: url.lastPathComponent) else { return nil }
        // A link isn't followed, so rotation never deletes in a folder elsewhere.
        do {
            let kind = try url.resourceValues(forKeys: kinds)
            guard kind.isDirectory == true, kind.isSymbolicLink == false else { return nil }
        } catch {
            logger.error("leaving out the snapshot \(url.path): \(error)")
            return nil
        }
        let snapshot = folder.appendingPathComponent(name.folderName, isDirectory: true)
        let index = snapshot.appendingPathComponent(SnapshotName.indexFileName, isDirectory: false)
        do {
            let values = try index.resourceValues(forKeys: keys)
            guard let bytes = values.fileSize, let written = values.contentModificationDate
            else { throw SnapshotError.file(index.path, "its size or date can't be read") }
            return SnapshotFile(name: name, url: snapshot, bytes: bytes, written: written)
        } catch {
            logger.error("leaving out the snapshot \(snapshot.path): \(error)")
            return nil
        }
    }
    .sorted { ($0.written, $0.name) > ($1.written, $1.name) }
}

/// Deletes the snapshots in `folder` that rotation no longer keeps, each its folder whole, and
/// only those: nothing else in the folder is touched.
private func rotateSnapshots(in folder: URL, calendar: Calendar) throws {
    let found = try snapshots(in: folder)
    let expired = Set(SnapshotRotation.expired(found.map(\.name), calendar: calendar))
    for snapshot in found where expired.contains(snapshot.name) {
        try removeSnapshotFolder(snapshot.url)
    }
}

/// What Finder leaves in a folder it shows, which a snapshot's folder may hold too.
private let finderFileName = ".DS_Store"

/// Deletes the snapshot's folder at `url`, or throws with nothing deleted when it holds a file
/// a snapshot doesn't, which is someone else's. The index's file goes after its copies, so a
/// delete that fails leaves no copy without its snapshot, and the folder by `rmdir`, which
/// refuses one with anything left in it.
private func removeSnapshotFolder(_ url: URL) throws {
    let known = SnapshotName.fileNames + [finderFileName]
    let others = try FileManager.default.contentsOfDirectory(atPath: url.path).filter {
        !known.contains($0)
    }
    guard others.isEmpty else {
        throw SnapshotError.file(
            url.path,
            "it holds files a snapshot doesn't (\(others.sorted().joined(separator: ", "))),"
                + " so it isn't deleted")
    }
    for file in known {
        try removeIfThere(url.appendingPathComponent(file, isDirectory: false))
    }
    guard Darwin.rmdir(url.path) == 0 else {
        throw SnapshotError.file(url.path, String(cString: strerror(errno)))
    }
}

/// Throws unless `folder` is on a local volume, as `isLocal` says (ADR 0142): a folder on a
/// network volume, a watched share's among them, is refused when the snapshot is written,
/// since Settings can't tell where a share is mounted.
func requireLocal(_ folder: URL, isLocal: Bool?) throws(SnapshotError) {
    guard isLocal == true else { throw .networkFolder(folder.path) }
}

/// Deletes the folders in `folder` that writes stopped partway left, last changed before
/// `cutoff`, each whole.
func removePartials(in folder: URL, olderThan cutoff: Date) throws {
    for name in try FileManager.default.contentsOfDirectory(atPath: folder.path)
    where SnapshotName.isPartial(name) {
        let url = folder.appendingPathComponent(name, isDirectory: true)
        guard let changed = try modificationDate(url), changed < cutoff else { continue }
        try removeIfThere(url)
    }
}

/// When the file at `url` last changed, or nil when it's gone, as another copy's write
/// deletes its own between a listing and this read.
func modificationDate(_ url: URL) throws -> Date? {
    do {
        return try url.resourceValues(forKeys: [.contentModificationDateKey])
            .contentModificationDate
    } catch CocoaError.fileReadNoSuchFile, CocoaError.fileNoSuchFile {
        return nil
    }
}

/// Deletes the writer's own folder at `url`, logging a failure, which leaves a folder the next
/// write deletes.
private func removeLeftover(_ url: URL) {
    do {
        try removeIfThere(url)
    } catch {
        logger.error("couldn't delete \(url.path): \(error)")
    }
}
