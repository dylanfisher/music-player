import Analysis
import Foundation

/// A steady cycle on a track with no beat grid (ADR 0545): the bars its swells and its parts'
/// edges fall on, four to a cycle, and which of the four the swells mostly land on, the turn.
/// Read from the map alone as the plan is laid. It follows the bars as they drift, over the
/// stretch that keeps to them only; where the events don't, nothing is said. Values in, values
/// out.
struct SongCycle: Equatable {
    /// An event on a bar line.
    struct Knot: Equatable {
        var seconds: Double
        var bar: Int
    }

    /// Where a moment stands in the cycle.
    struct Place: Equatable {
        /// Which bar line since the cycle's first turn, its fraction how far into the bar. Every
        /// fourth is a turn.
        var bar: Double
        var barSeconds: Double

        /// The bars since the last turn, 0 up to 4.
        var into: Double { bar - Double(turn * bars) }
        /// The last turn's number.
        var turn: Int { Int((bar / Double(bars)).rounded(.down)) }
        /// Whether it is on a turn, within `SongCycle.near` of a bar.
        var isTurn: Bool { min(into, Double(bars) - into) <= near }
    }

    /// The bars of a cycle, and how near a line counts as on it, in bars.
    static let bars = 4
    static let near = 0.12
    /// The seconds a bar may have: under a factor of two, so a bar and its half can't both fit.
    static let barSeconds = 2.4..<4.8
    /// The seconds a window of events is searched over, the step from one to the next, and the
    /// fewest events in it.
    static let window = 200.0
    static let step = 40.0
    static let leastEvents = 8
    /// The least the events of the best window must keep to one bar: their count times the square
    /// of how far they agree, whose chance falls as its negative exponential. Random events
    /// reached 12 in 60 tracks of 18 minutes, the maps with no such cycle 8, and Untitled59 21.
    static let leastScore = 14.0
    /// How much of an event's distance off its line moves the lines after it, and the bar.
    static let phaseShare = 0.35
    static let barShare = 0.05
    /// The share of the swells the turn must have, of the four bars.
    static let leastTurn: Float = 0.38
    /// The least a rise is that counts.
    static let leastRise: Float = 0.5

    /// The events on the bars, in order, their bars counted from a turn.
    let knots: [Knot]
    /// The bar's mean length over the stretch.
    let barSeconds: Double
    /// How sure it is, 0 to 1: how well the best window agrees, and the share of the stretch's
    /// events on a bar.
    let sure: Float

    var stretch: ClosedRange<Double> { knots.first!.seconds...knots.last!.seconds }

    /// Where `seconds` stands, nil outside the stretch.
    func place(at seconds: Double) -> Place? {
        guard stretch.contains(seconds) else { return nil }
        let after = max(knots.firstIndex { $0.seconds >= seconds } ?? 0, 1)
        let (from, to) = (knots[after - 1], knots[after])
        let bar = (to.seconds - from.seconds) / Double(to.bar - from.bar)
        return Place(bar: Double(from.bar) + (seconds - from.seconds) / bar, barSeconds: bar)
    }

    /// The cycle of `map` whose turns of the intensity are `rises`, nil where nothing keeps to one.
    init?(_ found: FoundDrops, rises: [FoundDrops.Rise]) {
        let swells = rises.filter { $0.rise >= Self.leastRise }.map {
            (seconds: found.height(of: $0), weight: $0.rise)
        }
        // A part's edge beside a swell is the swell's.
        let edges = found.map.sections.dropFirst().map(\.startSeconds).filter { edge in
            !swells.contains { abs($0.seconds - edge) <= 1 }
        }
        let events = (swells.map(\.seconds) + edges).sorted()
        guard let best = Self.steadiest(events, over: found.map.durationSeconds),
            best.score >= Self.leastScore
        else { return nil }
        let middle = best.from + Self.window / 2
        let line = best.phase + ((middle - best.phase) / best.bar).rounded() * best.bar
        let later = Self.follow(events.filter { $0 >= line - 0.5 * best.bar }, line, best.bar)
        let earlier = Self.follow(
            events.filter { $0 < line - 0.5 * best.bar }.reversed(), line, best.bar)
        let on = (earlier.on.reversed() + later.on)
        // Two events on one bar are one knot.
        let kept = on.enumerated().filter {
            $0.offset == 0 || on[$0.offset - 1].bar < $0.element.bar
        }
        .map(\.element)
        guard kept.count >= Self.leastEvents, let first = kept.first, let last = kept.last else {
            return nil
        }
        var votes = [Float](repeating: 0, count: Self.bars)
        for swell in swells {
            guard let knot = kept.first(where: { $0.seconds == swell.seconds }) else { continue }
            votes[Self.place(knot.bar)] += swell.weight
        }
        let most = votes.max()!
        guard most > 0, most >= Self.leastTurn * votes.reduce(0, +) else { return nil }
        // Counted from the turn at or before the first.
        let turn = votes.firstIndex(of: most)!
        let zero = first.bar - Self.place(first.bar - turn)
        knots = kept.map { Knot(seconds: $0.seconds, bar: $0.bar - zero) }
        barSeconds = (last.seconds - first.seconds) / Double(last.bar - first.bar)
        let met = Double(on.count) / Double(on.count + earlier.missed + later.missed)
        sure = Float(best.agreement * met)
    }

    /// The cycle of `map`, whatever its beat; nil with none.
    static func find(in map: SongMap) -> SongCycle? {
        guard map.frameCount > 0 else { return nil }
        let found = FoundDrops(map: map)
        return SongCycle(found, rises: found.rises())
    }

    /// "a cycle of 13.6 s from 2:29 to 14:28", for the log.
    var summary: String {
        func clock(_ seconds: Double) -> String {
            String(format: "%d:%02d", Int(seconds) / 60, Int(seconds) % 60)
        }
        return String(format: "a cycle of %.1f s from ", barSeconds * Double(Self.bars))
            + clock(stretch.lowerBound) + " to " + clock(stretch.upperBound)
    }

    /// `bar`'s place in a cycle, 0 to 3.
    private static func place(_ bar: Int) -> Int { ((bar % bars) + bars) % bars }

    private struct Steadiest {
        var score = 0.0
        var agreement = 0.0
        var bar = 0.0
        var phase = 0.0
        var from = 0.0
    }

    /// The window and bar the events keep to best.
    private static func steadiest(_ events: [Double], over duration: Double) -> Steadiest? {
        var best: Steadiest?
        for from in stride(from: 0, to: max(duration - window, 0) + step, by: step) {
            let near = events.filter { $0 >= from && $0 < from + window }
            guard near.count >= leastEvents else { continue }
            var bar = barSeconds.lowerBound
            while bar < barSeconds.upperBound {
                let sum = near.reduce(SIMD2<Double>.zero) { sum, at in
                    let angle = 2 * Double.pi * at / bar
                    return sum + SIMD2(cos(angle), sin(angle))
                }
                let agreement = (sum * sum).sum().squareRoot() / Double(near.count)
                let score = Double(near.count) * agreement * agreement
                if score > best?.score ?? 0 {
                    best = Steadiest(
                        score: score, agreement: agreement, bar: bar,
                        phase: atan2(sum.y, sum.x) / (2 * .pi) * bar, from: from)
                }
                // A tenth of a turn over the window.
                bar += 0.1 * bar * bar / window
            }
        }
        return best
    }

    /// Follows the bars from the one at `line` through `events`, each further from it than the last,
    /// and returns those on a bar, up to where two of three are off it, and how many between them
    /// weren't.
    private static func follow(
        _ events: [Double], _ line: Double, _ bar: Double
    ) -> (on: [Knot], missed: Int) {
        var (line, bar, count) = (line, bar, 0)
        var on: [Knot] = []
        // Whether each of the last three events was on a bar.
        var recent: [Bool] = []
        // The misses so far, and those before the last event on a bar.
        var (missed, inside) = (0, 0)
        for event in events {
            let steps = Int(((event - line) / bar).rounded())
            let off = event - (line + Double(steps) * bar)
            let isOn = abs(off) <= near * bar
            recent = recent.suffix(2) + [isOn]
            if recent.filter({ !$0 }).count >= 2 {
                // A chance one between two misses isn't the cycle's.
                if recent[1], recent.count == 3, !isOn { on.removeLast() }
                break
            }
            count += steps
            line += Double(steps) * bar
            guard isOn else {
                missed += 1
                continue
            }
            line += phaseShare * off
            if steps != 0 { bar += barShare * off / Double(steps) }
            on.append(Knot(seconds: event, bar: count))
            inside = missed
        }
        return (on, inside)
    }
}
