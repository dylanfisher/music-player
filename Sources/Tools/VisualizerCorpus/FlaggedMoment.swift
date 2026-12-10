import Foundation

/// A moment of a track the sheets draw (ADR 0273): each look's start, each shape's showing,
/// each burst, the quietest and loudest stretch and the manifest's windows, with what a still's
/// label shows: the look, the section of the map and who leads.
struct FlaggedMoment: Equatable {
    enum Kind: String, CaseIterable {
        case look, shape, burst, quiet, loud, window
    }

    var seconds: Double
    var kind: Kind
    /// What it is: the look, the shape and how long it held, the burst's reason, the window's
    /// why.
    var label: String
    /// The formation and palette then.
    var look: String
    /// The map's section then, `-` with none.
    var section: String
    /// Each channel's lead then, as `channel:driver`, `-` for a channel nothing leads yet.
    var leads: String
}

/// The moments as a tab-separated file: a header line, then one moment a line, in time order.
enum FlaggedMoments {
    static let header = "seconds\tkind\tlabel\tlook\tsection\tleads"

    static func text(_ moments: [FlaggedMoment]) -> String {
        ([header]
            + moments.map {
                String(format: "%.3f\t", $0.seconds)
                    + [$0.kind.rawValue, $0.label, $0.look, $0.section, $0.leads].joined(
                        separator: "\t")
            }).joined(separator: "\n") + "\n"
    }

    static func parse(_ text: String) throws -> [FlaggedMoment] {
        var lines = text.split(separator: "\n", omittingEmptySubsequences: true)
        guard lines.first.map(String.init) == header else {
            throw CorpusError.badCache("a moments file without its header")
        }
        lines.removeFirst()
        return try lines.map { line in
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false).map(
                String.init)
            guard fields.count == 6, let seconds = Double(fields[0]),
                let kind = FlaggedMoment.Kind(rawValue: fields[1])
            else { throw CorpusError.badCache("a moments line: \(line)") }
            return FlaggedMoment(
                seconds: seconds, kind: kind, label: fields[2], look: fields[3],
                section: fields[4], leads: fields[5])
        }
    }
}
