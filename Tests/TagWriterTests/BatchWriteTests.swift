import Darwin
import Foundation
import Testing

@testable import Metadata
@testable import TagWriter

private let titleEdit = TagEdit(values: [.title: "Edited"])

/// One file of each container whose tags have room for the title, each in a folder of its own.
private func batch() throws -> [URL] {
    try [Sample.flac, .mp4, .mp3v23, .mp3v24, .aiffV24, .wavID3].map(paddedCopy)
}

/// A batch stopped after each step of its writes in place, as a crash there would: the next
/// call leaves every file as it was or as edited, never torn, with nothing unconfirmed, and
/// undo puts every edited file back (ADR 0108).
@Test(arguments: BatchStep.allCases)
func aBatchCrashedAfterEachStepIsPutRight(_ step: BatchStep) throws {
    let urls = try batch()
    let originals = try urls.map { try Data(contentsOf: $0) }
    var crashing = scratchWriter()
    crashing.faults.crashAfter = step
    let crashed = crashing.write(titleEdit, to: urls.map(\.path))
    #expect(crashed.changed.isEmpty, "\(step)")

    let writer = TagWriter(journal: crashing.journal)
    let recovered = writer.recoverInterrupted()
    #expect(recovered.failures == [], "\(step)")
    #expect(recovered.changed == [], "nothing was torn: \(step)")
    #expect(try markers(writer).isEmpty, "\(step)")
    let edited = try urls.map { try tags($0).title == "Edited" }
    let expected: [Bool] =
        switch step {
        case .journaled: urls.map { _ in false }
        case .firstWritten: urls.indices.map { $0 == 0 }
        case .written, .flushed, .firstConfirmed: urls.map { _ in true }
        }
    #expect(edited == expected, "\(step)")
    for (url, original) in zip(urls, originals) where try tags(url).title != "Edited" {
        #expect(try Data(contentsOf: url) == original, "\(step): \(url.lastPathComponent)")
    }

    let undone = writer.undoLast()
    #expect(undone.failures == [], "\(step)")
    #expect(Set(undone.changed) == Set(zip(urls, edited).filter(\.1).map(\.0.path)), "\(step)")
    #expect(try urls.map { try Data(contentsOf: $0) } == originals, "\(step)")
    for url in urls { #expect(try leftoverTemps(for: url.path).isEmpty, "\(step)") }
}

/// A crash part way through every write of a batch: each file is put back from the journal.
@Test func aBatchTornByACrashIsPutBack() throws {
    let urls = try batch()
    let originals = try urls.map { try Data(contentsOf: $0) }
    var crashing = scratchWriter()
    crashing.faults.tornWriteBytes = 1
    _ = crashing.write(titleEdit, to: urls.map(\.path))
    #expect(try urls.map { try Data(contentsOf: $0) } != originals, "torn")

    let writer = TagWriter(journal: crashing.journal)
    expectChanged(writer.recoverInterrupted(), urls)
    #expect(try urls.map { try Data(contentsOf: $0) } == originals)
    #expect(try markers(writer).isEmpty)
    #expect(writer.undoLast().nothingToUndo)
}

/// A batch in place flushes the drive's cache twice, however many files it writes: once for
/// the journal before the first write, once for the music files after the last (ADR 0108).
@Test func aBatchInPlaceFlushesTheDriveTwice() throws {
    let urls = try batch()
    var journal = TagUndoJournal(dataDirectory: scratchFolder())
    let journalFlushes = FlushCount()
    journal.driveFlushed = { journalFlushes.add() }
    var writer = TagWriter(journal: journal)
    let calls = FileCalls(&writer)
    expectChanged(writer.write(titleEdit, to: urls.map(\.path)), urls)
    #expect(journalFlushes.count == 1)
    #expect(calls.all.filter { $0 == .flushDrive }.count == 1, "one volume")
    #expect(calls.all.filter { $0 == .flush }.count == urls.count, "each write's fsync")
}

/// The writes of a batch run four at a time; the journal steps around them don't (ADR 0108).
@Test func aBatchWritesFourFilesAtOnce() throws {
    let urls = try (0..<8).map { _ in try Sample.flac.copy() }
    var writer = scratchWriter()
    let inFlight = InFlight()
    writer.faults.beforeReplacing = { _, _ in
        inFlight.enter()
        Thread.sleep(forTimeInterval: 0.05)
        inFlight.leave()
    }
    expectChanged(writer.write(titleEdit, to: urls.map(\.path)), urls)
    #expect(inFlight.most == 4)
    for url in urls { #expect(try tags(url).title == "Edited") }
}

/// A full disk during a chunk's writes stops the batch after the chunk, as after any file:
/// the chunk's other files are written, the next chunk's aren't.
@Test func aFullDiskInAChunkStopsTheBatchAfterIt() throws {
    let urls = try (0...chunkFiles).map { _ in try Sample.flac.copy() }
    var writer = scratchWriter()
    let first = urls[0].path
    writer.faults.beforeReplacing = { path, _ in
        guard path == first else { return }
        throw TagWriteError(path: path, kind: .diskFull, detail: "the disk is full")
    }
    let report = writer.write(titleEdit, to: urls.map(\.path))
    #expect(report.failures.map(\.kind) == [.diskFull])
    #expect(report.changed == urls[1..<chunkFiles].map(\.path))
    #expect(report.notWritten == [urls[chunkFiles].path])
    #expect(try tags(urls[0]).title != "Edited")
}

/// Files that fail before they're written take their records out of the edit, which can leave
/// its folder empty and gone; the files after them are still journaled and written.
@Test(arguments: [true, false])
func filesAfterOnesThatFailFirstAreStillWritten(_ inPlace: Bool) throws {
    let failing = inPlace ? chunkFiles : 1
    let urls = try (0...failing).map { _ in try Sample.flac.copy() }
    let refused = Set(urls.prefix(failing).map(\.path))
    var writer = scratchWriter()
    writer.faults.writesInPlace = inPlace
    writer.faults.beforeReplacing = { path, _ in
        if refused.contains(path) { throw POSIXError(.EIO) }
    }
    let report = writer.write(titleEdit, to: urls.map(\.path))
    #expect(report.failures.map(\.kind) == Array(repeating: .writeFailed, count: failing))
    #expect(report.changed == [urls[failing].path])
    #expect(report.notWritten == [])
    #expect(try tags(urls[failing]).title == "Edited")
    expectChanged(writer.undoLast(), [urls[failing]])
}

/// A path named twice in a batch is written once.
@Test func aPathNamedTwiceIsWrittenOnce() throws {
    let url = try Sample.flac.copy()
    let original = try Data(contentsOf: url)
    let writer = scratchWriter()
    expectChanged(writer.write(titleEdit, to: [url.path, url.path]), [url])
    #expect(try tags(url).title == "Edited")
    expectChanged(writer.undoLast(), [url])
    #expect(try Data(contentsOf: url) == original)
}

/// A batch lists each folder once for the temp files earlier writes left, and removes each
/// file's (ADR 0108).
@Test func aBatchListsEachFolderOnce() throws {
    let folder = scratchFolder()
    let urls = try (1...3).map { track in
        let url = folder.appendingPathComponent("\(track).flac")
        try FileManager.default.moveItem(at: try Sample.flac.copy(), to: url)
        let leftover = folder.appendingPathComponent(".\(track).flac.0123456789abcdef.tagwrite")
        try Data("left by a crash".utf8).write(to: leftover)
        return url
    }
    var writer = scratchWriter()
    let calls = FileCalls(&writer)
    expectChanged(writer.write(titleEdit, to: urls.map(\.path)), urls)
    #expect(calls.all.filter { $0 == .list }.count == 1)
    for url in urls { #expect(try leftoverTemps(for: url.path).isEmpty) }
}

/// The report carries what the reader read back from each file written, in place or through
/// the temp file, with the size and mtime the file had then, so the library can store it
/// without reading the file again unless it changed since (ADR 0108).
@Test(arguments: [true, false])
func aWriteReportsWhatItReadBack(_ fits: Bool) throws {
    let url = try Sample.flac.copy()
    let before = try identity(url)
    let title = fits ? "Edited" : String(repeating: "Long ", count: 20_000)
    let report = scratchWriter().write(TagEdit(values: [.title: title]), to: [url.path])
    expectChanged(report, [url])
    let after = try identity(url)
    #expect((after.inode == before.inode) == fits, "in place or through the temp file")
    let read = try readMetadata(at: url)
    let stamp = try #require(report.parsed[url.path])
    #expect(stamp.parsed.metadata == read.metadata)
    #expect(stamp.parsed.warnings == read.warnings)
    #expect(stamp.sizeBytes == after.size)
    #expect(stamp.modifiedNanoseconds == after.modifiedNanoseconds)
}

/// A batch counts each file read and each written, in order, the files written in place
/// once their chunk is read, so a save shows how far it's got (ADR 0108).
@Test func aBatchReportsItsProgressFileByFile() throws {
    let urls = try batch()
    let steps = Steps()
    let report = scratchWriter().write(titleEdit, to: urls.map(\.path)) { steps.append($0) }
    expectChanged(report, urls)
    let seen = steps.all
    #expect(seen.count == 2 * urls.count)
    #expect(seen.allSatisfy { $0.total == urls.count })
    #expect(zip(seen, seen.dropFirst()).allSatisfy { $0.fraction < $1.fraction })
    #expect(seen.last?.fraction == 1)
    // Every file of the chunk is read before the first is written.
    #expect(seen.first { $0.written > 0 }?.read == urls.count)
}

private final class Steps: @unchecked Sendable {
    // `values` is guarded by `lock`.
    private let lock = NSLock()
    private var values: [TagWriteProgress] = []

    func append(_ step: TagWriteProgress) { lock.withLock { values.append(step) } }
    var all: [TagWriteProgress] { lock.withLock { values } }
}

private final class FlushCount: @unchecked Sendable {
    // `value` is guarded by `lock`.
    private let lock = NSLock()
    private var value = 0

    func add() { lock.withLock { value += 1 } }
    var count: Int { lock.withLock { value } }
}

/// How many writes were under way at once, at most.
final class InFlight: @unchecked Sendable {
    // `now` and `peak` are guarded by `lock`.
    private let lock = NSLock()
    private var now = 0
    private var peak = 0

    func enter() {
        lock.withLock {
            now += 1
            peak = max(peak, now)
        }
    }

    func leave() { lock.withLock { now -= 1 } }
    var most: Int { lock.withLock { peak } }
    var current: Int { lock.withLock { now } }
}

/// Each file of a batch gets its own edit, in place or through the temp file, and one undo puts
/// them all back (ADR 0133): the Discogs tagger writes each track its own title.
@Test func aBatchWritesEachFileItsOwnEdit() throws {
    let urls = try batch() + [try Sample.mp4.copy()]
    let originals = try urls.map { try Data(contentsOf: $0) }
    let writer = scratchWriter()
    let edits = urls.enumerated().map { index, url in
        (path: url.path, edit: TagEdit(values: [.title: "Track \(index + 1)"]))
    }
    expectChanged(writer.write(edits), urls)
    #expect(try urls.map { try tags($0).title } == urls.indices.map { "Track \($0 + 1)" })

    let undone = writer.undoLast()
    #expect(undone.failures == [])
    #expect(Set(undone.changed) == Set(urls.map(\.path)))
    #expect(try urls.map { try Data(contentsOf: $0) } == originals)
    #expect(writer.undoLast().nothingToUndo, "one edit for the batch")
}

/// A batch reads and plans a few files at once (ADR 0234), and each file's result, a failure
/// among them, keeps its place: files that don't read fail as themselves, in the batch's order.
@Test func aBatchPlansFilesAtOnceAndKeepsTheirOrder() throws {
    let good = try batch() + batch()
    let broken = try (0..<2).map { index in
        let url = scratchFolder().appendingPathComponent("broken \(index).flac")
        try Data("not a flac".utf8).write(to: url)
        return url
    }
    let urls = Array(good[0..<3]) + [broken[0]] + Array(good[3..<9]) + [broken[1]] + good[9...]
    var writer = scratchWriter()
    let state = PreparesAtOnce()
    writer.faults.beforeWritingTemp = { _ in state.prepare() }
    let report = writer.write(titleEdit, to: urls.map(\.path))
    #expect(report.changed == good.map(\.path))
    #expect(report.failures.map(\.path) == broken.map(\.path))
    #expect(state.most > 1, "one file planned at a time")
    #expect(state.most <= preparesAtOnce)
}

/// The most plans under way at once, each held for a moment.
/// `running` and `most` are guarded by `lock`.
private final class PreparesAtOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var running = 0
    private var mostSeen = 0

    func prepare() {
        lock.withLock {
            running += 1
            mostSeen = max(mostSeen, running)
        }
        usleep(50_000)
        lock.withLock { running -= 1 }
    }

    var most: Int { lock.withLock { mostSeen } }
}

/// A file named twice under two spellings, the second 1 or 2 files after the first, which ends
/// a chunk: the second is planned after the first is written, so it's unchanged, as when files
/// were planned one at a time (ADR 0234).
@Test(arguments: [1, 2])
func aFileNamedTwiceIsPlannedAfterItsFirstWrite(_ apart: Int) throws {
    let broken = scratchFolder().appendingPathComponent("broken.flac")
    try Data("not a flac".utf8).write(to: broken)
    let chunk = try (0..<chunkFiles).map { _ in try paddedCopy(.flac) }
    let between = try (1..<apart).map { _ in try paddedCopy(.flac) }
    let last = chunk[chunkFiles - 1]
    let again =
        last.deletingLastPathComponent().path + "/./" + last.lastPathComponent
    // The broken file shifts the chunk's end into the middle of a group of plans.
    let paths = [broken.path] + chunk.map(\.path) + between.map(\.path) + [again]
    let report = scratchWriter().write(titleEdit, to: paths)
    #expect(report.failures.map(\.path) == [broken.path])
    #expect(report.changed == (chunk + between).map(\.path))
    #expect(report.unchanged == [again])
    #expect(try tags(last).title == "Edited")
}
