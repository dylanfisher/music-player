import Foundation
import Library

/// The library album a download queued as a new album would replace (ADR 0169).
package enum ReplacedAlbum: Equatable, Sendable {
    /// No album of the library is the release's.
    case none
    /// The one album that is, found by its tracks' release id, else by `byName`, its album
    /// artist and title.
    case album(DiscogsAlbum, byName: Bool)
    /// `count` albums are, so none is chosen.
    case several(count: Int, byName: Bool)
}

/// The album of `albums` a download of the release `release`, `artist` - `title` as the service
/// names it, replaces: the one whose every track carries the release id, else the one whose
/// album artist and title fold as the release's do, by the key the matcher compares by but
/// keeping edition words: a deluxe edition is not the album it extends, and a match sends the
/// old files to the Trash.
package func libraryAlbum(
    replacedBy release: Int, artist: String, title: String, among albums: [DiscogsAlbum]
) -> ReplacedAlbum {
    libraryAlbum(replacedBy: release, artist: artist, title: title, among: KeyedAlbums(albums))
}

/// `libraryAlbum(replacedBy:artist:title:among:)` among albums whose keys are made already.
package func libraryAlbum(
    replacedBy release: Int, artist: String, title: String, among keyed: KeyedAlbums
) -> ReplacedAlbum {
    let id = String(release)
    let tagged = keyed.albums.filter { album in
        !album.tracks.isEmpty && album.tracks.allSatisfy { $0.releaseID == id }
    }
    if let found = chosen(tagged, byName: false) { return found }
    let artistKey = CatalogKey.matchKey(artist)
    let titleKey = CatalogKey.matchKey(title)
    guard !artistKey.isEmpty, !titleKey.isEmpty else { return .none }
    let named = keyed.albums.indices.filter { index in
        keyed.titleKeys[index] == titleKey && keyed.artistKeys[index] == artistKey
    }
    return chosen(named.map { keyed.albums[$0] }, byName: true) ?? .none
}

/// Albums with the keys `libraryAlbum` compares their title and artist by.
package struct KeyedAlbums: Sendable {
    package let albums: [DiscogsAlbum]
    let titleKeys: [String]
    let artistKeys: [String?]

    init(_ albums: [DiscogsAlbum]) {
        self.albums = albums
        titleKeys = albums.map { CatalogKey.matchKey($0.title) }
        artistKeys = albums.map { $0.artist.map { CatalogKey.matchKey($0) } }
    }
}

/// The library's albums and their keys for the Approve plans of a run of jobs, as Approve Safe
/// Matches Automatically approves them one after another (ADR 0231): read once, and again only
/// once the index has changed since, as an import changes it. Its own connection only reads,
/// so its `changeStamp` moves only with another connection's commit.
/// Every field is guarded by `lock`.
package final class LibraryAlbums: @unchecked Sendable {
    package let databaseURL: URL
    private let lock = NSLock()
    private var index: LibraryIndex?
    private var stamp: [Int]?
    private var keyed: KeyedAlbums?
    /// How many times the albums were read, for the tests.
    private var readCount = 0

    package init(databaseURL: URL) {
        self.databaseURL = databaseURL
    }

    /// The albums as the index has them now. Reads the index, so call it off the main thread.
    package func current() throws -> KeyedAlbums {
        try lock.withLock {
            let index = try self.index ?? LibraryIndex(at: databaseURL)
            self.index = index
            // Before the read, so a commit during it has the next call read again.
            let now = try index.changeStamp()
            if let keyed, now == stamp { return keyed }
            let read = KeyedAlbums(try index.discogsAlbums())
            (keyed, stamp) = (read, now)
            readCount += 1
            return read
        }
    }

    var reads: Int { lock.withLock { readCount } }
}

private func chosen(_ albums: [DiscogsAlbum], byName: Bool) -> ReplacedAlbum? {
    switch albums.count {
    case 0: nil
    case 1: .album(albums[0], byName: byName)
    default: .several(count: albums.count, byName: byName)
    }
}
