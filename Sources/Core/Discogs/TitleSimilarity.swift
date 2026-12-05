/// How alike an album's track titles are to a release's, folded by `CatalogKey.matchKey`,
/// remembered per release title and per folded title: a master's releases mostly share one
/// tracklist, spelled or cased a little differently in some.
final class TitleSimilarity {
    private let albumTitles: [[Unicode.Scalar]]
    private var known: [String: [Double]] = [:]
    private var knownFolded: [[Unicode.Scalar]: [Double]] = [:]
    /// The edit distance's two rows, kept between titles.
    private var previous: [Int] = []
    private var current: [Int] = []

    init(_ titles: [String?]) {
        albumTitles = titles.map {
            Array(CatalogKey.matchKey($0 ?? "", title: true).unicodeScalars)
        }
    }

    /// The similarity, from 0 to 1, of each of the album's titles to `title`.
    func similarities(to title: String) -> [Double] {
        if let similarities = known[title] { return similarities }
        let folded = Array(CatalogKey.matchKey(title, title: true).unicodeScalars)
        let similarities = knownFolded[folded] ?? albumTitles.map { similarity($0, folded) }
        known[title] = similarities
        knownFolded[folded] = similarities
        return similarities
    }

    /// 1 for the same folded title, else one less the edit distance over the longer length,
    /// raised to `MatchThreshold.containedTitle` when one title holds the other. An empty
    /// title is like nothing.
    private func similarity(_ a: [Unicode.Scalar], _ b: [Unicode.Scalar]) -> Double {
        guard !a.isEmpty, !b.isEmpty else { return 0 }
        if a == b { return 1 }
        let (shorter, longer) = a.count <= b.count ? (a, b) : (b, a)
        let ratio = 1 - Double(editDistance(a, b)) / Double(longer.count)
        guard shorter.count >= MatchThreshold.containedLetters, Self.contains(longer, shorter)
        else {
            return ratio
        }
        return max(ratio, MatchThreshold.containedTitle)
    }

    private static func contains(_ text: [Unicode.Scalar], _ part: [Unicode.Scalar]) -> Bool {
        guard part.count <= text.count else { return false }
        for start in 0...(text.count - part.count)
        where text[start..<(start + part.count)].elementsEqual(part) {
            return true
        }
        return false
    }

    /// Levenshtein's distance, a row at a time, in the rows kept from the last title.
    private func editDistance(_ a: [Unicode.Scalar], _ b: [Unicode.Scalar]) -> Int {
        // Taken out while they're written, so each is changed in place.
        var previous = self.previous
        var current = self.current
        self.previous = []
        self.current = []
        defer {
            self.previous = previous
            self.current = current
        }
        if previous.count <= b.count {
            previous = Array(repeating: 0, count: b.count + 1)
            current = previous
        }
        for j in 0...b.count { previous[j] = j }
        for i in 1...a.count {
            current[0] = i
            for j in 1...b.count {
                current[j] = min(
                    previous[j] + 1, current[j - 1] + 1,
                    previous[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
            }
            swap(&previous, &current)
        }
        return previous[b.count]
    }
}
