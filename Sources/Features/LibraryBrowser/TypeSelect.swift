import Foundation
import Library
import Settings

/// Type-to-select: the text typed into a list since the last pause, and the row it picks. A key
/// a second or more after the last one starts a new query, as does any command or a change of
/// list. A repeated letter doesn't cycle: "rr" looks for "rr". A class, so a key command run
/// while a key is routed can reset it from the list's selection change without overlapping an
/// access to the list's own copy.
package final class TypeSelect {
    static let resetSeconds = 1.0

    private(set) var query = ""
    private var lastKey = -Double.infinity
    private let now: () -> Double

    /// `now` is seconds on any steady clock, injected so tests needn't wait.
    init(now: @escaping () -> Double = { ProcessInfo.processInfo.systemUptime }) {
        self.now = now
    }

    /// Whether a query is being typed, so Space joins it instead of playing.
    var isTyping: Bool { !query.isEmpty && now() - lastKey < Self.resetSeconds }

    /// Adds `text` and returns the whole query.
    func add(_ text: String) -> String {
        let time = now()
        if time - lastKey >= Self.resetSeconds { query = "" }
        lastKey = time
        query += text
        return query
    }

    func reset() {
        query = ""
        lastKey = -.infinity
    }

    /// The first of `texts`, in display order, that starts with `query`, ignoring case and
    /// accents, so "ré" finds "Resume".
    static func firstIndex(startingWith query: String, in texts: some Sequence<String>) -> Int? {
        firstIndex(startingWith: query, inFolded: texts.lazy.map(fold))
    }

    /// `firstIndex(startingWith:in:)` over texts already passed through `fold`, so a list folded
    /// once serves every key typed into it.
    package static func firstIndex(
        startingWith query: String, inFolded texts: some Sequence<String>
    )
        -> Int?
    {
        let folded = fold(query)
        for (index, text) in texts.enumerated() where text.hasPrefix(folded) {
            return index
        }
        return nil
    }

    /// `text` without case or accents. ASCII, most names, only lowercases, without Foundation.
    static func fold(_ text: String) -> String {
        guard text.utf8.allSatisfy({ $0 < 0x80 }) else { return foldingAny(text) }
        return String(
            decoding: text.utf8.map { $0 >= 0x41 && $0 <= 0x5A ? $0 + 0x20 : $0 }, as: UTF8.self)
    }

    /// `fold` for any text, through Foundation.
    static func foldingAny(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }
}

/// The text type-to-select matches in a row of a table sorted by `column`: the artist it sorts
/// by, so a compilation grouped under Various Artists isn't found by a track artist's name, or
/// the album or genre when the table sorts by one, else the title.
func typeSelectText(_ name: TrackName, sortedBy column: TrackColumn) -> String {
    switch column {
    case .artist: name.sortArtist ?? ""
    case .album: name.album ?? ""
    case .genre: name.genre ?? ""
    default: name.title
    }
}
