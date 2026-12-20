import Foundation

/// Where the flock's order turns over (plan entry 6, ADR 0469): for an alignment, the noise at
/// which the cells of the Flock and Noise scene score `order`, half way between a boil and a
/// stream, measured by `FlockTransitionTable` with the director off. Both in the steer pass's
/// units: the alignment its steering is multiplied by, the noise its Order and Disorder.
enum FlockTransition {
    /// The cells' order the table is measured at.
    static let order: Float = 0.5
    /// The counts, alignments and flow strengths measured.
    static let counts = [32_768, 262_144]
    static let alignments: [Float] = [2, 8, 30]
    static let flows: [Float] = [0, Float(Tune.flowStrength.defaultValue)]
    /// The noise at the transition, by flow, then count, then alignment: one bisection of six
    /// runs of 600 frames a point on a Mac17,6, 2026-12-20. More particles
    /// order at more noise, and the flow orders the cells itself, most at a low alignment.
    static let noise: [[[Float]]] = [
        [[0.031, 0.174, 0.554], [0.059, 0.223, 0.711]],
        [[0.147, 0.263, 0.602], [0.160, 0.286, 0.772]],
    ]

    /// The noise at the transition for `alignment`, between the measured points on a log scale
    /// of the alignment and the count and a straight one of the flow, each held at its ends,
    /// but under the least alignment, where the flock orders only with almost no noise, falling
    /// with it to 0.
    static func noise(alignment: Float, particles: Int, flow: Float) -> Float {
        guard alignment > 0 else { return 0 }
        let a = place(log(alignment), in: alignments.map { log($0) })
        let c = place(log(Float(particles)), in: counts.map { log(Float($0)) })
        let f = place(flow, in: flows)
        func at(_ flow: Int, _ count: Int) -> Float {
            let row = noise[flow][count]
            return row[a.index] + (row[a.index + 1] - row[a.index]) * a.share
        }
        func across(_ flow: Int) -> Float {
            at(flow, c.index) + (at(flow, c.index + 1) - at(flow, c.index)) * c.share
        }
        let measured = across(f.index) + (across(f.index + 1) - across(f.index)) * f.share
        return measured * min(alignment / alignments[0], 1)
    }

    /// Where `value` falls among `points`, which rise: the point below and the share of the
    /// way to the next, held to the ends.
    private static func place(_ value: Float, in points: [Float]) -> (index: Int, share: Float) {
        guard points.count > 1 else { return (0, 0) }
        var index = 0
        while index < points.count - 2 && value > points[index + 1] { index += 1 }
        let share = (value - points[index]) / (points[index + 1] - points[index])
        return (index, min(max(share, 0), 1))
    }
}
