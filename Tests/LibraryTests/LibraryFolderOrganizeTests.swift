import Darwin
import Foundation
import Testing

@testable import Library
@testable import Metadata

/// A temporary folder holding a `library` folder, and a file outside it, for Keep Files
/// Organized to rename in.
final class OrganizeFolders {
    let root: String
    /// The ledger of moves, an index of its own.
    let index: LibraryIndex

    init() throws {
        index = try craftedIndex([])
        root =
            FileManager.default.temporaryDirectory
            .appendingPathComponent("organize-\(UUID().uuidString)").path
        try FileManager.default.createDirectory(
            atPath: root + "/library", withIntermediateDirectories: true)
    }

    deinit { try? FileManager.default.removeItem(atPath: root) }

    var library: String { root + "/library" }

    /// A FLAC at `path`, relative to the root, tagged with `title`, track 1 of the album.
    @discardableResult
    func file(
        _ path: String, title: String, artist: String = "Artist", album: String = "Album",
        track: Int = 1
    ) throws -> String {
        let full = root + "/" + path
        try FileManager.default.createDirectory(
            atPath: (full as NSString).deletingLastPathComponent,
            withIntermediateDirectories: true)
        try taggedFLAC(tags: [
            "TITLE": title, "ARTIST": artist, "ALBUM": album, "TRACKNUMBER": "\(track)",
        ]).write(to: URL(fileURLWithPath: full, isDirectory: false))
        return full
    }

    func organize(_ paths: [String], _ calls: MoveCalls = MoveCalls()) -> FilesOrganized {
        moveToLayout(
            layoutMoves(paths, libraryFolder: library), libraryFolder: library,
            ledger: { self.index }, calls: calls)
    }
}

private func exists(_ path: String) -> Bool { FileManager.default.fileExists(atPath: path) }

@Test func aFileIsRenamedToItsLayoutInAnotherFolderAndItsEmptyFoldersGo() throws {
    let folders = try OrganizeFolders()
    let old = try folders.file("library/Old Artist/Old Album/song.flac", title: "Song")
    let result = folders.organize([old])
    let new = folders.library + "/Artist/Album/01 Song.flac"
    #expect(result.moved == [TrackMove(from: old, to: new)])
    #expect(exists(new))
    #expect(!exists(old))
    #expect(!exists(folders.library + "/Old Artist"))
    #expect(exists(folders.library))
    #expect(result.problemLines.isEmpty)
}

@Test func aFileAlreadyAtItsPathIsLeft() throws {
    let folders = try OrganizeFolders()
    let path = try folders.file("library/Artist/Album/01 Song.flac", title: "Song")
    let result = folders.organize([path])
    #expect(result.moved.isEmpty)
    #expect(result.inPlace == 1)
    #expect(exists(path))
}

@Test func aTakenNameSkipsTheFileAndListsIt() throws {
    let folders = try OrganizeFolders()
    let there = try folders.file("library/Artist/Album/01 Song.flac", title: "Other")
    let before = try Data(contentsOf: URL(fileURLWithPath: there, isDirectory: false))
    let old = try folders.file("library/Loose/song.flac", title: "Song")
    let planned = layoutMoves([old], libraryFolder: folders.library)
    let result = folders.organize([old])
    #expect(result.moved.isEmpty)
    #expect(result.problems == ["\(old): not moved, already in the library: \(there)"])
    #expect(planned.problems == result.problems)
    #expect(exists(old))
    #expect(try Data(contentsOf: URL(fileURLWithPath: there, isDirectory: false)) == before)
    #expect(exists(folders.library + "/Loose"))
}

@Test func twoFilesWithOnePathMoveTheFirstAndListTheSecond() throws {
    let folders = try OrganizeFolders()
    let one = try folders.file("library/a.flac", title: "Song")
    let two = try folders.file("library/b.flac", title: "Song")
    let new = folders.library + "/Artist/Album/01 Song.flac"
    let planned = layoutMoves([one, two], libraryFolder: folders.library)
    #expect(planned.moved == [TrackMove(from: one, to: new)])
    let result = folders.organize([one, two])
    #expect(result.moved == [TrackMove(from: one, to: new)])
    #expect(result.problems == ["\(two): not moved, already in the library: \(new)"])
    #expect(exists(two))
}

@Test func aFileOutsideTheLibraryFolderIsNeverMoved() throws {
    let folders = try OrganizeFolders()
    let outside = try folders.file("elsewhere/song.flac", title: "Song")
    let linked = folders.library + "/linked.flac"
    try FileManager.default.createSymbolicLink(atPath: linked, withDestinationPath: outside)
    let result = folders.organize([outside, linked])
    #expect(result.moved.isEmpty)
    #expect(result.outside == [outside, linked])
    #expect(exists(outside))
    #expect(result.problemLines.first == "\(outside) isn't inside the library folder")
}

@Test func coverArtKeepsTheOldFolderAndIsListed() throws {
    let folders = try OrganizeFolders()
    let old = try folders.file("library/Old/song.flac", title: "Song")
    let cover = folders.library + "/Old/cover.jpg"
    #expect(FileManager.default.createFile(atPath: cover, contents: Data("jpeg".utf8)))
    let result = folders.organize([old])
    #expect(result.moved.count == 1)
    #expect(exists(cover))
    #expect(exists(folders.library + "/Old"))
    #expect(result.keptFolders == [folders.library + "/Old"])
}

@Test func aFolderWithAudioLeftInItIsKeptAndNotListed() throws {
    let folders = try OrganizeFolders()
    let old = try folders.file("library/Old/song.flac", title: "Song")
    let stays = try folders.file("library/Old/stays.flac", title: "Stays")
    let result = folders.organize([old])
    #expect(result.moved.count == 1)
    #expect(exists(stays))
    #expect(result.keptFolders.isEmpty)
}

@Test func anotherVolumeSkipsTheFileRatherThanCopyIt() throws {
    let folders = try OrganizeFolders()
    let old = try folders.file("library/song.flac", title: "Song")
    var calls = MoveCalls()
    calls.renameExclusive = { _, _ in EXDEV }
    calls.rename = { _, _ in
        Issue.record("no plain rename after EXDEV")
        return 0
    }
    let result = folders.organize([old], calls)
    #expect(result.moved.isEmpty)
    #expect(result.problems.first?.contains("is on another volume") == true)
    #expect(exists(old))
}

@Test func aShareThatRefusesRenameExclGetsTheSameFallbackAsApprove() throws {
    let folders = try OrganizeFolders()
    let old = try folders.file("library/song.flac", title: "Song")
    var calls = MoveCalls()
    calls.renameExclusive = { _, _ in ENOTSUP }
    let result = folders.organize([old], calls)
    #expect(result.moved.map(\.to) == [folders.library + "/Artist/Album/01 Song.flac"])
    #expect(!exists(old))
}

@Test func theOrganizedMovesCarryStatsAndPlaylistsThroughTheMoveList() throws {
    let folders = try OrganizeFolders()
    let old = try folders.file("library/Old/song.flac", title: "Song")
    let index = try craftedIndex([Crafted(path: old, title: "Song").scanned])
    let id = try #require(try index.track(path: old)).id
    try index.recordPlay(old, at: 1_700_000_000)
    try index.setRating(4, trackIDs: [id])
    let playlist = try index.createPlaylist(named: "Mix")
    _ = try index.addToPlaylist(playlist, trackIDs: [id])

    let result = folders.organize([old])
    let carried = try index.importMoves(
        MoveList(moves: result.moved.map { ($0.from, $0.to) }))
    #expect(carried == MoveListImport(moved: 1))
    let new = try #require(result.moved.first?.to)
    #expect(try index.existingPathID(new) == id)
    #expect(try index.existingPathID(old) == nil)
    #expect(try index.playlistTrackIDs(playlist) == [id])
}

/// Whether the library folder's volume ignores case, as the temp directory's usually does.
private func ignoresCase(_ folder: String) -> Bool { pathconf(folder, _PC_CASE_SENSITIVE) == 0 }

@Test func oneBatchSpellsAFolderOneWayOnAVolumeThatIgnoresCase() throws {
    let folders = try OrganizeFolders()
    guard ignoresCase(folders.library) else { return }
    let one = try folders.file("library/a.flac", title: "One", artist: "Artist", track: 1)
    let two = try folders.file("library/b.flac", title: "Two", artist: "ARTIST", track: 2)
    let result = folders.organize([one, two])
    #expect(
        result.moved.map(\.to) == [
            folders.library + "/Artist/Album/01 One.flac",
            folders.library + "/Artist/Album/02 Two.flac",
        ])
    #expect(try FileManager.default.contentsOfDirectory(atPath: folders.library) == ["Artist"])
}

@Test func twoNamesTheVolumeHoldsToBeOneAreOneDestination() throws {
    let folders = try OrganizeFolders()
    guard ignoresCase(folders.library) else { return }
    let one = try folders.file("library/a.flac", title: "Song", artist: "Artist")
    let two = try folders.file("library/b.flac", title: "SONG", artist: "artist")
    let plan = layoutMoves([one, two], libraryFolder: folders.library)
    #expect(plan.moved.map(\.from) == [one])
    #expect(plan.problems.count == 1)
}

@Test func aFailedRenameRemovesTheFoldersItMadeForTheFile() throws {
    let folders = try OrganizeFolders()
    let old = try folders.file("library/song.flac", title: "Song")
    try FileManager.default.createDirectory(
        atPath: folders.library + "/Artist", withIntermediateDirectories: true)
    try Data().write(to: URL(fileURLWithPath: folders.library + "/Artist/kept.txt"))
    var calls = MoveCalls()
    calls.renameExclusive = { _, _ in EIO }
    let result = folders.organize([old], calls)
    #expect(result.moved.isEmpty)
    #expect(result.problems.count == 1)
    #expect(!exists(folders.library + "/Artist/Album"))
    #expect(exists(folders.library + "/Artist/kept.txt"))
    #expect(exists(old))
}

@Test func aFileReachedThroughALinkedSpellingOfTheFolderIsInPlace() throws {
    let folders = try OrganizeFolders()
    let path = try folders.file("library/Artist/Album/01 Song.flac", title: "Song")
    let linked = folders.root + "/linked"
    try FileManager.default.createSymbolicLink(
        atPath: linked, withDestinationPath: folders.library)
    let result = moveToLayout(
        layoutMoves([path], libraryFolder: linked), libraryFolder: linked,
        ledger: { folders.index }, calls: MoveCalls())
    #expect(result.inPlace == 1)
    #expect(result.problems.isEmpty)
    #expect(exists(path))
}

@Test func aPathSelectedTwiceCountsOnce() throws {
    let folders = try OrganizeFolders()
    let old = try folders.file("library/song.flac", title: "Song")
    let plan = layoutMoves([old, old], libraryFolder: folders.library)
    #expect(plan.moved.map(\.from) == [old])
    #expect(plan.problems.isEmpty)
}

@Test func aConfirmedPlanSkipsAFileWhoseTagsChangedSince() throws {
    let folders = try OrganizeFolders()
    let old = try folders.file("library/song.flac", title: "Song")
    let gone = try folders.file("library/gone.flac", title: "Gone", track: 2)
    let plan = layoutMoves([old, gone], libraryFolder: folders.library)
    try folders.file("library/song.flac", title: "Retitled")
    try FileManager.default.removeItem(atPath: gone)
    let result = moveToLayout(
        plan, libraryFolder: folders.library, checkingAgain: true, ledger: { folders.index },
        calls: MoveCalls())
    #expect(result.moved.isEmpty)
    #expect(
        result.problems == [
            "\(old): not moved, its tags changed after Organize Selected Files asked",
            "\(gone): not moved, it isn't there any more",
        ])
    #expect(exists(old))
    #expect(!exists(folders.library + "/Artist/Album/01 Retitled.flac"))
}

@Test func theCountTellsEachPathCheckedAndAStopLeavesTheRestUnread() throws {
    let folders = try OrganizeFolders()
    let paths = try (1...3).map {
        try folders.file("library/Loose/\($0).flac", title: "Song \($0)", track: $0)
    }
    var counts: [[Int]] = []
    let plan = layoutMoves(
        paths + [paths[0]], libraryFolder: folders.library,
        counted: { counts.append([$0, $1]) })
    #expect(plan.moved.count == 3)
    // A path named twice is checked but moves once.
    #expect(counts == [[1, 1], [2, 2], [3, 3], [4, 3]])
    counts = []
    let stopped = layoutMoves(
        paths, libraryFolder: folders.library, counted: { counts.append([$0, $1]) },
        stopped: { counts.count == 1 })
    #expect(stopped.moved.map(\.from) == [paths[0]])
    #expect(counts == [[1, 1]])
}

@Test func theRenamesTellEachFileBeforeItMovesAndTheirEnd() throws {
    let folders = try OrganizeFolders()
    let paths = try (1...2).map {
        try folders.file("library/Loose/\($0).flac", title: "Song \($0)", track: $0)
    }
    var told: [OrganizeProgress] = []
    _ = moveToLayout(
        layoutMoves(paths, libraryFolder: folders.library), libraryFolder: folders.library,
        ledger: { folders.index }, calls: MoveCalls(), progress: { told.append($0) })
    #expect(
        told == [
            OrganizeProgress(done: 0, total: 2, current: paths[0]),
            OrganizeProgress(done: 1, total: 2, current: paths[1]),
            OrganizeProgress(done: 2, total: 2, current: nil),
        ])
    #expect(told.map(\.left) == [2, 1, 0])
}

/// A large selection tells its progress about once each 1%, not once a file, and always the
/// first and the full count.
@Test func progressOnALargeSelectionIsToldAboutEachPercent() throws {
    let folders = try OrganizeFolders()
    let paths = (1...5000).map { folders.root + "/elsewhere/\($0).flac" }
    var counts: [Int] = []
    _ = layoutMoves(
        paths, libraryFolder: folders.library,
        counted: { checked, _ in
            counts.append(checked)
        })
    #expect(counts.count <= 102)
    #expect(counts.first == 1 && counts.last == 5000)
    var plan = FilesOrganized()
    plan.moved = paths.map {
        TrackMove(from: $0, to: folders.library + "/" + ($0 as NSString).lastPathComponent)
    }
    var told: [OrganizeProgress] = []
    _ = moveToLayout(
        plan, libraryFolder: folders.library, ledger: { folders.index }, calls: MoveCalls(),
        progress: { told.append($0) })
    #expect(told.count <= 103)
    #expect(told.first == OrganizeProgress(done: 0, total: 5000, current: paths[0]))
    #expect(told.last == OrganizeProgress(done: 5000, total: 5000, current: nil))
}

/// A selection longer than the reads ahead (ADR 0231) plans each file in its order: the moves,
/// the files in place, the unreadable ones and a destination two files share, each named as it
/// was when every file was read in turn.
@Test func aSelectionReadAheadIsPlannedInItsOrder() throws {
    let folders = try OrganizeFolders()
    let count = 2 * filesReadAtOnce * 4 + 5
    var paths: [String] = []
    var moved: [TrackMove] = []
    var problems: [String] = []
    for number in 1...count {
        let path = folders.library + "/Loose/\(number).flac"
        if number % 7 == 0 {
            try FileManager.default.createDirectory(
                atPath: folders.library + "/Loose", withIntermediateDirectories: true)
            try Data("not audio".utf8).write(to: URL(fileURLWithPath: path, isDirectory: false))
            problems.append("\(path): not moved, ")
        } else {
            // Every 5th takes the title of the one before, so it finds that one's path taken.
            let title = number % 5 == 0 ? "Song \(number - 1)" : "Song \(number)"
            try folders.file("library/Loose/\(number).flac", title: title, track: 1)
            let destination = folders.library + "/Artist/Album/01 \(title).flac"
            if number % 5 == 0 && (number - 1) % 7 != 0 {
                problems.append("\(path): not moved, already in the library: \(destination)")
            } else {
                moved.append(TrackMove(from: path, to: destination))
            }
        }
        paths.append(path)
    }
    let placed = try folders.file("library/Artist/Album/01 Placed.flac", title: "Placed")
    let outside = try folders.file("elsewhere/song.flac", title: "Elsewhere")
    let plan = layoutMoves(
        Array(paths[..<10]) + [placed, outside, paths[3]] + paths[10...],
        libraryFolder: folders.library)
    #expect(plan.moved == moved)
    #expect(plan.inPlace == 1)
    #expect(plan.outside == [outside])
    #expect(plan.problems.count == problems.count)
    for (found, expected) in zip(plan.problems, problems) {
        #expect(found.hasPrefix(expected), "\(found)")
    }

    // Confirmed later, with a file retitled and one gone in the second window of reads.
    let retitled = moved[moved.count - 3].from
    let gone = moved[moved.count - 2].from
    try folders.file(String(retitled.dropFirst(folders.root.count + 1)), title: "Retitled")
    try FileManager.default.removeItem(atPath: gone)
    let result = moveToLayout(
        plan, libraryFolder: folders.library, checkingAgain: true, ledger: { folders.index },
        calls: MoveCalls())
    #expect(result.moved == moved.filter { $0.from != retitled && $0.from != gone })
    #expect(
        Array(result.problems.suffix(2)) == [
            "\(retitled): not moved, its tags changed after Organize Selected Files asked",
            "\(gone): not moved, it isn't there any more",
        ])
}

/// A file read ahead before an earlier rename of the same confirmed plan put it at its path is
/// read again in its turn, as it was when each file was read in turn.
@Test func aFileAnEarlierRenamePutsInPlaceIsReadAgain() throws {
    let folders = try OrganizeFolders()
    let old = try folders.file("library/song.flac", title: "Song")
    let placed = folders.library + "/Artist/Album/01 Song.flac"
    var plan = FilesOrganized()
    plan.moved = [
        TrackMove(from: old, to: placed),
        TrackMove(from: placed, to: folders.library + "/Elsewhere/01 Song.flac"),
    ]
    let result = moveToLayout(
        plan, libraryFolder: folders.library, checkingAgain: true, ledger: { folders.index },
        calls: MoveCalls())
    #expect(result.moved == [plan.moved[0]])
    #expect(
        result.problems == [
            "\(placed): not moved, its tags changed after Organize Selected Files asked"
        ])
}
