import Foundation
import Testing

@testable import Library
@testable import Metadata

/// Writes a FLAC at `path` of the album "Album" by "Artist", tagged with the Discogs release
/// `release`, nil for none.
@discardableResult
private func write(
    _ path: String, title: String, track: Int = 1, release: String?, date: String? = nil,
    catalog: String? = nil
) throws -> String {
    var tags = ["TITLE": title, "ARTIST": "Artist", "ALBUM": "Album", "TRACKNUMBER": "\(track)"]
    tags[DiscogsKey.releaseID] = release
    tags["DATE"] = date
    tags["CATALOGNUMBER"] = catalog
    try FileManager.default.createDirectory(
        atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
    try taggedFLAC(tags: tags).write(to: URL(fileURLWithPath: path, isDirectory: false))
    return path
}

private func exists(_ path: String) -> Bool { FileManager.default.fileExists(atPath: path) }

@Test func aReleasesFolderCanEndWithItsYearCatalogNumberOrId() {
    var tags = TrackTags()
    tags.title = "Song"
    tags.artist = "Artist"
    tags.album = "R.E.G."
    tags.trackNumber = 1
    #expect(releaseSuffixes(tags).isEmpty)
    tags.custom[DiscogsKey.releaseID] = " 77 "
    tags.date = "2013-05-01"
    tags.catalogNumber = "PRB/001"
    #expect(releaseSuffixes(tags) == [" (2013)", " (PRB_001)", " (77)"])
    #expect(
        libraryFolderPath(for: tags, of: "/in/x.flac", apart: " (2013)")
            == "Artist/R.E.G (2013)/01 Song.flac")
    tags.date = "May 2013"
    tags.catalogNumber = nil
    #expect(releaseSuffixes(tags) == [" (77)"])
    tags.album = String(repeating: "a", count: 300)
    let folder = libraryFolderPath(for: tags, of: "/in/x.flac", apart: " (77)")
        .split(separator: "/")[1]
    #expect(folder.utf8.count == 255)
    #expect(folder.hasSuffix("a (77)"))
}

@Test func anAlbumWhoseFolderHoldsAnotherReleaseGoesToAFolderOfItsOwn() throws {
    let folders = try MoveFolders()
    let other = try write(
        folders.library + "/Artist/Album/01 First.flac", title: "First", release: "99")
    try write(folders.staging + "/job-7/01.flac", title: "First", release: "77", date: "2013")
    try write(
        folders.staging + "/job-7/02.flac", title: "Second", track: 2, release: "77",
        date: "2013")
    let moved = [
        folders.library + "/Artist/Album (2013)/01 First.flac",
        folders.library + "/Artist/Album (2013)/02 Second.flac",
    ]
    #expect(try folders.moveIn() == moved)
    #expect(moved.allSatisfy(exists))
    #expect(exists(other))
}

@Test func aYearsFolderThatHoldsAnotherReleaseGivesWayToTheCatalogNumbers() throws {
    let folders = try MoveFolders()
    try write(folders.library + "/Artist/Album/01 First.flac", title: "First", release: "98")
    try write(
        folders.library + "/Artist/Album (2013)/01 First.flac", title: "First", release: "99")
    for (name, title, track) in [("01.flac", "First", 1), ("02.flac", "Second", 2)] {
        try write(
            folders.staging + "/job-7/" + name, title: title, track: track, release: "77",
            date: "2013", catalog: "CAT 1")
    }
    #expect(
        try folders.moveIn() == [
            folders.library + "/Artist/Album (CAT 1)/01 First.flac",
            folders.library + "/Artist/Album (CAT 1)/02 Second.flac",
        ])
}

@Test func anUpgradesOldFilesArentAnotherReleaseInItsFolder() throws {
    let folders = try MoveFolders()
    let old = try write(
        folders.library + "/Artist/Album/01 First.mp3", title: "First", release: "99")
    for (name, title, track) in [("01.flac", "First", 1), ("02.flac", "Second", 2)] {
        try write(
            folders.staging + "/job-7/" + name, title: title, track: track, release: "77",
            date: "2013")
    }
    #expect(
        try folders.mover().destinations(
            folder: "job-7", files: try folders.files(), replacing: [old])
            == folders.destinations)
    #expect(
        try folders.mover().moveIn(
            job: 7, release: 77, folder: "job-7", files: try folders.files(), old: [old],
            ledger: folders.index) == folders.destinations)
}

@Test func aTakenDestinationSaysWhatHoldsIt() throws {
    let folders = try MoveFolders()
    let first = folders.destinations[0]
    let second = folders.destinations[1]
    try write(first, title: "First", release: "77")
    try write(second, title: "Second", track: 2, release: nil)
    try write(folders.staging + "/job-7/01.flac", title: "First", release: "77")
    try write(folders.staging + "/job-7/02.flac", title: "Second", track: 2, release: "77")
    let refusal = MoveRefusal.taken([
        TakenPath(path: first, by: .sameRelease("77")), TakenPath(path: second, by: .noRelease),
    ])
    #expect(throws: refusal) { try folders.moveIn() }
    #expect(
        refusal.description
            == "\(first) is already in the library, tagged as this release, Discogs release 77,"
            + " and isn't a file this download replaces; \(second) is already in the library,"
            + " with no Discogs release in its tags")
    #expect(
        MoveRefusal.taken([TakenPath(path: first, by: .anotherRelease("99"))]).description
            == "\(first) is already in the library, tagged as another release of the album,"
            + " Discogs release 99")
}

@Test func organizeKeepsApartTwoReleasesOfOneTitle() throws {
    let folders = try OrganizeFolders()
    let one = try write(folders.library + "/a.flac", title: "Song", release: "1", date: "2013")
    let two = try write(folders.library + "/b.flac", title: "Song", release: "2", date: "2015")
    let moves = [
        TrackMove(from: one, to: folders.library + "/Artist/Album/01 Song.flac"),
        TrackMove(from: two, to: folders.library + "/Artist/Album (2015)/01 Song.flac"),
    ]
    #expect(layoutMoves([one, two], libraryFolder: folders.library).moved == moves)
    let result = moveToLayout(
        layoutMoves([one, two], libraryFolder: folders.library), libraryFolder: folders.library,
        checkingAgain: true, ledger: { folders.index }, calls: MoveCalls())
    #expect(result.moved == moves)
    #expect(result.problems.isEmpty)

    // Each stays where it went, the second though the plain folder would take it alone.
    try FileManager.default.removeItem(atPath: moves[0].to)
    let again = layoutMoves([moves[1].to], libraryFolder: folders.library)
    #expect(again.moved.isEmpty)
    #expect(again.inPlace == 1)
}

@Test func aFolderTwoReleasesShareKeepsBoth() throws {
    let folders = try OrganizeFolders()
    let one = try write(
        folders.library + "/Artist/Album/01 Song.flac", title: "Song", release: "1",
        date: "2013")
    let two = try write(
        folders.library + "/Artist/Album/02 old name.flac", title: "Other", track: 2,
        release: "2", date: "2015")
    let plan = layoutMoves([one, two], libraryFolder: folders.library)
    #expect(plan.inPlace == 1)
    #expect(
        plan.moved == [
            TrackMove(from: two, to: folders.library + "/Artist/Album/02 Other.flac")
        ])
}
