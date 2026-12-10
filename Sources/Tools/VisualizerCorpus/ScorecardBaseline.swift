import Foundation

/// The stored scorecard a run is read against (ADR 0273): each track's figures, and the noise
/// floor beside them: how far each moved when the same build ran twice and when it ran with a
/// second seed. A figure moved when it differs from its baseline by more than its noise.
struct ScorecardBaseline: Codable, Equatable {
    var recorded: String
    var commit: String
    var tracks: [String: Track]

    struct Track: Codable, Equatable {
        var figures: Scorecard.Row
        /// |first − second| with nothing changed, and with the second seed.
        var rerun: Scorecard.Row
        var seeds: Scorecard.Row
    }

    /// The least change that counts as a move, so a float's last digit doesn't.
    static let resolution = 1e-6

    static func load(_ url: URL = CorpusPaths.baseline) throws -> ScorecardBaseline? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try JSONDecoder().decode(ScorecardBaseline.self, from: Data(contentsOf: url))
    }

    func write(_ url: URL = CorpusPaths.baseline) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(self).write(to: url, options: .atomic)
    }

    /// |a − b| for each figure in both rows.
    static func spread(_ a: Scorecard.Row, _ b: Scorecard.Row) -> Scorecard.Row {
        var spread: Scorecard.Row = [:]
        for (name, value) in a {
            if let other = b[name] { spread[name] = abs(value - other) }
        }
        return spread
    }
}
