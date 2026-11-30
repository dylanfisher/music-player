import Foundation
import Testing

@testable import Library
@testable import Snapshot

private func names(in folder: URL) throws -> [String] {
    try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted()
}

/// Snapshot, change the index, restore: the next launch's index has the snapshot's rows, the
/// one it replaced is kept aside, and the index before the restore is a snapshot too.
@Test func aRestoreRoundTrip() throws {
    let library = try SnapshotTestLibrary()
    let yesterday = Date().addingTimeInterval(-86_400)
    let snapshot = try writeSnapshot(
        of: library.index(), keeping: library.paths, into: library.snapshotFolder, on: yesterday)
    let before = try counts(library.index())
    try library.index().recordPlay(library.played, at: SnapshotTestLibrary.playedAt + 60)
    #expect(try counts(library.index()).plays == before.plays + 1)

    try prepareRestore(
        of: snapshot, paths: library.paths, snapshotFolder: library.snapshotFolder,
        now: Date())
    // Nothing is replaced until the next launch.
    #expect(try counts(library.index()).plays == before.plays + 1)
    let saved = try snapshots(in: library.snapshotFolder)
    #expect(saved.map(\.isBeforeRestore) == [true, false])
    #expect(saved[1].name == SnapshotName(of: yesterday))

    #expect(
        try applyPendingRestore(paths: library.paths)
            == .applied(snapshot.lastPathComponent))
    #expect(try counts(library.index()) == before)
    let left = try names(in: library.directory)
    #expect(left.contains { $0.hasPrefix("library.sqlite.replaced-") })
    #expect(!left.contains("restore.pending"))
    #expect(!left.contains { $0.hasPrefix("library.sqlite.restoring") })
    // A second launch has nothing to restore.
    #expect(try applyPendingRestore(paths: library.paths) == .none)

    // The index before the restore is a snapshot, with the play the restore undid.
    let unpacked = library.directory.appendingPathComponent("before-restore.sqlite")
    try GzipFile.decompress(indexFile(saved[0].url), to: unpacked)
    #expect(try counts(LibraryIndex(at: unpacked)).plays == before.plays + 1)
}

@Test func aDamagedSnapshotIsRefusedBeforeAnythingIsReplaced() throws {
    let library = try SnapshotTestLibrary()
    let snapshot = try writeSnapshot(
        of: library.index(), keeping: library.paths, into: library.snapshotFolder,
        on: Date().addingTimeInterval(-86_400))
    let whole = try Data(contentsOf: indexFile(snapshot))
    try whole.prefix(whole.count / 2).write(to: indexFile(snapshot))
    let before = try names(in: library.directory)
    let snapshotsBefore = try names(in: library.snapshotFolder)
    #expect(throws: SnapshotError.self) {
        try prepareRestore(
            of: snapshot, paths: library.paths,
            snapshotFolder: library.snapshotFolder, now: Date())
    }
    #expect(try names(in: library.directory) == before)
    #expect(try names(in: library.snapshotFolder) == snapshotsBefore)
    #expect(try applyPendingRestore(paths: library.paths) == .none)
}

@Test func aGzipOfSomethingElseIsRefusedAsDamaged() throws {
    let library = try SnapshotTestLibrary()
    let plain = library.directory.appendingPathComponent("notes.txt")
    try Data(String(repeating: "not a database ", count: 400).utf8).write(to: plain)
    let packed = library.snapshotFolder.appendingPathComponent(
        SnapshotName(of: Date().addingTimeInterval(-86_400)).folderName)
    try FileManager.default.createDirectory(at: packed, withIntermediateDirectories: true)
    try GzipFile.compress(plain, to: indexFile(packed))
    #expect {
        try prepareRestore(
            of: packed, paths: library.paths, snapshotFolder: library.snapshotFolder,
            now: Date())
    } throws: { error in
        if case SnapshotError.damaged = error { return true }
        return false
    }
    #expect(try applyPendingRestore(paths: library.paths) == .none)
}

/// Restoring the day's own snapshot: the index before the restore takes a name of its own, so
/// the day's snapshot is still the one restored, and Settings lists both.
@Test func aRestoreTheSameDayKeepsTheDaysSnapshot() throws {
    let library = try SnapshotTestLibrary()
    let now = Date()
    let today = try writeSnapshot(
        of: library.index(), keeping: library.paths, into: library.snapshotFolder, on: now)
    let before = try counts(library.index())
    try library.index().recordPlay(library.played, at: SnapshotTestLibrary.playedAt + 60)
    try prepareRestore(
        of: today, paths: library.paths, snapshotFolder: library.snapshotFolder,
        now: now.addingTimeInterval(1))
    let saved = try snapshots(in: library.snapshotFolder)
    #expect(saved.count == 2)
    #expect(saved.map(\.day) == [SnapshotName(of: now).day, SnapshotName(of: now).day])
    let daily = try #require(saved.first { !$0.isBeforeRestore })
    #expect(daily.url.lastPathComponent == today.lastPathComponent)
    let unpacked = library.directory.appendingPathComponent("daily.sqlite")
    try GzipFile.decompress(indexFile(today), to: unpacked)
    #expect(try counts(LibraryIndex(at: unpacked)) == before)
    _ = try applyPendingRestore(paths: library.paths)
    #expect(try counts(library.index()) == before)
}

@Test func onlyTheNewestSnapshotsBeforeARestoreAreKept() {
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    let names = (0..<5).map {
        SnapshotName(of: start.addingTimeInterval(Double($0) * 61), beforeRestore: true)
    }
    let daily = SnapshotName(of: start)
    #expect(
        Set(SnapshotRotation.expired(names + [daily])) == Set(names.prefix(2)))
}

/// A library with a restore prepared from yesterday's snapshot, after a play the restore takes
/// away, and the counts before that play.
private func preparedRestore() throws -> (SnapshotTestLibrary, (tracks: Int, plays: Int)) {
    let library = try SnapshotTestLibrary()
    let snapshot = try writeSnapshot(
        of: library.index(), keeping: library.paths, into: library.snapshotFolder,
        on: Date().addingTimeInterval(-86_400))
    let before = try counts(library.index())
    try library.index().recordPlay(library.played, at: SnapshotTestLibrary.playedAt + 60)
    try prepareRestore(
        of: snapshot, paths: library.paths, snapshotFolder: library.snapshotFolder,
        now: Date())
    return (library, before)
}

private struct Refused: Error {}

@Test func aRestoreWaitsWhileAnotherCopyHasTheIndexOpen() throws {
    let (library, before) = try preparedRestore()
    var other: IndexInUse? = try IndexInUse(databaseURL: library.databaseURL)
    #expect(
        try applyPendingRestore(paths: library.paths)
            == .waiting("another copy of the app has the library open"))
    #expect(try counts(library.index()).plays == before.plays + 1)
    other = nil
    _ = other
    #expect(try applyPendingRestore(paths: library.paths) != .none)
    #expect(try counts(library.index()) == before)
}

/// The move into place fails: the index goes back, and the restore waits for the next launch.
@Test func aFailedSwapPutsTheIndexBack() throws {
    let (library, before) = try preparedRestore()
    var moves = 0
    #expect(throws: Refused.self) {
        try applyPendingRestore(paths: library.paths) { from, to in
            moves += 1
            if moves == 1 { throw Refused() }
            try LibraryIndex.move(from, to: to)
        }
    }
    #expect(try counts(library.index()).plays == before.plays + 1)
    let left = try names(in: library.directory)
    #expect(!left.contains { $0.hasPrefix("library.sqlite.replaced-") })
    #expect(left.contains("restore.pending"))
    #expect(try applyPendingRestore(paths: library.paths) != .none)
    #expect(try counts(library.index()) == before)
}

/// When the index can't go back either, the error says where it is, for the app to quit on.
@Test func anIndexThatCantGoBackSaysWhereItIs() throws {
    let (library, _) = try preparedRestore()
    #expect {
        try applyPendingRestore(paths: library.paths) { _, _ in throw Refused() }
    } throws: { error in
        guard case SnapshotError.indexNotPutBack(let path, _) = error else { return false }
        return path.contains("library.sqlite.replaced-")
    }
}

/// A launch stopped between moving the index aside and the swap: the next one swaps, and
/// pruning keeps the index moved aside, the newest, over older ones.
@Test func aSwapStoppedPartwayFinishesAndKeepsTheMovedIndex() throws {
    let (library, before) = try preparedRestore()
    for stamp in ["2000-01-01", "2000-01-02", "2000-01-03"] {
        try Data("old".utf8).write(
            to: library.directory.appendingPathComponent("library.sqlite.replaced-\(stamp)"))
    }
    let moved = try LibraryIndex.moveAside(library.databaseURL, reason: "replaced", pruning: false)
    #expect(
        try applyPendingRestore(paths: library.paths) != .none)
    #expect(try counts(library.index()) == before)
    let replaced = try names(in: library.directory).filter {
        $0.hasPrefix("library.sqlite.replaced-") && !$0.hasSuffix("-wal") && !$0.hasSuffix("-shm")
    }
    #expect(replaced.count == LibraryIndex.keptUnreadableFiles)
    #expect(replaced.contains(moved.lastPathComponent))
    #expect(!replaced.contains("library.sqlite.replaced-2000-01-01"))
    #expect(try counts(LibraryIndex(at: moved)).plays == before.plays + 1)
}

/// A launch stopped after the swap, before deleting the marker: the restore was made.
@Test func aMarkerLeftAfterTheSwapReadsAsApplied() throws {
    let (library, before) = try preparedRestore()
    let restoring = URL(fileURLWithPath: library.databaseURL.path + ".restoring")
    try LibraryIndex.move(library.databaseURL, to: library.directory.appendingPathComponent("old"))
    try LibraryIndex.move(restoring, to: library.databaseURL)
    guard case .applied = try applyPendingRestore(paths: library.paths) else {
        Issue.record("not applied")
        return
    }
    #expect(!(try names(in: library.directory).contains("restore.pending")))
    #expect(try counts(library.index()) == before)
}

@Test func aMarkerWithNothingToRestoreSaysSoOnce() throws {
    let (library, _) = try preparedRestore()
    try FileManager.default.removeItem(atPath: library.databaseURL.path + ".restoring")
    try LibraryIndex.move(library.databaseURL, to: library.directory.appendingPathComponent("old"))
    #expect {
        try applyPendingRestore(paths: library.paths)
    } throws: { error in
        guard case SnapshotError.restoreMissing = error else { return false }
        return true
    }
    #expect(try applyPendingRestore(paths: library.paths) == .none)
}

/// The index's snapshot before the restore fails: the unpacked file goes too, and nothing waits.
@Test func aFailedSnapshotBeforeARestoreLeavesNothingPending() throws {
    let library = try SnapshotTestLibrary()
    let snapshot = try writeSnapshot(
        of: library.index(), keeping: library.paths, into: library.snapshotFolder,
        on: Date().addingTimeInterval(-86_400))
    // A file where the folder for the snapshot before the restore should be.
    let blocked = library.directory.appendingPathComponent("Blocked")
    try Data().write(to: blocked)
    #expect(throws: (any Error).self) {
        try prepareRestore(
            of: snapshot, paths: library.paths, snapshotFolder: blocked, now: Date())
    }
    let left = try names(in: library.directory)
    #expect(!left.contains { $0.hasPrefix("library.sqlite.restoring") })
    #expect(!left.contains("restore.pending"))
}

/// A second Restore… that fails takes the first's marker with it, so the next launch doesn't
/// say a restore was made.
@Test func aFailedSecondRestoreLeavesNoMarkerBehind() throws {
    let (library, before) = try preparedRestore()
    let damaged = library.snapshotFolder.appendingPathComponent(
        SnapshotName(of: Date().addingTimeInterval(-2 * 86_400)).folderName)
    try FileManager.default.createDirectory(at: damaged, withIntermediateDirectories: false)
    try Data("not gzip".utf8).write(to: indexFile(damaged))
    #expect(throws: SnapshotError.self) {
        try prepareRestore(
            of: damaged, paths: library.paths,
            snapshotFolder: library.snapshotFolder, now: Date())
    }
    #expect(!(try names(in: library.directory).contains("restore.pending")))
    #expect(try applyPendingRestore(paths: library.paths) == .none)
    #expect(try counts(library.index()).plays == before.plays + 1)
}

// What a restore reads and where it writes (ADR 0025, row 75).

/// Yesterday's snapshot of a fresh library, with its state and config copies.
private func yesterdaysSnapshot() throws -> (SnapshotTestLibrary, URL) {
    let library = try SnapshotTestLibrary()
    let snapshot = try writeSnapshot(
        of: library.index(), keeping: library.paths, into: library.snapshotFolder,
        on: Date().addingTimeInterval(-86_400))
    return (library, snapshot)
}

/// `prepareRestore` as the app calls it, but with `isLocal` and `unpackLimit` given.
private func restore(
    _ snapshot: URL, _ library: SnapshotTestLibrary, isLocal: Bool? = true,
    unpackLimit: Int = GzipFile.maxUnpackedBytes
) throws {
    try prepareRestore(
        of: snapshot, paths: library.paths, snapshotFolder: library.snapshotFolder, now: Date(),
        isLocal: { _ in isLocal }, unpackLimit: unpackLimit)
}

/// Expects nothing waiting for the next launch, and no unpacked file or copy left.
private func expectNothingPending(_ library: SnapshotTestLibrary) throws {
    #expect(!(try names(in: library.directory)).contains { $0.hasSuffix(".restoring") })
    #expect(try applyPendingRestore(paths: library.paths) == .none)
}

@Test func aSnapshotOnANetworkVolumeIsntRestored() throws {
    let (library, snapshot) = try yesterdaysSnapshot()
    for isLocal in [false, nil] {
        #expect(throws: SnapshotError.networkFolder(library.snapshotFolder.path)) {
            try restore(snapshot, library, isLocal: isLocal)
        }
    }
    try expectNothingPending(library)
}

/// A link in place of the snapshot's folder, or a link, a folder or a second name for another
/// file in place of its index or one of its copies, is refused before anything is read.
@Test func onlyRegularFilesWithOneNameAreRestored() throws {
    let (library, snapshot) = try yesterdaysSnapshot()
    let elsewhere = library.directory.appendingPathComponent("elsewhere", isDirectory: true)
    try FileManager.default.moveItem(at: snapshot, to: elsewhere)
    try FileManager.default.createSymbolicLink(at: snapshot, withDestinationURL: elsewhere)
    #expect(throws: SnapshotError.file(snapshot.path, "it isn't a folder, so it isn't restored")) {
        try restore(snapshot, library)
    }
    try FileManager.default.removeItem(at: snapshot)
    try FileManager.default.moveItem(at: elsewhere, to: snapshot)

    let index = indexFile(snapshot)
    let elsewhereIndex = library.directory.appendingPathComponent("elsewhere.sqlite.gz")
    try FileManager.default.moveItem(at: index, to: elsewhereIndex)
    try FileManager.default.createSymbolicLink(at: index, withDestinationURL: elsewhereIndex)
    #expect(
        throws: SnapshotError.file(
            index.path, "it isn't a regular file with one name, so it isn't restored")
    ) {
        try restore(snapshot, library)
    }
    try FileManager.default.removeItem(at: index)
    try FileManager.default.moveItem(at: elsewhereIndex, to: index)

    for part in SnapshotPart.allCases {
        let kept = snapshot.appendingPathComponent(part.fileName)
        let original = library.directory.appendingPathComponent("original-\(part).json")
        try FileManager.default.moveItem(at: kept, to: original)
        try FileManager.default.createSymbolicLink(at: kept, withDestinationURL: original)
        #expect(
            throws: SnapshotError.file(
                kept.path, "it isn't a regular file with one name, so it isn't restored")
        ) {
            try restore(snapshot, library)
        }
        try FileManager.default.removeItem(at: kept)
        try FileManager.default.linkItem(at: original, to: kept)
        #expect(
            throws: SnapshotError.file(
                kept.path, "it isn't a regular file with one name, so it isn't restored")
        ) {
            try restore(snapshot, library)
        }
        try FileManager.default.removeItem(at: original)
        try expectNothingPending(library)
    }
    try restore(snapshot, library)
}

/// A snapshot that unpacks past the cap is refused, and what it unpacked so far is deleted.
@Test func aSnapshotThatUnpacksPastTheCapIsRefused() throws {
    let (library, snapshot) = try yesterdaysSnapshot()
    let unpacked = library.directory.appendingPathComponent("unpacked.sqlite")
    try GzipFile.decompress(indexFile(snapshot), to: unpacked)
    let size = try #require(
        try FileManager.default.attributesOfItem(atPath: unpacked.path)[.size] as? Int)
    #expect(
        throws: SnapshotError.file(
            indexFile(snapshot).path, "it's too large: it unpacks to over \(size - 1) bytes")
    ) {
        try restore(snapshot, library, unpackLimit: size - 1)
    }
    try expectNothingPending(library)
    try restore(snapshot, library, unpackLimit: size)
}

/// Every file a restore makes or changes is in the app's data folder, which holds the config
/// file here too, or in the snapshot folder: none in the music, and none beside the snapshot
/// restored, which here is another folder.
@Test func aRestoreWritesOnlyInTheAppsFolders() throws {
    let (library, written) = try yesterdaysSnapshot()
    let other = library.directory.appendingPathComponent("Other", isDirectory: true)
    try FileManager.default.createDirectory(at: other, withIntermediateDirectories: false)
    let moved = other.appendingPathComponent(written.lastPathComponent, isDirectory: true)
    try FileManager.default.moveItem(at: written, to: moved)
    /// Each file under the library's folder, by its path from there, with its size and date.
    func listing() throws -> [String: [String]] {
        let walker = try #require(FileManager.default.enumerator(atPath: library.directory.path))
        var found: [String: [String]] = [:]
        while let path = walker.nextObject() as? String {
            let attributes = try FileManager.default.attributesOfItem(
                atPath: library.directory.path + "/" + path)
            found[path] = ["\(attributes[.size] ?? "")", "\(attributes[.modificationDate] ?? "")"]
        }
        return found
    }
    let before = try listing()
    try restore(moved, library)
    let changed = try listing().filter { before[$0.key] != $0.value }.map(\.key)
    #expect(!changed.isEmpty)
    let dataFolder = library.paths.dataDirectory.standardizedFileURL.path
    #expect(
        library.paths.configFile.deletingLastPathComponent().standardizedFileURL.path == dataFolder)
    for path in changed {
        let folder = (path as NSString).deletingLastPathComponent
        let snapshots = library.snapshotFolder.lastPathComponent
        #expect(
            folder.isEmpty || folder == snapshots || folder.hasPrefix(snapshots + "/"),
            "\(path) is outside the app's folders")
    }
}
