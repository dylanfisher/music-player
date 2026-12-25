import Foundation

/// The direction the evolving style moves in for some phrases (plan entry 4aa B, ADR 0585):
/// several genes, each up or down at a rate of its own, so they reach a part of the bands
/// together that single small moves seldom do. When its phrases run out the style draws
/// another. The genes in it are of those that may move together (`SharedDrift.tunes`).
struct StyleHeading: Equatable {
    /// The genes one moves, and the phrases it is kept for.
    static let size: ClosedRange<Int> = 4...8
    static let kept: ClosedRange<Int> = 3...6
    /// Each gene's rate, as a share of the style's step a phrase.
    static let rates: ClosedRange<Double> = 0.6...1
    /// Within this share of its band of an end, a gene is drawn away from it.
    static let nearEnd = 0.15
    /// The genes a heading is drawn from.
    static let pool = Tune.styleGenes.filter { SharedDrift.tunes.contains($0) }

    /// Each gene moved and its rate, under 0 for down.
    private(set) var ways: [Tune: Double]
    /// The phrases left.
    var phrases: Int

    var genes: Set<Tune> { Set(ways.keys) }

    /// `genes` a phrase further, each gene by its rate of `step` of its band and no further
    /// than the band's end. Calm music raises no quick gene by as much as it is `calm`. Where
    /// that would loosen the look under `floor`, the genes that make the edge stay.
    func moved(_ genes: LookGenes, step: Double, calm: Double, floor: Double) -> LookGenes {
        let next = moved(genes, step: step, calm: calm, leaving: [])
        let sharp = EvolvingStyle.sharpness(next)
        return sharp >= floor || sharp >= EvolvingStyle.sharpness(genes)
            ? next : moved(genes, step: step, calm: calm, leaving: EvolvingStyle.sharpGenes)
    }

    private func moved(
        _ genes: LookGenes, step: Double, calm: Double, leaving: [Tune]
    ) -> LookGenes {
        var next = genes
        for tune in Self.pool {
            guard let rate = ways[tune], !leaving.contains(tune),
                case .number(let band) = tune.gene
            else { continue }
            let open = rate > 0 && SharedDrift.quick.contains(tune) ? 1 - min(max(calm, 0), 1) : 1
            let value = genes[tune] + rate * open * step * (band.upperBound - band.lowerBound)
            next = next.with(tune, min(max(value, band.lowerBound), band.upperBound))
        }
        return next
    }

    /// A heading from `now`: of `EvolvingStyle.mutations` drawn from `random`, and one toward
    /// the nearest of `homes` once they `pull`, the one whose end scores best by
    /// `EvolvingStyle.pick`, as a single move is picked.
    static func drawn(
        from now: LookGenes, recent: [LookGenes], homes: [LookGenes], pull: Double, floor: Double,
        aim: Double, step: Double, calm: Double, random: inout SeededRandom
    ) -> StyleHeading {
        var candidates = (0..<EvolvingStyle.mutations).map { _ in one(from: now, &random) }
        if pull > 0,
            let home = homes.min(by: {
                EvolvingStyle.distance(now, $0) < EvolvingStyle.distance(now, $1)
            })
        {
            candidates.append(toward(home, from: now, step: step))
        }
        let ends = candidates.map { heading in
            (0..<heading.phrases).reduce(now) { genes, _ in
                heading.moved(genes, step: step, calm: calm, floor: floor)
            }
        }
        let best = EvolvingStyle.pick(
            ends, current: now, recent: recent, floor: floor, aim: aim, homes: homes, pull: pull)
        return candidates[best.flatMap { ends.firstIndex(of: $0) } ?? 0]
    }

    private static func one(from now: LookGenes, _ random: inout SeededRandom) -> StyleHeading {
        func count(_ range: ClosedRange<Int>) -> Int {
            min(range.lowerBound + Int(random.next() * Float(range.count)), range.upperBound)
        }
        var left = pool
        var ways: [Tune: Double] = [:]
        for _ in 0..<count(size) {
            let tune = left.remove(at: min(Int(random.next() * Float(left.count)), left.count - 1))
            let rate = Double(random.next()) * (rates.upperBound - rates.lowerBound)
            let place = EvolvingStyle.place(now[tune], of: tune)
            let up = random.next() < 0.5
            let rises = place < nearEnd || (up && place <= 1 - nearEnd)
            ways[tune] = (rises ? 1 : -1) * (rates.lowerBound + rate)
        }
        return StyleHeading(ways: ways, phrases: count(kept))
    }

    /// The genes furthest from `home`, each at a rate that is there as the phrases run out, or
    /// on its way at the most a gene moves.
    private static func toward(
        _ home: LookGenes, from now: LookGenes, step: Double
    ) -> StyleHeading {
        let gaps = pool.map { tune in
            (
                tune: tune,
                gap: EvolvingStyle.place(home[tune], of: tune)
                    - EvolvingStyle.place(now[tune], of: tune)
            )
        }.sorted { abs($0.gap) > abs($1.gap) }.prefix(size.upperBound)
        let whole = step * Double(kept.lowerBound)
        return StyleHeading(
            ways: Dictionary(
                uniqueKeysWithValues: gaps.map { ($0.tune, min(max($0.gap / whole, -1), 1)) }),
            phrases: kept.lowerBound)
    }

    /// How far the genome shows in the genes that move together, at Evolving Style `weight` and
    /// Shared Drift `drift`: the weight's root at 1, 0.71 for a half, so an end of the genome's
    /// band shows nearer an end; `weight` itself at a drift of 0, or a weight of 0 or 1.
    static func weight(_ weight: Double, drift: Double) -> Double {
        drift > 0 ? pow(weight, 1 - 0.5 * min(drift, 1)) : weight
    }
}
