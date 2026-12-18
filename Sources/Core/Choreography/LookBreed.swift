/// Breeding in the audition (item 26, slice 3): H makes a child of the looks in slots A and
/// B, each gene, axis or number, from one parent or the other, then one minor roll on top, so
/// the child is on neither parent nor the line between them. The child enters the rolls as a
/// roll does, and a keep of it records its parents and its seed.
extension LookAudition {
    /// What the log says when H has no two looks to breed.
    static let noBreed = "no breed: 1 to 9 recall kept looks into A and B first"

    /// The child of `a` and `b` drawn with `seed`: each gene `a`'s or `b`'s by a coin, then
    /// R's minor roll by `step`. One seed gives one child of the same parents.
    static func bred(_ a: LookGenes, _ b: LookGenes, seed: UInt32, step: Double) -> LookGenes {
        var random = SeededRandom(seed: seed)
        var values: [Tune: Double] = [:]
        for tune in Tune.genes { values[tune] = random.next() < 0.5 ? a[tune] : b[tune] }
        return rolled(LookGenes(values: values), major: false, step: step, random: &random)
    }

    /// A child's seed, drawn from the mode's random, so one play's seed gives one sequence of
    /// children; 24 bits, as many as a draw holds.
    static func childSeed(_ random: inout SeededRandom) -> UInt32 {
        UInt32(random.next() * 0x100_0000) & 0xFF_FFFF
    }

    /// The child of the looks in the slots, entered as a roll; or, with fewer than two slots
    /// filled, the label and the log saying why.
    mutating func breed(step: Double) -> String {
        guard isOn, let a = slots[0], let b = slots[1] else {
            tell(.unbred(isOn ? slots : nil))
            return Self.noBreed
        }
        let seed = Self.childSeed(&random)
        let child = Self.bred(a.genes, b.genes, seed: seed, step: step)
        let parents = [a, b].map { LookKeep.Middle.Parent(keep: $0.keep, genes: $0.genes.text) }
        append(child, bred: LookKeep.Bred(parents: parents, seed: seed))
        tell(.bred(roll: index, a: a.title, b: b.title, genes: child))
        return "audition: look \(index) bred from A \(a.label) and B \(b.label), seed \(seed)"
    }
}
