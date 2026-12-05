import Foundation
import Metadata
import SQLite
import Settings

/// The queries the library window runs. Each is a single indexed statement, prepared once per
/// shape of filter.
extension LibraryIndex {
    /// The IDs of the tracks `filter` lets through, in display order: by `column`, then by artist
    /// and album order.
    public func trackIDs(
        _ filter: TrackFilter = TrackFilter(), sortedBy column: TrackColumn,
        ascending: Bool = true
    ) throws -> [Int64] {
        try orderedTracks("t.file_id", filter, column, ascending) { try $0.int64(0) }
    }

    /// What the rows listing `ids` add up to, an ID listed twice counting twice. An ID with no
    /// track is left out.
    ///
    /// Every track's size, length and album is read once and kept, until a connection changes the
    /// index, so a list of the whole library adds up without a second pass over its rows.
    public func trackTotals(ids: [Int64]) throws -> TrackTotals {
        let stamp = try changeStamp()
        if stamp != trackSizesStamp {
            let select = try statement(
                """
                SELECT t.file_id, f.size_bytes, \(TrackColumn.duration.expression), t.album_id
                FROM tracks t JOIN files f ON f.id = t.file_id
                """)
            var albums: [Int: Int32] = [:]
            trackSizes = Dictionary(
                uniqueKeysWithValues: try select.map { row in
                    var album: Int32 = -1
                    if let id = row.optionalInt(3) {
                        album = albums[id] ?? Int32(albums.count)
                        albums[id] = album
                    }
                    return (
                        try row.int64(0),
                        TrackSize(
                            bytes: try row.int(1), seconds: row.optionalDouble(2) ?? 0,
                            album: album)
                    )
                })
            trackSizesAlbums = albums.count
            trackSizesStamp = stamp
        }
        var totals = TrackTotals()
        var counted = [Bool](repeating: false, count: trackSizesAlbums)
        for id in ids {
            guard let size = trackSizes[id] else { continue }
            totals.count += 1
            totals.sizeBytes += size.bytes
            totals.durationSeconds += size.seconds
            if size.album >= 0, !counted[Int(size.album)] {
                counted[Int(size.album)] = true
                totals.albumCount += 1
            }
        }
        return totals
    }

    /// Changes whenever a connection commits a change to the index: another connection through
    /// `data_version`, this one through `total_changes()`.
    public func changeStamp() throws -> [Int] {
        [try statement("PRAGMA data_version").map { try $0.int(0) }[0], try totalChanges()]
    }

    private func totalChanges() throws -> Int {
        try statement("SELECT total_changes()").map { try $0.int(0) }[0]
    }

    /// Runs `body` in a transaction that changes neither tracks nor files, such as a play or a
    /// rating, so the sizes `trackTotals` read stay current instead of being read again.
    func statsTransaction<T>(_ body: () throws -> T) throws -> T {
        let before = try changeStamp()
        let result = try database.transaction(body)
        if before == trackSizesStamp {
            // `data_version` as it was before, so a commit by another connection meanwhile, or
            // since, still has them read again.
            trackSizesStamp = [before[0], try totalChanges()]
        }
        return result
    }

    /// The names of the tracks `trackIDs` gives, in the same order, for Go to Item and
    /// type-to-select.
    /// `window` reads only those positions, as the web remote's search reads its first few.
    public func trackNames(
        _ filter: TrackFilter = TrackFilter(), sortedBy column: TrackColumn,
        ascending: Bool = true, window: Range<Int>? = nil
    ) throws -> [TrackName] {
        try orderedTracks(
            trackNameColumns(filter.groupByAlbumArtist), filter, column, ascending, window: window,
            trackName)
    }

    /// The names of `ids`, in the same order, as `trackNames` reads them. An ID with no track
    /// is left out.
    public func trackNames(ids: [Int64], groupByAlbumArtist: Bool) throws -> [TrackName] {
        let found = try inChunks(
            ids,
            {
                "SELECT \(trackNameColumns(groupByAlbumArtist)) FROM tracks t \(trackJoins)"
                    + " WHERE t.file_id IN (\($0))"
            }, trackName)
        let byID = Dictionary(found.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return ids.compactMap { byID[$0] }
    }

    /// `trackIDs` of a filter with no source, kept until a connection changes the index or
    /// another list is asked for, so the web remote reads each range of a long list without
    /// sorting it again (ADR 0236). A source's list can change with no change to the index: a
    /// smart playlist's "in the last" rule with the time, Rediscover's and Threads' with the
    /// albums kept in memory.
    public func sortedTrackIDs(
        _ filter: TrackFilter, sortedBy column: TrackColumn, ascending: Bool
    ) throws -> [Int64] {
        precondition(filter.source == nil, "a source's list can change with no change stamp")
        let stamp = try changeStamp()
        if let kept = sortedTracks, kept.filter == filter, kept.column == column,
            kept.ascending == ascending, kept.stamp == stamp
        {
            return kept.ids
        }
        let ids = try trackIDs(filter, sortedBy: column, ascending: ascending)
        sortedTracks = SortedTracks(
            filter: filter, column: column, ascending: ascending, stamp: stamp, ids: ids)
        return ids
    }

    /// How many tracks `filter` lets through, as `trackIDs` would list them.
    public func trackCount(_ filter: TrackFilter) throws -> Int {
        let (conditions, values) = try orderedConditions(filter)
        return try statement(
            "SELECT count(*) FROM tracks t \(trackJoins) \(whereClause(conditions))",
            caching: !listsAlbums(filter)
        ).map(binding: values) { try $0.int(0) }[0]
    }

    private func orderedConditions(_ filter: TrackFilter) throws -> (
        [String], [(any SQLiteValue)?]
    ) {
        let selected = BrowserGrouping.allCases.filter { filter.selections[$0] != nil }
        return try trackConditions(
            filter, panes: [.source] + selected.map(FilterPart.selection) + [.search],
            playsJoined: true)
    }

    private func orderedTracks<T>(
        _ columns: String, _ filter: TrackFilter, _ column: TrackColumn, _ ascending: Bool,
        window: Range<Int>? = nil, _ read: (Row) throws -> T
    ) throws -> [T] {
        let (conditions, values) = try orderedConditions(filter)
        // Playlist order is the shown playlist's; anywhere else it's null, which leaves the
        // album order below.
        var entries = ""
        var entryValues: [(any SQLiteValue)?] = []
        let listed = listedAlbums(filter.source)
        if column == .playlistOrder, let listed {
            // Rediscover's and Threads' order is their albums', each in disc and track order
            // below.
            entries = "LEFT JOIN (\(albumOrderSQL(listed))) pe ON pe.album_id = t.album_id"
        } else if column == .playlistOrder {
            entries =
                "LEFT JOIN playlist_entries pe ON pe.playlist_id = ? AND pe.path_id = t.file_id"
            if case .playlist(let id) = filter.source {
                entryValues = [id]
            } else {
                entryValues = [nil]
            }
        }
        let direction = ascending ? "ASC" : "DESC"
        var order = "\(column.expression) \(direction)"
        // The album ID keeps two releases of one title apart, each whole. With Separate
        // Releases on, a title's releases go earliest date first and those with none last,
        // whichever way the table sorts, as the Album pane lists them. Each album's date is read
        // once a query, by a pass over the tracks, so only then.
        let release = separateReleases ? "coalesce(ad.first_date, '9999'), " : ""
        let releaseJoin = separateReleases ? albumDatesJoin : ""
        let tieBreak: String
        if filter.groupByAlbumArtist, column == .artist || column == .album {
            // Each album's tracks stay together, in disc and track order, whoever plays on them.
            let artist = "ga.sort_name \(direction)"
            let album = "al.sort_title \(direction)"
            order =
                (column == .artist ? "\(artist), \(album)" : "\(album), \(artist)")
                + ", \(release)t.album_id \(direction)"
            tieBreak = "t.disc_number, t.track_number, t.sort_title, t.file_id"
        } else if column == .playlistOrder, listed != nil {
            tieBreak = "t.disc_number, t.track_number, t.sort_title, t.file_id"
        } else if column == .lastPlayed {
            // A time is almost unique, so the ID breaks ties without the artist and album
            // lookups the other columns need.
            tieBreak = "t.file_id \(direction)"
        } else {
            tieBreak =
                "\(filter.groupByAlbumArtist ? "ga" : "ar").sort_name, al.sort_title, \(release)"
                + "t.album_id, t.disc_number, t.track_number, t.sort_title, t.file_id"
        }
        let sql = """
            SELECT \(columns) FROM tracks t
            \(trackJoins)
            \(entries)
            \(releaseJoin)
            \(whereClause(conditions))
            ORDER BY \(order), \(tieBreak)
            \(window == nil ? "" : windowSQL)
            """
        let windowValues: [(any SQLiteValue)?] = window.map { [$0.count, $0.lowerBound] } ?? []
        return try statement(sql, caching: !listsAlbums(filter)).map(
            binding: entryValues + values + windowValues, row: read)
    }

    /// The genres of the tracks in `filter`'s source.
    public func genres(_ filter: TrackFilter = TrackFilter()) throws -> [BrowserEntry] {
        try entries(.genres, filter, [.source])
    }

    /// The artists of the tracks in `filter`'s source and genre: their album artists when it
    /// groups by album artist.
    public func artists(_ filter: TrackFilter = TrackFilter()) throws -> [BrowserEntry] {
        try entries(.artists, filter, [.source, .selection(.genres)])
    }

    /// The albums of the tracks in `filter`'s source, genre and artist.
    public func albums(_ filter: TrackFilter = TrackFilter()) throws -> [BrowserEntry] {
        try entries(.albums, filter, [.source, .selection(.genres), .selection(.artists)])
    }

    /// The first `limit` entries of the Artist or Album pane, `grouping`, of the tracks
    /// `filter`'s search finds in its source, for the web remote's search. The panes themselves
    /// ignore the search.
    public func searchEntries(_ grouping: BrowserGrouping, _ filter: TrackFilter, limit: Int)
        throws -> [BrowserEntry]
    {
        try entries(grouping, filter, [.source, .search], limit: limit)
    }

    /// The entries of a browser column grouping by `grouping`, from the tracks in `filter`'s
    /// source and its selections but those of `ignoring`: the column's own and the ones to its
    /// right.
    public func columnEntries(
        _ grouping: BrowserGrouping, _ filter: TrackFilter, ignoring: Set<BrowserGrouping>
    ) throws -> [ColumnEntry] {
        let panes =
            [FilterPart.source]
            + BrowserGrouping.allCases.filter {
                filter.selections[$0] != nil && !ignoring.contains($0)
            }.map(FilterPart.selection)
        let sql = grouping.sql(filter)
        switch sql {
        case .table(_, _, _, let albums):
            let entries = try self.entries(grouping, filter, panes)
            let names = albums ? albumTitles(entries) : entries.map(\.name)
            return zip(entries, names).map { entry, name in
                ColumnEntry(value: .id(entry.id), name: name, savedName: entry.name)
            }
        case .value(let value, let order, _):
            let (conditions, values) = try trackConditions(filter, panes: panes)
            let collate = sql.collation
            let statement = try self.statement(
                """
                SELECT v FROM (SELECT \(value) AS v, \(order) AS o FROM tracks t \(trackJoins)
                \(whereClause(conditions))) WHERE v IS NOT NULL AND v <> ''
                GROUP BY v\(collate) ORDER BY min(o)\(collate), v
                """, caching: !listsAlbums(filter))
            return try statement.map(binding: values) { row in
                let text = try row.text(0)
                return ColumnEntry(
                    value: .text(text), name: grouping.displayName(text), savedName: text)
            }
        }
    }

    /// The rows of a grouping read from a table, as `pane` lists them.
    private func entries(
        _ grouping: BrowserGrouping, _ filter: TrackFilter, _ panes: [FilterPart],
        limit: Int? = nil
    ) throws -> [BrowserEntry] {
        guard case .table(let rows, let column, let order, let albums) = grouping.sql(filter)
        else { preconditionFailure("\(grouping) isn't read from a table") }
        return try pane(
            rows, column, order, filter, panes, limit: limit, row: albums ? albumEntry : entry)
    }

    /// The Artist and Album pane entries that list track `id`, by `filter`'s grouping; nil for
    /// a pane that lists it under none, or a track that isn't in the index.
    public func entryIDs(ofTrack id: Int64, _ filter: TrackFilter) throws -> (
        artist: Int64?, album: Int64?
    ) {
        try statement("SELECT \(artistColumn(filter)), album_id FROM tracks WHERE file_id = ?")
            .map(id) { row in
                (row.optionalInt(0).map(Int64.init), row.optionalInt(1).map(Int64.init))
            }
            .first ?? (nil, nil)
    }

    /// Track `id`'s Discogs release id, for Open on Discogs; nil when it has none, holds
    /// text that isn't one, or isn't in the index.
    public func discogsReleaseID(ofTrack id: Int64) throws -> Int? {
        try statement("SELECT discogs_release_id FROM tracks WHERE file_id = ?")
            .map(id) { $0.optionalText(0) }
            .first?.flatMap { Int($0) }
    }

    /// Track `id`'s Discogs master id, for Open on Discogs; nil when it has none, holds text
    /// that isn't one, or isn't in the index.
    public func discogsMasterID(ofTrack id: Int64) throws -> Int? {
        try statement("SELECT discogs_master_id FROM tracks WHERE file_id = ?")
            .map(id) { $0.optionalText(0) }
            .first?.flatMap(DiscogsKey.masterNumber)
    }

    /// The album whose tracks carry Discogs release `release`, for Show in All Music in the
    /// Downloads and Recommendations windows; the lowest id when two albums do, nil when none.
    package func albumID(discogsRelease release: Int) throws -> Int64? {
        try statement(
            "SELECT min(album_id) FROM tracks WHERE discogs_release_id = ? AND album_id IS NOT NULL"
        )
        .map(String(release)) { $0.optionalInt(0).map(Int64.init) }
        .first ?? nil
    }

    /// What Show in All Music says when no album carries `release`.
    package static func releaseNotInLibrary(_ release: Int) -> String {
        "No album in the library carries Discogs release \(release)."
    }

    /// The rows for `ids`, in the same order. An ID with no track, such as one a rescan just
    /// removed, is left out.
    public func rows(ids: [Int64]) throws -> [TrackRow] {
        let found = try inChunks(ids, { rowSelect + " WHERE t.file_id IN (\($0))" }, trackRow)
        // An ID asked for in two chunks comes back from both.
        let byID = Dictionary(found.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return ids.compactMap { byID[$0] }
    }

    /// The ratings `ids` have, in stars, 0 for unrated, each once, for the Rating submenu's
    /// marks. An ID with no track is left out.
    public func ratings(ids: [Int64]) throws -> Set<Int> {
        Set(
            try inChunks(
                ids,
                {
                    """
                    SELECT DISTINCT ifnull(r.rating, 0) FROM tracks t
                    LEFT JOIN ratings r ON r.path_id = t.file_id WHERE t.file_id IN (\($0))
                    """
                }, { try $0.int(0) }))
    }

    /// Runs `sql`, given the placeholders of one `IN` list, over `ids` a chunk at a time, since
    /// SQLite takes at most 32,766 parameters. The last chunk repeats its last ID to the full
    /// size, which `IN` ignores, so one prepared statement serves every chunk. The size is one
    /// of `inListSizes`, so a few cached statements serve every count of `ids`.
    func inChunks<T>(_ ids: [Int64], _ sql: (String) -> String, _ read: (Row) throws -> T)
        throws -> [T]
    {
        guard let last = ids.last else { return [] }
        let size = inListSizes.first { $0 >= ids.count } ?? inListSize
        let select = try statement(
            sql(Array(repeating: "?", count: size).joined(separator: ", ")))
        var results: [T] = []
        for start in stride(from: 0, to: ids.count, by: size) {
            var chunk = Array(ids[start..<min(start + size, ids.count)])
            chunk += Array(repeating: last, count: size - chunk.count)
            results += try select.map(binding: chunk, row: read)
        }
        return results
    }

    /// The row for the file at `path`, or nil when the index has no track for it.
    public func track(path: String) throws -> TrackRow? {
        try statement(rowAtPathSQL).map(path, row: trackRow).first
    }

    /// The row for each of `paths`, nil where the index has no track for it, read together,
    /// for the info windows' play counts and ratings over a large selection.
    public func tracks(atPaths paths: [String]) throws -> [TrackRow?] {
        let ids = try trackIDs(atPaths: paths)
        let found = try rows(ids: ids.compactMap { $0 })
        let byID = Dictionary(found.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return ids.map { $0.flatMap { byID[$0] } }
    }

    /// The album ID of each of `ids` that has one, as `TrackRow.albumID` reads it.
    public func albumIDs(ids: [Int64]) throws -> [Int64: Int64] {
        let found = try inChunks(
            ids,
            {
                "SELECT file_id, album_id FROM tracks WHERE album_id IS NOT NULL AND file_id IN (\($0))"
            },
            { (Int64(try $0.int(0)), Int64(try $0.int(1))) })
        // An ID asked for in two chunks comes back from both.
        return Dictionary(found, uniquingKeysWith: { first, _ in first })
    }

    /// The path of each of `ids` that is still in the index.
    public func paths(ids: [Int64]) throws -> [Int64: String] {
        let found = try inChunks(
            ids, { "SELECT id, path FROM files WHERE id IN (\($0))" },
            { (Int64(try $0.int(0)), try $0.text(1)) })
        // An ID asked for in two chunks comes back from both.
        return Dictionary(found, uniquingKeysWith: { first, _ in first })
    }

    /// For each of `albumIDs` with art, one of its tracks that has some, the first by disc and
    /// track number, for the web remote's album grid.
    public func artTracks(albumIDs: [Int64]) throws -> [Int64: Int64] {
        let found = try inChunks(
            albumIDs,
            {
                // SQLite takes the bare `file_id` from the row `min` picks.
                """
                SELECT album_id, file_id,
                    min(ifnull(disc_number, 0) * 100000 + ifnull(track_number, 0))
                FROM tracks WHERE art_offset IS NOT NULL AND album_id IN (\($0))
                GROUP BY album_id
                """
            },
            { (Int64(try $0.int(0)), Int64(try $0.int(1))) })
        return Dictionary(found, uniquingKeysWith: { first, _ in first })
    }

    public func trackCount() throws -> Int {
        try statement("SELECT count(*) FROM tracks").map { try $0.int(0) }[0]
    }

    /// Every stored failure, then every warning, each in path order.
    public func fileIssues() throws -> [FileIssue] {
        let failures = try statement(
            """
            SELECT path, failure_kind, failure_offset, failure_detail FROM files
            WHERE failure_kind IS NOT NULL ORDER BY path
            """
        ).map(row: failureIssue)
        let warnings = try statement(
            """
            SELECT f.path, w.kind, w.offset, w.detail FROM warnings w
            JOIN files f ON f.id = w.file_id ORDER BY f.path, w.rowid
            """
        ).map { row in
            FileIssue(
                path: try row.text(0), problem: .warning(try warningKind(try row.text(1))),
                offset: row.optionalInt(2), detail: try row.text(3))
        }
        return failures + warnings
    }

    /// A pane's entries: those `rowSQL` selects whose ID is in `column` of a track `filter`'s
    /// `panes` let through.
    private func pane(
        _ rowSQL: String, _ column: String, _ order: String, _ filter: TrackFilter,
        _ panes: [FilterPart], limit: Int? = nil, row read: (Row) throws -> BrowserEntry = entry
    ) throws -> [BrowserEntry] {
        let (conditions, values) = try trackConditions(filter, panes: panes)
        // SQLite leaves out the joins no condition uses, but still reads each track's row for
        // the columns they join on, so panes on tracks' own columns alone don't join, and read
        // only an index (ADR 0236).
        let joins = onTracksAlone(filter, panes) ? "" : trackJoins
        let sql =
            "\(rowSQL) WHERE id IN (SELECT t.\(column) FROM tracks t \(joins)"
            + "\(whereClause(conditions).isEmpty ? "" : " " + whereClause(conditions)))"
            + " ORDER BY \(order), id " + (limit == nil ? "" : windowSQL)
        return try statement(sql, caching: !listsAlbums(filter)).map(
            binding: values + (limit.map { [$0, 0] } ?? []), row: read)
    }
}

/// A sorted list of track IDs, what it was asked for and the change stamp it was read at.
struct SortedTracks {
    var filter: TrackFilter
    var column: TrackColumn
    var ascending: Bool
    var stamp: [Int]
    var ids: [Int64]
}

/// The columns `trackName` reads. The path names only a track with no title, so only those
/// read it.
private func trackNameColumns(_ groupByAlbumArtist: Bool) -> String {
    "t.file_id, CASE WHEN t.title IS NULL THEN f.path END, t.title, ar.name, al.title, g.name, "
        + "\(groupByAlbumArtist ? "ga" : "ar").name"
}

private func trackName(_ row: Row) throws -> TrackName {
    TrackName(
        id: try row.int64(0), title: try row.optionalText(2) ?? displayName(row.text(1)),
        artist: row.optionalText(3), sortArtist: row.optionalText(6),
        album: row.optionalText(4), genre: row.optionalText(5))
}

/// A failure from a row of path, failure kind, offset and detail.
func failureIssue(_ row: Row) throws -> FileIssue {
    FileIssue(
        path: try row.text(0), problem: .failure(try errorKind(try row.text(1))),
        offset: row.optionalInt(2), detail: try row.text(3))
}

/// The parts of a `TrackFilter`, so each query names the ones it applies.
private enum FilterPart {
    case source
    case selection(BrowserGrouping)
    case search
}

extension LibraryIndex {
    /// SQL conditions on tracks `t` and files `f` for the `panes` of `filter` that are set, and
    /// the values they bind, in order.
    /// `playsJoined` says the query joins plays as `p`, as `trackJoins` does.
    fileprivate func trackConditions(
        _ filter: TrackFilter, panes: [FilterPart], playsJoined: Bool = false
    ) throws -> ([String], [(any SQLiteValue)?]) {
        var conditions: [String] = []
        var values: [(any SQLiteValue)?] = []
        for part in panes {
            switch part {
            case .source:
                guard let source = filter.source else { continue }
                let (condition, sourceValues) = try sourceCondition(
                    source, filter, playsJoined: playsJoined)
                conditions.append(condition)
                values += sourceValues
            case .selection(let grouping):
                guard let value = filter.selections[grouping] else { continue }
                conditions.append(grouping.condition(filter))
                values.append(value.sqlValue)
            case .search:
                guard let search = ftsQuery(filter.search) else { continue }
                conditions.append(
                    "t.file_id IN (SELECT rowid FROM track_search WHERE track_search MATCH ?)")
                values.append(filter.searchField.map { "{\($0.columns)} : (\(search))" } ?? search)
            }
        }
        return (conditions, values)
    }

    /// Whether the conditions `trackConditions` gives for `panes` read only columns of tracks
    /// `t`: no source, a search, or a selection of a column read from a table.
    private func onTracksAlone(_ filter: TrackFilter, _ panes: [FilterPart]) -> Bool {
        panes.allSatisfy { part in
            switch part {
            case .source: filter.source == nil
            case .selection(let grouping):
                if case .table = grouping.sql(filter) {
                    true
                } else {
                    filter.selections[grouping] == nil
                }
            case .search: true
            }
        }
    }

    /// Whether the SQL of `filter`'s source holds the ids of the albums it lists, which change
    /// with each list, so a statement of it isn't cached.
    private func listsAlbums(_ filter: TrackFilter) -> Bool {
        listedAlbums(filter.source) != nil
    }

    private func sourceCondition(
        _ source: BrowserSource, _ filter: TrackFilter, playsJoined: Bool
    ) throws -> (String, [(any SQLiteValue)?]) {
        switch source {
        case .history:
            // A play this app or a synced Mac recorded has a history row. An import sets only
            // Last Played (ADR 0057). SQLite starts from the recorded paths and sorts them, which
            // costs less than a lookup per row of plays_last_played.
            let recorded = "t.file_id IN (SELECT path_id FROM \(recordedTable))"
            if playsJoined { return ("p.last_played_seconds IS NOT NULL AND \(recorded)", []) }
            return (recorded, [])
        case .playlist(let id):
            let playlist = try playlist(id)
            switch playlist.kind {
            case .manual:
                return (
                    "t.file_id IN (SELECT path_id FROM playlist_entries WHERE playlist_id = ?)",
                    [id]
                )
            case .smart(let rules):
                let (condition, values) = rules.condition(now: Date().timeIntervalSince1970)
                return (condition, values)
            case .unreadable(let detail):
                throw LibraryError.unreadableRules(playlist: playlist.name, detail: detail)
            }
        case .health(let check):
            return (
                "t.file_id IN (SELECT file_id FROM \(healthTracksTable) WHERE check_name = ?)",
                [check.rawValue]
            )
        case .stats(let period):
            // The tracks played in the period, or the span of the bar clicked, whose stats the
            // panel above them shows: by a history row, in a scan of the table as Listening
            // Stats' own reads are, or by an import's last play (ADR 0102, 0105).
            var span = filter.statsSpan ?? period.span()
            var narrowed = ""
            var values: [(any SQLiteValue)?] = []
            switch filter.stats?.item {
            case .span(let bar): span = bar
            case .entry(let list, let id):
                // The columns the lists group by, as the browser columns of those kinds do.
                let condition =
                    switch list {
                    case .artists: BrowserGrouping.artists.condition(filter)
                    case .albums: BrowserGrouping.albums.condition(filter)
                    case .genres: BrowserGrouping.genres.condition(filter)
                    case .tracks: "t.file_id = ?"
                    }
                narrowed = " AND " + condition
                values = [id]
            case nil: break
            }
            guard let span else {
                return (
                    "t.file_id IN (SELECT path_id FROM \(recordedTable)"
                        + " UNION ALL SELECT path_id FROM (\(importedLastPlaysSQL)))"
                        + narrowed, values
                )
            }
            return (
                "t.file_id IN (SELECT path_id FROM history NOT INDEXED"
                    + " WHERE played_at >= ? AND played_at < ?"
                    + " UNION ALL SELECT path_id FROM (\(importedLastPlaysSQL))"
                    + " WHERE played_at >= ? AND played_at < ?)" + narrowed,
                [span.start, span.end, span.start, span.end] + values
            )
        case .rediscover:
            return ("t.album_id IN (\(sqlList(rediscoverAlbums)))", [])
        case .threads:
            return ("t.album_id IN (\(sqlList(threadsAlbums)))", [])
        case .timeline, .plays:
            // The timeline pages through plays with `timeline(before:limit:)` instead.
            throw LibraryError.playsNotTracks
        }
    }
}

/// `rowSelect` for the track of one path.
private let rowAtPathSQL = rowSelect + filePathCondition

private func whereClause(_ conditions: [String]) -> String {
    conditions.isEmpty ? "" : "WHERE " + conditions.joined(separator: " AND ")
}

/// Reads a window of a query's rows, binding how many and from where.
private let windowSQL = "LIMIT ? OFFSET ?"

/// The most IDs one `IN` list binds: well under SQLite's limit, and few statement shapes.
let inListSize = 500

/// The sizes `inChunks` pads an `IN` list to, the last `inListSize`.
let inListSizes = [1, 8, 64, inListSize]

/// Selects what `trackRow` reads, from tracks `t` and files `f`.
private let rowSelect = """
    SELECT t.file_id, f.path, t.title, ar.name, al.title, t.album_id, aa.name, g.name, t.date,
        t.track_number, t.disc_number, t.codec, t.sample_rate_hz, t.bits_per_sample,
        t.length_frames, pa.added_seconds, t.art_offset, t.art_byte_count, t.art_mime_type,
        t.art_unsynchronised, al_ar.name, max(0, p.play_count), p.skip_count, p.last_played_seconds,
        r.rating, t.track_total, t.disc_total, t.compilation, t.composer, t.comment, t.channels,
        f.size_bytes, \(bitRateSQL), \(fileNameSQL), \(fileTypeSQL), f.created_seconds,
        f.modified_seconds, t.grouping, t.catalog_number, t.barcode, t.bpm, t.musical_key,
        t.conductor, t.lyricist, t.publisher, t.copyright, t.encoder, t.description,
        t.disc_subtitle, t.work, t.movement_number, t.movement_name, t.original_date,
        \(lovedSQL), m.cutoff_hz, m.effective_bits, m.dynamic_range, m.true_peak_dbtp, t.mood,
        t.discogs_release_id, t.discogs_master_id, cr.rating_average, cr.rating_count
    FROM tracks t
    \(trackJoins)
    LEFT JOIN artists al_ar ON al_ar.id = al.artist_id
    """

private func trackRow(_ row: Row) throws -> TrackRow {
    let path = try row.text(1)
    let rate = try row.int(12)
    let art = try row.optionalInt(16).map { offset in
        EmbeddedArt(
            offset: offset, byteCount: try row.int(17), mimeType: try row.text(18),
            unsynchronised: try row.int(19) == 1)
    }
    var track = TrackRow(
        id: try row.int64(0), path: path,
        title: row.optionalText(2) ?? displayName(path), artist: row.optionalText(3),
        album: row.optionalText(4), albumID: row.optionalInt(5).map(Int64.init),
        albumArtist: row.optionalText(6), albumEntryArtist: row.optionalText(20),
        genre: row.optionalText(7), date: row.optionalText(8),
        trackNumber: row.optionalInt(9), discNumber: row.optionalInt(10), codec: try row.text(11),
        sampleRateHz: rate, bitsPerSample: row.optionalInt(13),
        durationSeconds: rate > 0 ? Double(try row.int(14)) / Double(rate) : 0,
        addedSeconds: try row.double(15), art: art, playCount: row.optionalInt(21) ?? 0,
        skipCount: row.optionalInt(22) ?? 0, lastPlayedSeconds: row.optionalDouble(23),
        rating: row.optionalInt(24) ?? 0)
    track.trackTotal = row.optionalInt(25)
    track.discTotal = row.optionalInt(26)
    track.compilation = try row.int(27) == 1
    track.composer = row.optionalText(28)
    track.comment = row.optionalText(29)
    track.channels = try row.int(30)
    track.sizeBytes = try row.int(31)
    track.bitRateKbps = row.optionalDouble(32)
    track.fileName = try row.text(33)
    track.fileType = try row.text(34)
    track.createdSeconds = row.optionalDouble(35)
    track.modifiedSeconds = try row.double(36)
    track.grouping = row.optionalText(37)
    track.catalogNumber = row.optionalText(38)
    track.barcode = row.optionalText(39)
    track.bpm = row.optionalInt(40)
    track.key = row.optionalText(41)
    track.conductor = row.optionalText(42)
    track.lyricist = row.optionalText(43)
    track.publisher = row.optionalText(44)
    track.copyright = row.optionalText(45)
    track.encoder = row.optionalText(46)
    track.description = row.optionalText(47)
    track.discSubtitle = row.optionalText(48)
    track.work = row.optionalText(49)
    track.movementNumber = row.optionalInt(50)
    track.movementName = row.optionalText(51)
    track.originalDate = row.optionalText(52)
    track.loved = try row.int(53) == 1
    track.cutoffHz = row.optionalDouble(54)
    track.effectiveBits = row.optionalInt(55)
    track.dynamicRange = row.optionalInt(56)
    track.truePeakDBTP = row.optionalDouble(57)
    track.mood = row.optionalText(58)
    track.discogsReleaseID = row.optionalText(59)
    track.discogsMasterID = row.optionalText(60)
    track.communityRating = try row.optionalDouble(61).map {
        CommunityRating(average: $0, votes: try row.int(62))
    }
    return track
}

private func entry(_ row: Row) throws -> BrowserEntry {
    BrowserEntry(id: try row.int64(0), name: try row.text(1))
}

private func albumEntry(_ row: Row) throws -> BrowserEntry {
    BrowserEntry(
        id: try row.int64(0), name: try row.text(1), artist: row.optionalText(2),
        isCompilation: try row.int(3) == 1)
}

/// Each typed word as an FTS5 prefix phrase, so "beat abb" finds "The Beatles, Abbey Road".
/// Quotes are doubled, which is how FTS5 escapes them inside a phrase. A NUL separates words,
/// since FTS5 would end the query there. Nil when nothing typed has a letter or digit, which
/// means no filter.
func ftsQuery(_ text: String) -> String? {
    let words = text.split { $0.isWhitespace || $0 == "\u{0}" }
        .filter { $0.contains { $0.isLetter || $0.isNumber } }
        .map { "\"" + $0.replacingOccurrences(of: "\"", with: "\"\"") + "\"*" }
    return words.isEmpty ? nil : words.joined(separator: " ")
}

/// A stored warning kind. An unknown name means the database came from a different build.
private func warningKind(_ name: String) throws -> MetadataWarning.Kind {
    guard let kind = MetadataWarning.Kind(rawValue: name) else {
        throw LibraryError.unknownKind(name)
    }
    return kind
}

/// Each album's earliest date as `ad.first_date`, among its tracks' dates that start with a
/// year; null for an album with none, which the order reads as "9999", after every year.
private let albumDatesJoin = """
    LEFT JOIN (SELECT album_id, min(date) AS first_date FROM tracks
        WHERE date GLOB '[0-9][0-9][0-9][0-9]*' GROUP BY album_id) ad ON ad.album_id = t.album_id
    """
