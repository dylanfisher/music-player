import Analysis
import Foundation

/// The rests before a track's heavy hits (plan entry 35 D, ADR 0637): how still what is up comes just
/// before each hit that nothing leads into, 0 to 1. It is as deep as the gap before the hit is long
/// against the gaps round it, and as the hit is heavy against the hits round it, so a lone heavy hit
/// gets a breath in and a steady beat gets none. A rest is no answer: it moves nothing.
///
/// `DropLeadIn` holds the flock by it, as it does in the stop before a drop. Worked out once, as the
/// plan is laid. Values in, values out.
struct HitRests: Equatable {
    /// One rest: when it starts, the hit it ends at, and how deep it comes.
    struct Rest: Equatable {
        var start: Double
        var hit: Double
        var depth: Float
    }

    /// What each drum weighs; a hat gets no rest and ends no gap.
    static let weights: [DeepMap.Hits.Drum: Float] = [.kick: 1, .snare: 1, .tom: 0.8, .clap: 0.8]
    /// A drum's strength is taken against its own in this share of its hits: the kept strengths of
    /// one drum say nothing of another's.
    static let upper: Float = 0.9
    /// What a hit the map holds but doesn't count as heard weighs, so a missed one makes no false gap.
    static let unheard: Float = 0.3
    /// The bars on either side a hit is taken against, and the share of the gaps there that its own
    /// has to be longer than; and the least that one is, in beats.
    static let usualBars = 6.0
    static let usualShare = 0.9
    static let leastBeats = 0.5
    /// How much of the gap is past the usual one, how many times the usual weight the hit has, and the
    /// gap's seconds, each from no rest to a whole one.
    static let lone: ClosedRange<Float> = 0.45...0.8
    static let heavy: ClosedRange<Float> = 0.6...1.4
    static let gap: ClosedRange<Float> = 0.35...1
    /// The longest a rest is, in seconds, the most of the gap it takes, and the share of it that it
    /// comes in over.
    static let longest = 0.4
    static let mostOfGap = 0.5
    static let inShare = 0.5
    /// The depth under which one isn't kept: it wouldn't be seen.
    static let least: Float = 0.05

    /// In the song's order.
    let rests: [Rest]

    /// Those of `hits`, on a beat of `beatSeconds` at a second of the song; nil without them.
    init?(_ hits: DeepMap.Hits?, beatSeconds: (Double) -> Double) {
        guard let hits else { return nil }
        let struck = Self.struck(hits.from(0, to: .infinity), beatSeconds)
        var rests: [Rest] = []
        var (low, high) = (0, 0)
        for index in struck.indices.dropFirst() {
            let (now, beat) = (struck[index], beatSeconds(struck[index].seconds))
            let gap = now.seconds - struck[index - 1].seconds
            let reach = Self.usualBars * Double(Director.barBeats) * beat
            while now.seconds - struck[low].seconds > reach { low += 1 }
            while high < struck.count, struck[high].seconds - now.seconds <= reach { high += 1 }
            let long = TrackCharacter.smooth(Float(gap), Self.gap)
            guard now.isHeard, long > 0 else { continue }
            let near = (low..<high).filter { $0 != index }
            let gaps = near.filter { $0 > 0 }.map { struck[$0].seconds - struck[$0 - 1].seconds }
                .sorted()
            guard !gaps.isEmpty else { continue }
            let usual = max(
                gaps[Int(Double(gaps.count - 1) * Self.usualShare)], Self.leastBeats * beat)
            let weight = near.reduce(0) { $0 + struck[$1].weight } / Float(near.count)
            let depth =
                long * TrackCharacter.smooth(Float(1 - usual / gap), Self.lone)
                * TrackCharacter.smooth(now.weight / max(weight, 1e-3), Self.heavy)
            guard depth > Self.least else { continue }
            let length = min(Self.longest, Self.mostOfGap * gap)
            rests.append(Rest(start: now.seconds - length, hit: now.seconds, depth: depth))
        }
        self.rests = rests
    }

    /// How deep the rest is at `seconds` into the song: 0 from the hit on.
    func depth(at seconds: Double) -> Float {
        var (low, high) = (0, rests.count)
        while low < high {
            let middle = (low + high) / 2
            if rests[middle].hit > seconds { high = middle } else { low = middle + 1 }
        }
        guard low < rests.count, seconds > rests[low].start else { return 0 }
        let rest = rests[low]
        let into = (seconds - rest.start) / (Self.inShare * (rest.hit - rest.start))
        return rest.depth * TrackCharacter.smooth(Float(into), 0...1)
    }

    /// The drums but the hats, those struck together as one, as the heaviest of them.
    private static func struck(
        _ hits: ArraySlice<DeepMap.Hits.Hit>, _ beatSeconds: (Double) -> Double
    ) -> [(seconds: Double, weight: Float, isHeard: Bool)] {
        var whole: [DeepMap.Hits.Drum: Float] = [:]
        for drum in weights.keys {
            let strengths = hits.filter { $0.drum == drum && $0.isHeard }.map(\.strength).sorted()
            if !strengths.isEmpty {
                whole[drum] = strengths[Int(Float(strengths.count - 1) * upper)]
            }
        }
        var struck: [(seconds: Double, weight: Float, isHeard: Bool)] = []
        for hit in hits {
            guard let drum = weights[hit.drum] else { continue }
            let strength = min(hit.strength / max(whole[hit.drum] ?? 1, 1e-3), 1)
            let weight = drum * strength * (hit.isHeard ? 1 : unheard)
            if let last = struck.last,
                hit.seconds - last.seconds < HitRuns.apartBeats * beatSeconds(hit.seconds)
            {
                struck[struck.count - 1].weight = max(last.weight, weight)
                struck[struck.count - 1].isHeard = last.isHeard || hit.isHeard
            } else {
                struck.append((hit.seconds, weight, hit.isHeard))
            }
        }
        return struck
    }
}
