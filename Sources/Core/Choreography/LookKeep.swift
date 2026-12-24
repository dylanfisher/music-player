import Foundation

/// A look the owner kept or rejected in the visualizer's audition (ADR 0447), written as
/// `keep.json` beside the frame's PNG: the verdict, every gene's value as the tuning text
/// writes it, for a middle or a bred look its parents (ADR 0448), and a snapshot of the frame
/// (ADR 0377), whose tuning is the values the frame was drawn with and whose reading says what
/// the music was when it was kept. A keep changes nothing in the director.
package struct LookKeep: Codable, Equatable, Sendable {
    package enum Verdict: String, Codable, Sendable {
        case kept, rejected
    }

    /// A middle kept (ADR 0448): its parents, A then B, each the keep it was recalled from by
    /// its folder's name and that keep's genes; the share from A to B on screen; and whether
    /// it blended or mingled them.
    package struct Middle: Codable, Equatable, Sendable {
        struct Parent: Codable, Equatable, Sendable {
            var keep: String
            var genes: [String: String]
        }

        var parents: [Parent]
        var share: Double
        var kind: LookMiddle.Kind
    }

    /// A bred look kept (H): its parents, A then B, as a middle records them, and the seed
    /// its genes were drawn with (`LookAudition.bred`).
    package struct Bred: Codable, Equatable, Sendable {
        var parents: [Middle.Parent]
        var seed: UInt32
    }

    package var verdict: Verdict
    /// For a middle, the genes at its share (`LookGenes.between`).
    package var genes: [String: String]
    package var snapshot: VisualizerSnapshot
    /// Nil for a look that isn't a middle.
    package var middle: Middle?
    /// Nil for a look that wasn't bred.
    package var bred: Bred?

    package init(
        verdict: Verdict, genes: LookGenes, snapshot: VisualizerSnapshot, middle: Middle? = nil,
        bred: Bred? = nil
    ) {
        self.verdict = verdict
        self.genes = genes.text
        self.snapshot = snapshot
        self.middle = middle
        self.bred = bred
    }

    /// The look kept, read back; throws naming the genes missing or a value the panel
    /// doesn't take.
    package func look() throws -> LookGenes { try LookGenes(text: genes) }

    package func encoded() throws -> Data { try VisualizerSnapshot.encoder().encode(self) }

    package static func decoded(_ data: Data) throws -> LookKeep {
        try VisualizerSnapshot.decoder().decode(LookKeep.self, from: data)
    }

    /// The look on screen in one of the owner's snapshots, as a keep: its numbers from the
    /// panel's values it recorded, its axes from the look the director held. Throws naming
    /// what a keep needs that the snapshot lacks: one taken with the director off has no look.
    /// A gene the snapshot has no value for reads at its default.
    package static func seeded(from snapshot: VisualizerSnapshot, verdict: Verdict) throws
        -> LookKeep
    {
        guard let look = snapshot.frame.look else {
            throw LookGenes.Missing(genes: ["the look: it was taken with the director off"])
        }
        var text: [String: String] = [:]
        for setting in snapshot.tuning { text[setting.name] = setting.value }
        for (field, tune) in axisFields {
            switch look[field] {
            case .text(let value): text[tune.rawValue] = value
            case .number(let value): text[tune.rawValue] = TuningValues.text(value, of: tune)
            default: text[tune.rawValue] = nil
            }
        }
        // The track's own scheme, which the panel's values don't hold (ADR 0567).
        if text[Tune.colorSchemes.rawValue] != nil,
            (Double(text[Tune.schemeDraw.rawValue] ?? "") ?? 0) == 0
        {
            for (field, tune) in [
                ("cast.scheme.draw", Tune.schemeDraw), ("cast.scheme.home", .schemeHue),
            ] {
                guard case .number(let value) = snapshot.frame.reading?[field] else { continue }
                text[tune.rawValue] = TuningValues.text(value, of: tune)
            }
        }
        let genes = try LookGenes(text: text.filter { Tune(rawValue: $0.key)?.gene != nil })
        return LookKeep(verdict: verdict, genes: genes, snapshot: snapshot)
    }

    /// The look's fields as `LookStatus` records them, by the gene each gives.
    package static let axisFields: [(field: String, tune: Tune)] = [
        ("look.formation", .formation), ("look.palette", .palette),
        ("look.law", .brightnessLaw), ("look.camera", .cameraMove),
        ("look.arrangement", .orbArrangement), ("look.orbs", .orbCount),
    ]
}
