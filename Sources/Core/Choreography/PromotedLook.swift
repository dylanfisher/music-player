import Analysis
import Foundation

/// A look the owner kept in the audition that an agent promoted into the checked-in table
/// (`PromotedLook.table`, item 26 slice 4, ADR 0451): the keep's folder's name, what it was
/// kept on, every gene's value as the tuning text writes it, and for a middle its pair. The
/// director weighs its picks by those whose reading is near the music's now (`KeptPull`).
package struct PromotedLook: Equatable, Sendable {
    /// The music's reading a look was kept on: the camera's tier, the section's kind where a
    /// map gave one, and the intensity, 0 to 1.
    struct Reading: Equatable, Sendable {
        var tier: CameraTier
        var section: SongSection.Kind?
        var energy: Float

        /// How far the intensity may be from the kept one's for the music to be near it.
        static let energyBand: Float = 0.25

        /// Whether music in `tier`, in a section of `kind` (nil with no map), at `energy` is
        /// near this reading: the same tier, the same kind where both are known, the energy
        /// within `energyBand`.
        func near(tier: CameraTier, section kind: SongSection.Kind?, energy: Float) -> Bool {
            guard tier == self.tier, abs(energy - self.energy) <= Self.energyBand else {
                return false
            }
            guard let kind, let section else { return true }
            return kind == section
        }
    }

    /// The keeps a middle was made between, A then B, by their folders' names, the share from
    /// A to B and how they were mixed (ADR 0448).
    struct Pair: Equatable, Sendable {
        var a: String
        var b: String
        var share: Double
        var kind: LookMiddle.Kind
    }

    /// The keep's folder's name, the time it was kept.
    var keep: String
    /// The track and the time into it, for a reader.
    var title: String
    var reading: Reading
    var genes: [String: String]
    var pair: Pair? = nil

    /// The look promoted; throws naming a gene missing or a value the panel doesn't take.
    func look() throws -> LookGenes { try LookGenes(text: genes) }

    /// The entry for `keep`, kept in the folder `name`; throws naming what its snapshot lacks
    /// of a reading: the camera's tier, or the intensity.
    static func promoting(_ keep: LookKeep, name: String) throws -> PromotedLook {
        let frame = keep.snapshot.frame
        guard case .text(let tierText) = frame.camera[Director.tierField],
            let tier = CameraTier(name: tierText)
        else { throw Unread.reading("the camera's tier") }
        guard case .number(let energy) = frame.reading?["intensity"] else {
            throw Unread.reading("the intensity")
        }
        var section: SongSection.Kind?
        if case .text(let kind) = frame.reading?["section.kind"] {
            section = SongSection.Kind(rawValue: kind)
        }
        let pair = keep.middle.map { middle in
            Pair(
                a: middle.parents[0].keep, b: middle.parents[1].keep, share: middle.share,
                kind: middle.kind)
        }
        return PromotedLook(
            keep: name, title: title(of: keep.snapshot.track),
            reading: Reading(tier: tier, section: section, energy: Float(energy)),
            genes: keep.genes, pair: pair)
    }

    enum Unread: Error, CustomStringConvertible, Equatable {
        case reading(String)

        var description: String {
            switch self {
            case .reading(let what): "its snapshot has no reading of \(what)"
            }
        }
    }

    /// The track's title and the time into it, `Alphawave 7:24`.
    static func title(of track: VisualizerSnapshot.Track?) -> String {
        guard let track else { return "(nothing playing)" }
        guard let seconds = track.seconds else { return track.title }
        let whole = Int(seconds)
        return String(format: "%@ %d:%02d", track.title, whole / 60, whole % 60)
    }

    /// The entry as the table's source writes it, for an agent to paste into
    /// `PromotedLooks.swift`; the formatter lays it out.
    var source: String {
        let section = reading.section.map { ".\($0.rawValue)" } ?? "nil"
        let energy = String(format: "%.2f", reading.energy)
        var lines = [
            "PromotedLook(",
            "    keep: \(quoted(keep)), title: \(quoted(title)),",
            "    reading: .init(tier: .\(reading.tier), section: \(section), energy: \(energy)),",
        ]
        if let pair {
            lines.append(
                "    pair: .init(a: \(quoted(pair.a)), b: \(quoted(pair.b)), share: "
                    + "\(String(format: "%.3f", pair.share)), kind: .\(pair.kind.rawValue)),")
        }
        lines.append("    genes: \"\"\"")
        for name in genes.keys.sorted() { lines.append("        \(name) \(genes[name]!)") }
        lines.append("        \"\"\"),")
        return lines.joined(separator: "\n")
    }

    /// The table's line for `keep`, kept in the folder `name`: a kept look's entry, a
    /// rejected one's formation and palette as `rejected` writes them.
    package static func source(of keep: LookKeep, name: String) throws -> String {
        switch keep.verdict {
        case .kept: return try promoting(keep, name: name).source
        case .rejected:
            let look = try keep.look().look
            return "(.\(look.formation), .\(look.palette)),  // \(name)"
        }
    }

    private func quoted(_ text: String) -> String { "\"\(text)\"" }

    /// An entry read for the director: its look's axes and numbers.
    struct Read: Sendable {
        var keep: String
        var reading: Reading
        var look: Look
        var numbers: [Tune: Double]
    }

    /// `table`, read: every entry holds every gene (`PromotedLooksTests`).
    static let read: [Read] = table.map { entry in
        do {
            let genes = try entry.look()
            var numbers: [Tune: Double] = [:]
            for tune in Tune.genes where !Tune.lookAxes.contains(tune) {
                numbers[tune] = genes[tune]
            }
            return Read(
                keep: entry.keep, reading: entry.reading, look: genes.look, numbers: numbers)
        } catch {
            preconditionFailure("the promoted look \(entry.keep) doesn't read: \(error)")
        }
    }
}

extension PromotedLook {
    /// An entry whose genes are `text`, a gene a line, its name, a space and its value.
    init(keep: String, title: String, reading: Reading, pair: Pair? = nil, genes text: String) {
        var genes: [String: String] = [:]
        for line in text.split(separator: "\n") {
            let parts = line.split(separator: " ", maxSplits: 1)
            precondition(parts.count == 2, "the promoted look \(keep) has a line \(line)")
            genes[String(parts[0])] = String(parts[1])
        }
        self.init(keep: keep, title: title, reading: reading, genes: genes, pair: pair)
    }
}

extension CameraTier {
    /// The tier a snapshot names, as `SnapshotValue` writes a case: `calm`, `medium`, `hard`.
    init?(name: String) {
        guard let tier = [Self.calm, .medium, .hard].first(where: { "\($0)" == name }) else {
            return nil
        }
        self = tier
    }
}
