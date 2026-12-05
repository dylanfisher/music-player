import Foundation
import Settings
import Testing

@testable import Fixtures
@testable import Library

/// The tags of every file the index has a track for.
private func indexedTags(_ library: TestLibrary) -> [(path: String, tags: FixtureTags)] {
    library.manifest.files.compactMap { file in
        let readable = file.malformation.map { $0 == .truncated || $0.isFieldLevel } ?? true
        guard readable, let tags = file.tags else { return nil }
        return (library.path(file), tags)
    }
}

@Test func tracksNarrowByEachPaneLeftToRight() throws {
    let library = try TestLibrary()
    _ = try library.scan()
    let index = try library.index()
    let tagged = indexedTags(library)
    let genre = try #require(try index.genres().first)
    let artist = try #require(try index.artists(TrackFilter(genre: genre.id)).first)
    let album = try #require(
        try index.albums(TrackFilter(genre: genre.id, artist: artist.id)).first)

    func paths(_ filter: TrackFilter) throws -> Set<String> {
        Set(try index.paths(ids: try index.trackIDs(filter, sortedBy: .path)).values)
    }
    #expect(
        try paths(TrackFilter(genre: genre.id))
            == Set(tagged.filter { $0.tags.genre == genre.name }.map(\.path)))
    #expect(
        try paths(TrackFilter(genre: genre.id, artist: artist.id))
            == Set(
                tagged.filter { $0.tags.genre == genre.name && $0.tags.artist == artist.name }
                    .map(\.path)))
    let all = try paths(TrackFilter(genre: genre.id, artist: artist.id, album: album.id))
    #expect(!all.isEmpty)
    #expect(
        all.allSatisfy { path in
            tagged.contains {
                $0.path == path && $0.tags.album == album.name && $0.tags.artist == artist.name
            }
        })
}

@Test func searchCombinesWithThePanes() throws {
    let library = try TestLibrary()
    _ = try library.scan()
    let index = try library.index()
    let genre = try #require(try index.genres().first)
    let inGenre = Set(try index.trackIDs(TrackFilter(genre: genre.id), sortedBy: .title))
    let rows = try index.rows(ids: Array(inGenre))
    let word = String(try #require(rows.compactMap(\.artist).first?.split(separator: " ").first))
    let searched = Set(try index.trackIDs(TrackFilter(search: word), sortedBy: .title))
    let both = Set(try index.trackIDs(TrackFilter(genre: genre.id, search: word), sortedBy: .title))
    #expect(!both.isEmpty)
    #expect(both == inGenre.intersection(searched))
}

@Test func rowsComeBackInTheOrderAsked() throws {
    let library = try TestLibrary()
    let before = Date().timeIntervalSince1970
    _ = try library.scan()
    let index = try library.index()
    let ids = try index.trackIDs(sortedBy: .title)
    let reversed = Array(ids.reversed().prefix(25))
    let rows = try index.rows(ids: reversed + [999_999])
    #expect(rows.map(\.id) == reversed)
    let file = try #require(
        library.manifest.files.first {
            $0.malformation == nil && $0.tags?.title != nil && $0.tags?.artist != nil
        })
    let row = try #require(try index.track(path: library.path(file)))
    #expect(row.title == file.tags?.title)
    #expect(row.artist == file.tags?.artist)
    #expect(row.album == file.tags?.album)
    #expect(row.sampleRateHz == file.audio?.sampleRateHz)
    #expect(row.durationSeconds > 0)
    #expect(
        row.addedSeconds >= before.rounded(.down)
            && row.addedSeconds <= Date().timeIntervalSince1970)
    #expect(try index.track(path: library.root + "/nothing.flac") == nil)
    #expect(try index.paths(ids: [row.id, 999_999]) == [row.id: library.path(file)])
}

@Test func dateAddedSurvivesARescanOfAChangedFile() throws {
    let library = try TestLibrary()
    _ = try library.scan()
    let index = try library.index()
    let file = try #require(library.manifest.files.first { $0.malformation == nil })
    let added = try #require(try index.track(path: library.path(file))).addedSeconds
    try FileManager.default.setAttributes(
        [.modificationDate: Date().addingTimeInterval(60)], ofItemAtPath: library.path(file))
    #expect(try library.scan().read == 1)
    #expect(try index.track(path: library.path(file))?.addedSeconds == added)
}

@Test func untitledTracksShowTheirFileName() throws {
    #expect(displayName("/Music/A/01 Intro.flac") == "01 Intro")
}

@Test func trackTotalsAddEachListedRowsSizeAndLength() throws {
    let library = try TestLibrary()
    _ = try library.scan()
    let index = try library.index()
    let ids = try index.trackIDs(sortedBy: .title)
    let rows = try index.rows(ids: ids)
    #expect(rows.contains { $0.sizeBytes > 0 && $0.durationSeconds > 0 })
    let totals = try index.trackTotals(ids: ids)
    #expect(totals.count == ids.count)
    #expect(totals.sizeBytes == rows.reduce(0) { $0 + $1.sizeBytes })
    let seconds = rows.reduce(0) { $0 + $1.durationSeconds }
    #expect(abs(totals.durationSeconds - seconds) < 0.001)
    // A playlist can list a track twice, and a removed track's ID adds nothing.
    let twice = try index.trackTotals(ids: [ids[0], ids[0], -1])
    #expect(twice.count == 2 && twice.sizeBytes == 2 * rows[0].sizeBytes)
    #expect(try index.trackTotals(ids: []) == TrackTotals())
}

@Test func ratingsListEachRatingTheTracksHaveOnce() throws {
    let library = try TestLibrary()
    _ = try library.scan()
    let index = try library.index()
    let ids = Array(try index.trackIDs(sortedBy: .title).prefix(4))
    #expect(ids.count == 4)
    #expect(try index.ratings(ids: ids) == [0])
    try index.setRating(3, trackIDs: [ids[0], ids[1]])
    try index.setRating(5, trackIDs: [ids[2]])
    #expect(try index.ratings(ids: [ids[0], ids[1]]) == [3])
    #expect(try index.ratings(ids: ids) == [0, 3, 5])
    #expect(try index.ratings(ids: [ids[2], -1]) == [5])
    #expect(try index.ratings(ids: []) == [])
}

/// Rows read for every count of ids up to two chunks come back whole, from one prepared
/// statement per padded size, not one per count.
@Test func rowsForEveryCountShareAFewStatements() throws {
    let library = try TestLibrary()
    _ = try library.scan()
    let index = try library.index()
    let all = try index.trackIDs(sortedBy: .title)
    let ids = (0..<(2 * inListSize + 3)).map { all[$0 % all.count] }
    let before = index.statements.count
    for count in [1, 2, 7, 8, 9, 63, 64, 65, 499, 500, 501, ids.count] {
        let asked = Array(ids.prefix(count))
        #expect(Set(try index.rows(ids: asked).map(\.id)) == Set(asked), "\(count)")
    }
    #expect(index.statements.count - before == inListSizes.count)
}

@Test func tracksAtPathsReadEachPathsRowInOrder() throws {
    let library = try TestLibrary()
    _ = try library.scan()
    let index = try library.index()
    let ids = Array(try index.trackIDs(sortedBy: .title).prefix(2))
    let paths = try index.paths(ids: ids)
    let asked = [
        try #require(paths[ids[1]]), "/not/in/the/index.flac", try #require(paths[ids[0]]),
    ]
    #expect(try index.tracks(atPaths: asked).map { $0?.id } == [ids[1], nil, ids[0]])
    #expect(try index.tracks(atPaths: []).isEmpty)
}

/// The albums are counted once each, however many of their tracks the list holds; a track with
/// no album adds none.
@Test func trackTotalsCountEachAlbumOnce() throws {
    let library = try TestLibrary()
    _ = try library.scan()
    let index = try library.index()
    let ids = try index.trackIDs(sortedBy: .title)
    let rows = try index.rows(ids: ids)
    let albums = Set(rows.compactMap(\.albumID))
    #expect(albums.count > 1)
    #expect(try index.trackTotals(ids: ids + ids).albumCount == albums.count)
    let first = try #require(rows.first { $0.albumID != nil }?.albumID)
    let tracks = rows.filter { $0.albumID == first }.map(\.id)
    #expect(tracks.count > 1)
    #expect(try index.trackTotals(ids: tracks).albumCount == 1)
    #expect(try index.trackTotals(ids: []).albumCount == 0)
}

@Test func trackTotalsFollowAChangeByAnyConnection() throws {
    let library = try TestLibrary()
    _ = try library.scan()
    let index = try library.index()
    let ids = try index.trackIDs(sortedBy: .title)
    #expect(try index.trackTotals(ids: [ids[0]]).count == 1)
    try index.removeFromLibrary(trackIDs: [ids[0]])
    #expect(try index.trackTotals(ids: [ids[0]]).count == 0)
    #expect(try index.trackTotals(ids: [ids[1]]).count == 1)
    try library.index().removeFromLibrary(trackIDs: [ids[1]])
    #expect(try index.trackTotals(ids: [ids[1]]).count == 0)
}

@Test func trackTotalsKeepTheirSizesThroughAPlayOrARating() throws {
    let library = try TestLibrary()
    _ = try library.scan()
    let index = try library.index()
    let ids = try index.trackIDs(sortedBy: .title)
    let path = try #require(try index.paths(ids: [ids[0]])[ids[0]])
    _ = try index.trackTotals(ids: ids)
    // A size no file has, which only the kept sizes give.
    index.trackSizes[ids[0]] = TrackSize(bytes: -1, seconds: 0, album: -1)
    try index.recordPlay(path, at: 1000)
    try index.recordSkip(path)
    try index.setRating(3, trackIDs: [ids[0]])
    try index.toggle(.liked, trackIDs: [ids[0]])
    #expect(try index.trackTotals(ids: [ids[0]]).sizeBytes == -1)
    // Another connection's write, between this one's write and the next read, reads them again.
    try index.recordPlay(path, at: 2000)
    try library.index().recordPlay(path, at: 3000)
    #expect(try index.trackTotals(ids: [ids[0]]).sizeBytes > 0)
}

@Test func aWindowOfTrackNamesIsThatSliceOfTheWholeListAndTheCountItsLength() throws {
    let library = try TestLibrary()
    _ = try library.scan()
    let index = try library.index()
    let genre = try #require(try index.genres().first)
    for filter in [TrackFilter(), TrackFilter(genre: genre.id), TrackFilter(search: "zzzz")] {
        for column in [TrackColumn.artist, .title, .album] {
            let whole = try index.trackNames(filter, sortedBy: column, ascending: false)
            #expect(try index.trackCount(filter) == whole.count)
            for window in [0..<5, 3..<9, whole.count..<(whole.count + 5)] {
                let part = try index.trackNames(
                    filter, sortedBy: column, ascending: false, window: window)
                #expect(part == Array(whole[window.clamped(to: 0..<whole.count)]))
            }
        }
    }
}

@Test func eachAlbumWithArtGivesItsFirstTrackWithArt() throws {
    let index = try craftedIndex([
        Crafted(path: "/m/a/2.flac", album: "A", disc: 1, number: 2).scanned,
        Crafted(path: "/m/a/1.flac", album: "A", disc: 1, number: 1, art: false).scanned,
        Crafted(path: "/m/a/3.flac", album: "A", disc: 2, number: 1).scanned,
        Crafted(path: "/m/b/1.flac", album: "B", number: 1, art: false).scanned,
        Crafted(path: "/m/c/9.flac", album: "C", number: 9).scanned,
    ])
    let albums = Dictionary(uniqueKeysWithValues: try index.albums().map { ($0.name, $0.id) })
    let found = try index.artTracks(albumIDs: Array(albums.values))
    let paths = try index.paths(ids: Array(found.values))
    #expect(found.count == 2)
    #expect(albums["A"].flatMap { found[$0] }.flatMap { paths[$0] } == "/m/a/2.flac")
    #expect(albums["C"].flatMap { found[$0] }.flatMap { paths[$0] } == "/m/c/9.flac")
}

/// Rediscover's queries carry its album ids in their SQL, so each new list would add
/// statements to the cache for good; they're prepared for one use instead, and list the same
/// tracks and albums in the same order. Only an id the index lacks comes back.
@Test func listedAlbumsQueriesAddNoCachedStatements() throws {
    let library = try TestLibrary()
    _ = try library.scan()
    let index = try library.index()
    let albums = try index.albums()
    #expect(albums.count >= 3)
    let filter = TrackFilter(source: .rediscover)
    func listed(_ chosen: [BrowserEntry]) throws -> (tracks: [Int64], albums: [Int64]) {
        let missing = try index.showRediscover(
            chosen.map { ($0.id, $0.name) } + [(-5, "Not Here"), (chosen[0].id, "Wrong Title")])
        #expect(missing == [-5])
        let tracks = try index.trackIDs(filter, sortedBy: .playlistOrder)
        #expect(try index.trackCount(filter) == tracks.count)
        _ = try index.trackNames(filter, sortedBy: .playlistOrder)
        _ = try index.columnEntries(.years, filter, ignoring: [])
        return (tracks, try index.albums(filter).map(\.id))
    }
    _ = try listed([albums[0], albums[1]])
    let before = index.statements.count
    let reversed = try listed([albums[2], albums[1]])
    #expect(index.statements.count == before)
    let byTrack = try index.albumIDs(ids: reversed.tracks)
    let order = reversed.tracks.map { byTrack[$0] }
    #expect(order == order.sorted { ($0 == albums[2].id ? 0 : 1) < ($1 == albums[2].id ? 0 : 1) })
    #expect(Set(order) == [albums[2].id, albums[1].id])
    #expect(Set(reversed.albums) == [albums[2].id, albums[1].id])
}

/// A track's name is its title, or with none its file name, which only those tracks read.
@Test func trackNamesFallBackToTheFileNameOnlyWithoutATitle() throws {
    let index = try craftedIndex([
        Crafted(path: "/m/a/01 Untitled.flac").scanned,
        Crafted(path: "/m/a/02 Named.flac", title: "Named").scanned,
    ])
    #expect(
        try index.trackNames(sortedBy: .title).map(\.title).sorted() == ["01 Untitled", "Named"])
}

/// The SQL of each pane query `index` has cached that reads tracks `t` without joins.
private func unjoinedPaneSQL(_ index: LibraryIndex) -> [String] {
    index.statements.keys.filter {
        $0.contains("WHERE id IN (SELECT t.") && !$0.contains("LEFT JOIN")
    }
}

@Test func panesOnTracksAloneListWhatTheyListedWithEveryJoin() throws {
    let library = try TestLibrary()
    _ = try library.scan()
    let index = try library.index()
    let genre = try #require(try index.genres().first)
    let artist = try #require(try index.artists(TrackFilter(genre: genre.id)).first)
    for grouped in [false, true] {
        _ = try index.artists(TrackFilter(groupByAlbumArtist: grouped))
        _ = try index.artists(TrackFilter(genre: genre.id, groupByAlbumArtist: grouped))
        _ = try index.albums(TrackFilter(genre: genre.id, groupByAlbumArtist: grouped))
        _ = try index.albums(TrackFilter(artist: artist.id, groupByAlbumArtist: grouped))
        _ = try index.albums(
            TrackFilter(genre: genre.id, artist: artist.id, groupByAlbumArtist: grouped))
    }
    _ = try index.genres()
    _ = try index.albums()
    let queries = unjoinedPaneSQL(index)
    #expect(queries.count >= 8)
    for sql in queries {
        let joined = sql.replacingOccurrences(
            of: "FROM tracks t ", with: "FROM tracks t \(trackJoins) ")
        // A genre's id binds before an artist's, as the panes' conditions come.
        let count = sql.filter { $0 == "?" }.count
        let bindings: [[Int64]] =
            count == 2 ? [[genre.id, artist.id]] : count == 1 ? [[genre.id], [artist.id]] : [[]]
        for bound in bindings {
            let read = { (sql: String) in
                try index.database.prepare(sql).map(binding: bound) { row in try row.int64(0) }
            }
            let rows = try read(sql)
            #expect(rows == (try read(joined)), "\(sql)")
            #expect(!rows.isEmpty || bound.count == 1, "\(sql)")
        }
    }
}

@Test func theAlbumPaneOfAGenreAloneReadsOnlyAnIndex() throws {
    let index = try LibraryIndex(
        at: FileManager.default.temporaryDirectory
            .appendingPathComponent("plan-\(UUID().uuidString)/library.sqlite"))
    _ = try index.albums(TrackFilter(genre: 1))
    let sql = try #require(unjoinedPaneSQL(index).first)
    let plan = try index.database.prepare("EXPLAIN QUERY PLAN " + sql).map(binding: [1]) { row in
        try row.text(3)
    }
    #expect(
        plan.contains("SEARCH t USING COVERING INDEX tracks_genre_album (genre_id=?)"), "\(plan)")
}

@Test func rangesOfAKeptSortedListNameWhatEachWindowedQueryNames() throws {
    let library = try TestLibrary()
    _ = try library.scan()
    let index = try library.index()
    let genre = try #require(try index.genres().first)
    let filters = [
        TrackFilter(), TrackFilter(groupByAlbumArtist: true), TrackFilter(genre: genre.id),
        TrackFilter(search: "a"),
    ]
    for filter in filters {
        for column in [TrackColumn.artist, .album, .title, .year, .playCount, .lastPlayed] {
            for ascending in [true, false] {
                let ids = try index.sortedTrackIDs(filter, sortedBy: column, ascending: ascending)
                #expect(ids == (try index.trackIDs(filter, sortedBy: column, ascending: ascending)))
                for window in [0..<40, 30..<70, max(0, ids.count - 10)..<ids.count + 30] {
                    let names = try index.trackNames(
                        ids: Array(ids[window.clamped(to: 0..<ids.count)]),
                        groupByAlbumArtist: filter.groupByAlbumArtist)
                    let windowed = try index.trackNames(
                        filter, sortedBy: column, ascending: ascending, window: window)
                    #expect(names == windowed, "\(filter) \(column) \(ascending) \(window)")
                }
            }
        }
    }
}

@Test func aKeptSortedListIsReadAgainAfterAnyConnectionChangesTheIndex() throws {
    let library = try TestLibrary()
    _ = try library.scan()
    let index = try library.index()
    let other = try library.index()
    let sorted = { try index.sortedTrackIDs(TrackFilter(), sortedBy: .playCount, ascending: false) }
    let before = try sorted()
    let last = try #require(before.last)
    let path = try #require(try index.paths(ids: [last])[last])
    // A play recorded on another connection moves the track to the top.
    try other.recordPlay(path, at: 1000)
    #expect(try sorted().first == last)
    // So does a rating on this one, by Rating.
    let rated = try #require(
        try index.sortedTrackIDs(TrackFilter(), sortedBy: .rating, ascending: false).last)
    try index.setRating(5, trackIDs: [rated])
    #expect(
        try index.sortedTrackIDs(TrackFilter(), sortedBy: .rating, ascending: false).first == rated)
    // Another order or filter is its own list.
    #expect(
        try index.sortedTrackIDs(TrackFilter(), sortedBy: .playCount, ascending: true).last == last)
}
