import Foundation
import SQLite
import Settings
import StrictKeys

/// A smart playlist's rules: which tracks it holds, as the rule editor sets them. Stored as JSON
/// in `playlists.rules` and compiled to SQL each time the playlist is listed, so it follows the
/// library and the stats as they change.
public struct SmartRules: Codable, Equatable, Sendable {
    public enum Match: String, Codable, CaseIterable, Sendable {
        /// Every rule holds.
        case all
        /// At least one rule holds.
        case any
    }

    public var match: Match
    /// No rules matches every track.
    public var rules: [SmartRule]
    public var limit: SmartLimit?

    public init(match: Match, rules: [SmartRule], limit: SmartLimit? = nil) {
        self.match = match
        self.rules = rules
        self.limit = limit
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case match, rules, limit
    }

    public init(from decoder: any Decoder) throws {
        let container = try strictContainer(decoder, CodingKeys.self)
        match = try container.decode(Match.self, forKey: .match)
        rules = try container.decode([SmartRule].self, forKey: .rules)
        limit = try container.decodeIfPresent(SmartLimit.self, forKey: .limit)
    }

    /// The rules as stored.
    public func json() throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return String(decoding: try encoder.encode(self), as: UTF8.self)
    }

    /// Reads stored rules, failing on any key, field or value this build doesn't know.
    public init(json: String) throws {
        self = try JSONDecoder().decode(SmartRules.self, from: Data(json.utf8))
    }
}

/// One rule: a field, how it compares, and what with.
public struct SmartRule: Codable, Equatable, Sendable {
    public var field: SmartField
    public var comparison: SmartComparison
    public var value: SmartValue

    public init(_ field: SmartField, _ comparison: SmartComparison, _ value: SmartValue) {
        self.field = field
        self.comparison = comparison
        self.value = value
    }

    /// The most text a rule compares with, in UTF-8 bytes: escaped and folded, it stays under
    /// SQLite's limit on a LIKE pattern.
    static let maximumTextBytes = 10_000
    static let textTooLong = "a rule's text is at most \(maximumTextBytes) bytes"

    /// Why the rule can't be compiled, or nil when it can: the comparison must suit the field,
    /// and the value must be text for a text field and a whole number otherwise.
    public var problem: String? {
        guard SmartComparison.comparisons(for: field).contains(comparison) else {
            return "\(field.rawValue) can't be compared with \(comparison.rawValue)"
        }
        switch (field.kind, value) {
        case (.text, .text(let text)):
            // SQLite's LIKE refuses a pattern over 50,000 bytes, and stops at a NUL.
            if text.utf8.count > SmartRule.maximumTextBytes { return SmartRule.textTooLong }
            if text.contains("\u{0}") { return "a rule's text can't hold a NUL" }
            return nil
        case (.number, .number(let number)), (.date, .number(let number)):
            guard number >= 0 || field.isSigned else {
                return "\(field.rawValue) can't be negative"
            }
            if field == .rating, number > SmartField.maxRating {
                return "a rating is 0 to \(SmartField.maxRating) stars, not \(number)"
            }
            if field.isFlag, number > 1 { return "\(field.rawValue) is 0 or 1, not \(number)" }
            return nil
        case (.text, .number): return "\(field.rawValue) takes text, not a number"
        case (.number, .text), (.date, .text):
            return "\(field.rawValue) takes a whole number, not text"
        }
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case field, comparison, value
    }

    public init(from decoder: any Decoder) throws {
        let container = try strictContainer(decoder, CodingKeys.self)
        field = try container.decode(SmartField.self, forKey: .field)
        comparison = try container.decode(SmartComparison.self, forKey: .comparison)
        value = try container.decode(SmartValue.self, forKey: .value)
        if let problem {
            throw DecodingError.dataCorruptedError(
                forKey: .value, in: container, debugDescription: problem)
        }
    }
}

/// What a rule compares with: text for a text field, a whole number for a number, or a number of
/// days for a date.
public enum SmartValue: Codable, Equatable, Sendable {
    case text(String)
    case number(Int)

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        // Not a whole number means text, whose decode below throws if it isn't that either.
        if let number = try? container.decode(Int.self) {
            self = .number(number)
        } else {
            self = .text(try container.decode(String.self))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .text(let text): try container.encode(text)
        case .number(let number): try container.encode(number)
        }
    }
}

public enum SmartField: String, Codable, CaseIterable, Sendable {
    case title, artist, album, albumArtist, genre, composer, comment, codec, path
    case grouping, mood, work, conductor, lyricist, movementName, originalDate, discSubtitle,
        key, publisher, catalogNumber, barcode, copyright, encoder, description, fileName, fileType,
        discogsReleaseID, discogsMasterID, downloadSource
    case year, trackNumber, discNumber, duration, sampleRate, bitDepth, playCount, skipCount,
        rating
    case trackTotal, discTotal, movementNumber, bpm, bitRate, channels, size, loved, compilation
    case dateAdded, lastPlayed, dateCreated, dateModified
    case cutoff, effectiveBits, dynamicRange, truePeak

    public enum Kind: Sendable {
        case text
        /// Durations in seconds, sample rates in hertz, ratings in stars.
        case number
        /// Compared in days before now.
        case date
    }

    /// Ratings are whole stars, 1 to this; 0 is unrated.
    public static let maxRating = 5

    public var kind: Kind {
        switch self {
        case .title, .artist, .album, .albumArtist, .genre, .composer, .comment, .codec, .path,
            .grouping, .mood, .work, .conductor, .lyricist, .movementName, .originalDate,
            .discSubtitle,
            .key, .publisher, .catalogNumber, .barcode, .copyright, .encoder, .description,
            .fileName, .fileType, .discogsReleaseID, .discogsMasterID, .downloadSource:
            .text
        case .year, .trackNumber, .discNumber, .duration, .sampleRate, .bitDepth, .playCount,
            .skipCount, .rating, .trackTotal, .discTotal, .movementNumber, .bpm, .bitRate,
            .channels, .size, .loved, .compilation, .cutoff, .effectiveBits, .dynamicRange,
            .truePeak:
            .number
        case .dateAdded, .lastPlayed, .dateCreated, .dateModified: .date
        }
    }

    /// Yes or no, compared as 1 or 0.
    var isFlag: Bool { self == .loved || self == .compilation }

    /// A true peak is in decibels of full scale, under 0 but for overs, and compares as
    /// measured: rounded to a whole decibel, "is more than 0" would miss an over of 0.4 dB.
    var isSigned: Bool { self == .truePeak }

    /// The track table column the field compares, where the names match; nil for Download
    /// Source, which no column shows (ADR 0207).
    public var column: TrackColumn? { TrackColumn(rawValue: rawValue) }

    /// The SQL the rule compares, over the tables `TrackColumn.expression` names. The names and
    /// titles are the folded sort columns, which a folded value matches whatever its case and
    /// accents. Numbers but true peaks compare as whole numbers, so a duration of 200.4 seconds
    /// "is 200", as the table shows it; sizes compare in megabytes, bit rates in kilobits a
    /// second and cutoffs in hertz. A file not analyzed has no measures, so no rule on one
    /// holds for it but "isn't". The Discogs IDs compare as written, not as the numbers they
    /// sort by, so "Discogs Release ID is" nothing picks the tracks without one. Download
    /// Source is its title, nil for a release with no row, as the empty text.
    var expression: String {
        let expression =
            switch self {
            case .size: "f.size_bytes / 1000000.0"
            case .discogsReleaseID: "t.discogs_release_id"
            case .discogsMasterID: "t.discogs_master_id"
            case .downloadSource:
                "CASE ds.source "
                    + DownloadSource.allCases.map { "WHEN '\($0.rawValue)' THEN '\($0.title)'" }
                    .joined(separator: " ") + " END"
            default: column!.expression
            }
        return kind == .number && !isSigned ? "CAST(\(expression) AS INTEGER)" : expression
    }

    /// Whether `expression` is a folded sort key, so the typed value is folded the same way.
    var isFolded: Bool {
        switch self {
        case .title, .artist, .album, .albumArtist, .genre: true
        default: false
        }
    }

    /// Whether the field's text is often a list, which "has" splits into its parts: genres and
    /// styles as YATE writes them, and labels (ADR 0135).
    var isList: Bool {
        switch self {
        case .genre, .mood, .grouping, .publisher: true
        default: false
        }
    }
}

public enum SmartComparison: String, Codable, CaseIterable, Sendable {
    case contains, doesNotContain, `is`, isNot, startsWith, endsWith
    /// One of the parts of a list field's value is the text, whole (ADR 0135).
    case has
    case doesNotHave
    case greaterThan, lessThan
    /// Within the last so many days.
    case inLast
    /// Not within the last so many days, or never.
    case notInLast

    /// The comparisons that suit `field`, in the order the editor lists them.
    public static func comparisons(for field: SmartField) -> [SmartComparison] {
        switch field.kind {
        case .text:
            [.contains, .doesNotContain, .is, .isNot, .startsWith, .endsWith]
                + (field.isList ? [.has, .doesNotHave] : [])
        case .number: [.is, .isNot, .greaterThan, .lessThan]
        case .date: [.inLast, .notInLast]
        }
    }
}

/// At most `count` of the matching tracks, the first ones by `order`.
public struct SmartLimit: Codable, Equatable, Sendable {
    public var count: Int
    public var order: SmartOrder

    public init(count: Int, order: SmartOrder) {
        self.count = count
        self.order = order
    }

    /// Why the limit can't be stored, or nil when it can.
    public var problem: String? { count > 0 ? nil : "a limit needs at least 1 track" }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case count, order
    }

    public init(from decoder: any Decoder) throws {
        let container = try strictContainer(decoder, CodingKeys.self)
        count = try container.decode(Int.self, forKey: .count)
        order = try container.decode(SmartOrder.self, forKey: .order)
        if let problem {
            throw DecodingError.dataCorruptedError(
                forKey: .count, in: container, debugDescription: problem)
        }
    }
}

/// Which tracks a limit keeps.
public enum SmartOrder: String, Codable, CaseIterable, Sendable {
    case title, artist, album, recentlyAdded, recentlyPlayed, mostPlayed, leastPlayed,
        highestRated

    /// The column a limit picks by, and whether the smallest values come first. SQLite puts
    /// nulls, never played, last in a descending order.
    private var column: (TrackColumn, ascending: Bool) {
        switch self {
        case .title: (.title, true)
        case .artist: (.artist, true)
        case .album: (.album, true)
        case .recentlyAdded: (.dateAdded, false)
        case .recentlyPlayed: (.lastPlayed, false)
        case .mostPlayed: (.playCount, false)
        case .leastPlayed: (.playCount, true)
        case .highestRated: (.rating, false)
        }
    }

    /// Ties go by path, which an index rebuild keeps, so the same tracks are picked after one.
    var sql: String {
        let (column, ascending) = column
        return "\(column.expression) \(ascending ? "ASC" : "DESC"), f.path"
    }
}

/// Every join a rule or a sort can need, from tracks `t`. Each joins on a unique key, so SQLite
/// leaves out the ones a statement doesn't use. Every track has a file, so files is a left join
/// only so that it can be left out too. A release id is text in tracks; the integer key
/// compares it as a number, so "42" finds release 42 and "42x" none. Measures join only when made from the file as the index
/// has it, so a file changed since reads as not analyzed.
let trackJoins = """
    LEFT JOIN files f ON f.id = t.file_id
    LEFT JOIN artists ar ON ar.id = t.artist_id
    LEFT JOIN artists aa ON aa.id = t.album_artist_id
    LEFT JOIN artists ga ON ga.id = t.group_artist_id
    LEFT JOIN albums al ON al.id = t.album_id
    LEFT JOIN genres g ON g.id = t.genre_id
    LEFT JOIN paths pa ON pa.id = t.file_id
    LEFT JOIN plays p ON p.path_id = t.file_id
    LEFT JOIN ratings r ON r.path_id = t.file_id
    LEFT JOIN \(lovedTable) lv ON lv.path_id = t.file_id
    LEFT JOIN \(downloadSourcesTable) ds ON ds.release_id = t.discogs_release_id
    LEFT JOIN \(communityRatingsTable) cr ON cr.release_id = t.discogs_release_id
    LEFT JOIN \(currentMeasuresJoin)
    """

private let secondsPerDay = 86_400.0

extension SmartRules {
    /// A condition on tracks `t` that holds for the tracks the rules pick, and the values it
    /// binds. Dates count back from `now`, in seconds since 1970.
    func condition(now: Double) -> (sql: String, values: [(any SQLiteValue)?]) {
        var values: [(any SQLiteValue)?] = []
        let clauses = rules.map { rule in
            let (sql, ruleValues) = rule.condition(now: now)
            values += ruleValues
            return sql
        }
        var sql = "SELECT t.file_id FROM tracks t \(trackJoins)"
        if !clauses.isEmpty {
            sql += " WHERE " + clauses.joined(separator: match == .all ? " AND " : " OR ")
        }
        if let limit {
            sql += " ORDER BY \(limit.order.sql) LIMIT ?"
            values.append(limit.count)
        }
        return ("t.file_id IN (\(sql))", values)
    }
}

extension SmartRule {
    fileprivate func condition(now: Double) -> (String, [(any SQLiteValue)?]) {
        let expression = field.expression
        switch value {
        case .text(let typed):
            let text = field.isFolded ? sortKey(typed) : typed
            let escaped = escapeLike(text)
            // A missing tag is empty text, so "doesn't contain" holds for it.
            let subject = "ifnull(\(expression), '')"
            let like = "\(subject) LIKE ? ESCAPE '\\'"
            let notLike = "\(subject) NOT LIKE ? ESCAPE '\\'"
            switch comparison {
            case .contains: return (like, ["%\(escaped)%"])
            case .doesNotContain: return (notLike, ["%\(escaped)%"])
            case .is: return (like, [escaped])
            case .isNot: return (notLike, [escaped])
            case .startsWith: return (like, ["\(escaped)%"])
            case .endsWith: return (like, ["%\(escaped)"])
            case .has, .doesNotHave:
                // With ", " added at both ends and in place of each " - ", every part of the
                // value has ", " on both sides, so a part matches only whole; a typed list
                // matches those parts in turn.
                let parts = "(', ' || replace(\(subject), ' - ', ', ') || ', ')"
                let pattern = "%, " + escaped.replacingOccurrences(of: " - ", with: ", ") + ", %"
                let not = comparison == .doesNotHave ? "NOT " : ""
                return ("\(parts) \(not)LIKE ? ESCAPE '\\'", [pattern])
            case .greaterThan, .lessThan, .inLast, .notInLast:
                preconditionFailure("\(comparison) on text; SmartRule.problem rejects it")
            }
        case .number(let number):
            switch comparison {
            case .is: return ("\(expression) = ?", [number])
            case .isNot: return ("\(expression) IS NOT ?", [number])
            case .greaterThan: return ("\(expression) > ?", [number])
            case .lessThan: return ("\(expression) < ?", [number])
            case .inLast: return ("\(expression) >= ?", [now - Double(number) * secondsPerDay])
            case .notInLast:
                return (
                    "(\(expression) IS NULL OR \(expression) < ?)",
                    [now - Double(number) * secondsPerDay]
                )
            case .contains, .doesNotContain, .startsWith, .endsWith, .has, .doesNotHave:
                preconditionFailure("\(comparison) on a number; SmartRule.problem rejects it")
            }
        }
    }
}

/// `text` with LIKE's wildcards and the escape character itself escaped.
private func escapeLike(_ text: String) -> String {
    var escaped = ""
    for character in text {
        if character == "%" || character == "_" || character == "\\" { escaped.append("\\") }
        escaped.append(character)
    }
    return escaped
}
