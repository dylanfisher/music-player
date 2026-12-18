/// The label a development build's visualizer window shows at its top left for a few seconds
/// after each key of the audition (ADR 0449): a line naming the scene, the formation, palette
/// and camera move on screen, and a line saying what the key did, not every value. Its names
/// are the panel's: each axis's option labels and each value's row title.
package struct LookCaption: Equatable, Sendable {
    package var lines: [String]

    package var text: String { lines.joined(separator: "\n") }

    /// The numbers a minor roll names, of the three it moves.
    static let namedNumbers = 3

    /// "Lattice · Ember · Orbit": the formation, the palette and the camera's move of `look`.
    static func scene(_ look: Look) -> String {
        [look.formation.label, look.palette.label, look.camera.label].joined(separator: " · ")
    }

    /// After R: "roll 7 · minor: trail length up, flow scale down", the numbers that moved.
    static func minor(roll: Int, from: LookGenes, to: LookGenes) -> LookCaption {
        let moved = Tune.genes.filter { !Tune.lookAxes.contains($0) && from[$0] != to[$0] }
        let named = moved.prefix(namedNumbers).map {
            "\($0.label.lowercased()) \(to[$0] > from[$0] ? "up" : "down")"
        }
        return LookCaption(
            lines: [scene(to.look), "roll \(roll) · minor: " + named.joined(separator: ", ")])
    }

    /// After G: "roll 8 · major: formation Lattice, orbs 6", each axis that changed with its
    /// option.
    static func major(roll: Int, from: LookGenes, to: LookGenes) -> LookCaption {
        let (was, look) = (from.look, to.look)
        let changed: [(Tune, String, Bool)] = [
            (.formation, look.formation.label, was.formation != look.formation),
            (.palette, look.palette.label, was.palette != look.palette),
            (.cameraMove, look.camera.label, was.camera != look.camera),
            (.brightnessLaw, look.law.label, was.law != look.law),
            (.orbArrangement, look.arrangement.label, was.arrangement != look.arrangement),
            (.orbCount, "\(look.orbs)", was.orbs != look.orbs),
        ]
        let named = changed.filter(\.2).map { "\($0.0.label.lowercased()) \($0.1)" }
        return LookCaption(
            lines: [scene(look), "roll \(roll) · major: " + named.joined(separator: ", ")])
    }

    /// After Left or Right: "roll 3 of 7".
    static func step(roll: Int, of rolls: Int, genes: LookGenes) -> LookCaption {
        LookCaption(lines: [scene(genes.look), "roll \(roll) of \(rolls)"])
    }

    /// After a recall or W: with one slot filled, "A Alphawave 7:24 · B empty"; with both,
    /// the middle, "A Alphawave 7:24 ↔ B Resist 1:32 · 40% · mingle", at the share scrolled to.
    static func slots(
        _ slots: [LookAudition.Recalled?], share: Double, kind: LookMiddle.Kind,
        genes: LookGenes
    ) -> LookCaption {
        let named = zip(LookAudition.slotNames, slots).map {
            "\($0) \($1?.title ?? LookAudition.emptySlot)"
        }
        let second =
            slots.allSatisfy { $0 != nil }
            ? named.joined(separator: " ↔ ")
                + " · \(percent(share))% · \(kind.rawValue)"
            : named.joined(separator: " · ")
        return LookCaption(lines: [scene(genes.look), second])
    }

    /// A share as the label writes it, in whole percent.
    static func percent(_ share: Double) -> Int { Int((share * 100).rounded()) }

    /// After H: "roll 9 · bred: A Alphawave 7:24 × B Resist 1:32", the parents by their
    /// slots' titles.
    static func bred(roll: Int, a: String, b: String, genes: LookGenes) -> LookCaption {
        LookCaption(lines: [scene(genes.look), "roll \(roll) · bred: A \(a) × B \(b)"])
    }

    /// After H with fewer than two slots filled: why, and the slots as they are, none while
    /// the mode is off.
    static func unbred(_ slots: [LookAudition.Recalled?]?) -> LookCaption {
        let why = "no breed: 1 to 9 recall kept looks into A and B"
        guard let slots else { return LookCaption(lines: [why]) }
        let named = zip(LookAudition.slotNames, slots).map {
            "\($0) \($1?.title ?? LookAudition.emptySlot)"
        }
        return LookCaption(lines: [why, named.joined(separator: " · ")])
    }

    /// After Y or X: "kept" or "rejected", under the scene kept.
    package static func verdict(_ verdict: LookKeep.Verdict, genes: LookGenes) -> LookCaption {
        LookCaption(lines: [scene(genes.look), verdict.rawValue])
    }

    /// After A turns the mode on: the look on screen, held as it is.
    static func on(_ look: Look) -> LookCaption {
        LookCaption(lines: ["audition on · " + scene(look)])
    }

    /// After A turns the mode off: the director's look it eases back to.
    static func off(_ look: Look) -> LookCaption {
        LookCaption(lines: ["audition off · " + scene(look)])
    }
}
