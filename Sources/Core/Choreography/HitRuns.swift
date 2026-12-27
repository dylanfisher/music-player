import Analysis
import Foundation

/// How far each of the map's hits is in a run of them, as a roll or a fill (plan entry 35 D, ADR
/// 0637), 0 to 1, a value a hit in the map's order. It is read from the hits ahead of one as well as
/// those just past, so a roll is known by its first hits.
///
/// Each hit has a thickness: the hits near it, those nearest counting most. A run is how much thicker
/// that is than the part's usual, more where it also climbs over the bar before. So a steady part is
/// no run however fast it goes, and a roll that goes on for bars becomes the usual. No count says
/// what a fill is. Worked out once, as the plan is laid. Values in, values out.
struct HitRuns: Equatable {
    /// What each drum adds. The hats run through everything.
    static let weights: [DeepMap.Hits.Drum: Float] = [
        .kick: 0.6, .snare: 1, .tom: 1, .clap: 1, .hat: 0.1,
    ]
    /// The beats over which a hit counts by e less in another's thickness, and the least two are
    /// apart: nearer, they are one instant, as its heaviest drum.
    static let nearBeats = 0.5
    static let apartBeats = 0.12
    /// The bars on either side whose thickness is the part's usual, but for the one around the hit,
    /// and what is added to it, so that a few hits in a rest are no run.
    static let usualBars = 6.0
    static let bare: Float = 0.1
    /// How many times the usual thickness starts a run and is wholly one; how many times the bar
    /// before's is a whole climb, and the share of a run that doesn't climb.
    static let over: ClosedRange<Float> = 1.25...1.9
    static let climbs: ClosedRange<Float> = 1...1.5
    static let level: Float = 0.7
    /// How much the hits near one add against its own weight, from where it is in a run at all to
    /// where it wholly is, so a heavy hit alone is none.
    static let company: ClosedRange<Float> = 0.4...1.2

    /// How far each hit is in a run.
    let values: [Float]

    /// The drums struck together, and how thick the hits are there.
    private struct Instant {
        var seconds: Double
        var weight: Float
        var thickness: Float = 0
    }

    /// Those of `hits`, on a beat of `beatSeconds` at a second of the song; nil without them.
    init?(_ hits: DeepMap.Hits?, beatSeconds: (Double) -> Double) {
        guard let hits else { return nil }
        let all = hits.from(0, to: .infinity)
        var instants: [Instant] = []
        var numbers = [Int?](repeating: nil, count: all.count)
        for (index, hit) in zip(all.indices, all) where hit.isHeard {
            let weight = Self.weights[hit.drum] ?? 0
            if let last = instants.last,
                hit.seconds - last.seconds < Self.apartBeats * beatSeconds(hit.seconds)
            {
                instants[instants.count - 1].weight = max(last.weight, weight)
            } else {
                instants.append(Instant(seconds: hit.seconds, weight: weight))
            }
            numbers[index] = instants.count - 1
        }
        let beats = instants.map { beatSeconds($0.seconds) }
        var (low, high) = (0, 0)
        /// The instants within `reach` seconds of the one at `index`, which only goes up.
        func near(_ index: Int, _ reach: Double) -> Range<Int> {
            while instants[index].seconds - instants[low].seconds > reach { low += 1 }
            high = max(high, index)
            while high < instants.count, instants[high].seconds - instants[index].seconds <= reach {
                high += 1
            }
            return low..<high
        }
        for index in instants.indices {
            let span = Self.nearBeats * beats[index]
            instants[index].thickness = near(index, 4 * span).reduce(0) { sum, other in
                let apart = abs(instants[other].seconds - instants[index].seconds)
                return sum + instants[other].weight * Float(exp(-apart / span))
            }
        }
        (low, high) = (0, 0)
        let runs = instants.indices.map { index -> Float in
            let (now, bar) = (instants[index], Double(Director.barBeats) * beats[index])
            let round = near(index, Self.usualBars * bar)
            func mean(_ isIn: (Double) -> Bool) -> Float? {
                var (sum, weight): (Float, Float) = (0, 0)
                for other in round where isIn(instants[other].seconds - now.seconds) {
                    sum += instants[other].weight * instants[other].thickness
                    weight += instants[other].weight
                }
                return weight > 0 ? sum / weight : nil
            }
            guard let usual = mean({ abs($0) > bar }) else { return 0 }
            let before = mean { $0 >= -bar && $0 <= -Self.nearBeats * beats[index] } ?? usual
            func times(_ other: Float) -> Float { now.thickness / (other + Self.bare) }
            let others = now.thickness / max(now.weight, 1e-3) - 1
            return TrackCharacter.smooth(times(usual), Self.over)
                * TrackCharacter.smooth(others, Self.company)
                * (Self.level + (1 - Self.level) * TrackCharacter.smooth(times(before), Self.climbs))
        }
        values = numbers.map { $0.map { runs[$0] } ?? 0 }
    }
}
