import Analysis
import Foundation

/// Turns inside a section (ADR 0472, plan item 32): where the texture changes though the map
/// placed no boundary. A section is at least 8 s and a breakdown needs the intensity under
/// 0.15, so 13 s without drums at full intensity stays inside one main part. A turn is a
/// layer's strength (`SoundLayers`) stepping down or up by `leastStep` from the `heldBars`
/// bars before a bar to the `heldBars` after it, every bar after past every bar before, or a
/// bar whose surprise (`DeepMap.surprise`) stands `leastSurprise` over its section's mean,
/// which thins out where the level falls `fallenLevel` and fills in where it doesn't. Each is
/// on a bar's start; none within `boundaryBars` of a section's start, which the section
/// answers. Read when a plan is laid, from the stored map. Values in, values out.
enum SectionTurns {
    enum Way: String, Equatable {
        case thinsOut = "thins out"
        case fillsIn = "fills in"
    }

    /// What moved: a layer, or the bar's surprise.
    enum Part: String, Equatable { case drums, bass, voice, surprise }

    struct Turn: Equatable {
        /// The bar's start the turn is on.
        var seconds: Double
        var way: Way
        /// 0 to 1: whole at a step of `wholeStep` or a surprise `wholeSurprise` over the
        /// section's.
        var size: Float
        var part: Part
        /// For a thin-out, the seconds to the next fill-in in its section, or to the
        /// section's end, at most `longestBars`; a surprise's `heldBars`. 0 for a fill-in.
        var length: Double = 0

        var description: String {
            String(format: "%@ %@ at %.1f s, size %.2f", part.rawValue, way.rawValue, seconds, size)
        }
    }

    /// The least step of a layer's strength, about 50 of its 255, and the step of a whole
    /// turn.
    static let leastStep: Float = 0.2
    static let wholeStep: Float = 0.5
    /// The bars a step is read over on each side, and the least it holds.
    static let heldBars = 2
    /// How far a bar's surprise stands over its section's mean for a turn, and for a whole
    /// one, of 1.
    static let leastSurprise: Float = 0.3
    static let wholeSurprise: Float = 0.6
    /// How far the level over a surprising bar must fall under the bars before it to thin out.
    static let fallenLevel: Float = 0.02
    /// The bars around a section's start where no turn is read.
    static let boundaryBars = 2.0
    /// The longest a thin-out answers, in bars.
    static let longestBars = 16.0
    /// The samples a bar's strength is the mean of.
    static let samples = 4

    /// The bars' starts of `map`: the deep map's bars from their first downbeat, else the
    /// grid's beats in fours from its first, each span's so on a track of spans; empty with no
    /// beat.
    static func bars(of map: SongMap) -> [Double] {
        if let spans = map.beat.spans, map.beat.bars == nil {
            // A span that goes on from another with no bars read keeps its fours.
            var into = 0
            return spans.spans.indices.flatMap { index -> [Double] in
                let (grid, bars) = (spans.grid(index), spans.bars(index))
                if !spans.continues(index) { into = 0 }
                let first = bars?.firstDownbeat ?? (4 - into % 4) % 4
                into += grid.count
                return stride(from: first, to: grid.count, by: bars?.beatsPerBar ?? 4).map {
                    grid.seconds(ofBeat: $0)
                }
            }
        }
        guard let grid = map.deep?.bars?.grid ?? map.beats else { return [] }
        let perBar = map.deep?.bars?.beatsPerBar ?? 4
        let first = map.deep?.bars?.firstDownbeat ?? 0
        return stride(from: first, to: grid.count, by: max(perBar, 1)).map {
            grid.seconds(ofBeat: $0)
        }
    }

    /// The turns of `map`, in order.
    static func turns(in map: SongMap) -> [Turn] {
        let bars = bars(of: map)
        guard bars.count > 2 * heldBars else { return [] }
        // Over spans the mean would count the gaps between them.
        let bar =
            map.beat.spans == nil
            ? (bars.last! - bars.first!) / Double(bars.count - 1) : map.beat.barSeconds
        let layers: [(SoundLayers.Layer?, Part)] = [
            (map.layers?.drums, .drums), (map.layers?.bass, .bass), (map.layers?.voice, .voice),
        ]
        let found =
            layers.flatMap { layer, part in layer.map { steps(of: $0, part, bars: bars) } ?? [] }
            + surprises(in: map, bars: bars)
        let starts = map.sections.dropFirst().map(\.startSeconds)
        var kept: [Turn] = []
        for turn in found.sorted(by: { $0.seconds < $1.seconds })
        where !starts.contains(where: { abs($0 - turn.seconds) < boundaryBars * bar - 1e-6 }) {
            // Of two the same way within the held bars, two layers or a layer and its bar's
            // surprise, the larger.
            if let index = kept.lastIndex(where: {
                $0.way == turn.way && turn.seconds - $0.seconds < Double(heldBars) * bar - 1e-6
            }) {
                if turn.size > kept[index].size { kept[index] = turn }
                continue
            }
            kept.append(turn)
        }
        return lengthened(kept, in: map, bar: bar)
    }

    /// The steps of `layer`, each on the bar nearest where its strength first passes halfway.
    static func steps(of layer: SoundLayers.Layer, _ part: Part, bars: [Double]) -> [Turn] {
        let means = bars.indices.dropLast().map { index in
            let (from, to) = (bars[index], bars[index + 1])
            return (0..<samples).reduce(Float(0)) { sum, sample in
                sum
                    + layer.strength(
                        at: from + (Double(sample) + 0.5) / Double(samples) * (to - from))
            } / Float(samples)
        }
        guard means.count >= 2 * heldBars else { return [] }
        var steps: [(bar: Int, step: Float)] = []
        for index in heldBars...(means.count - heldBars) {
            let before = means[(index - heldBars)..<index]
            let after = means[index..<(index + heldBars)]
            let step = (after.reduce(0, +) - before.reduce(0, +)) / Float(heldBars)
            let holds =
                step < 0 ? after.max()! < before.min()! : after.min()! > before.max()!
            guard abs(step) >= leastStep, holds else { continue }
            if let last = steps.last, index - last.bar <= heldBars, (last.step < 0) == (step < 0) {
                if abs(step) > abs(last.step) { steps[steps.count - 1] = (index, step) }
                continue
            }
            steps.append((index, step))
        }
        return steps.map { index, step in
            let before = means[(index - heldBars)..<index].reduce(0, +) / Float(heldBars)
            let middle = before + step / 2
            let from = bars[index - heldBars]
            let passed =
                stride(from: from, to: bars[index + heldBars], by: 0.25).first {
                    step < 0 ? layer.strength(at: $0) <= middle : layer.strength(at: $0) >= middle
                } ?? bars[index]
            let nearest = bars.min { abs($0 - passed) < abs($1 - passed) }!
            return Turn(
                seconds: nearest, way: step < 0 ? .thinsOut : .fillsIn,
                size: min(abs(step) / wholeStep, 1), part: part)
        }
    }

    /// The bars whose surprise stands over their section's mean, each thinning out where the
    /// map's level over it is under the `heldBars` before it.
    static func surprises(in map: SongMap, bars: [Double]) -> [Turn] {
        guard let deep = map.deep, deep.units.count > heldBars else { return [] }
        let units = deep.units
        let surprise = deep.surprise.map { Float($0) / 255 }
        func level(_ from: Double, _ to: Double) -> Float {
            let seconds = stride(from: from, to: to, by: 0.25).map { map.frame(at: $0).level }
            return seconds.isEmpty ? 0 : seconds.reduce(0, +) / Float(seconds.count)
        }
        var turns: [Turn] = []
        for section in map.sections {
            let inside = units.indices.filter {
                units[$0] >= section.startSeconds && units[$0] < section.endSeconds
            }
            guard inside.count > heldBars else { continue }
            let mean = inside.reduce(Float(0)) { $0 + surprise[$1] } / Float(inside.count)
            for index in inside
            where index >= heldBars && index + 1 < units.count
                && surprise[index] - mean >= leastSurprise
            {
                let fell =
                    level(units[index], units[index + 1])
                    < level(units[index - heldBars], units[index]) - fallenLevel
                let at =
                    bars.min { abs($0 - units[index]) < abs($1 - units[index]) } ?? units[index]
                turns.append(
                    Turn(
                        seconds: at, way: fell ? .thinsOut : .fillsIn,
                        size: min((surprise[index] - mean) / wholeSurprise, 1), part: .surprise))
            }
        }
        return turns
    }

    /// `turns` with each thin-out's length.
    static func lengthened(_ turns: [Turn], in map: SongMap, bar: Double) -> [Turn] {
        turns.map { turn in
            guard turn.way == .thinsOut else { return turn }
            var turn = turn
            let end = map.sections[map.section(at: turn.seconds)].endSeconds
            let fill =
                turns.first { $0.way == .fillsIn && $0.seconds > turn.seconds }?.seconds ?? end
            let longest = (turn.part == .surprise ? Double(heldBars) : longestBars) * bar
            turn.length = min(fill, end, turn.seconds + longest) - turn.seconds
            return turn
        }
    }

    /// The turns of `found` the director answers: none within a bar of a planned event or a
    /// fake drop, nor a fill-in within a bar of a bass or layer return (`returns`), which the
    /// return's own answer takes (ADR 0458).
    static func answered(
        _ found: [Turn], events: [SongPlan.Event], returns: [SongPlan.BassReturn], bar: Double
    ) -> [Turn] {
        found.filter { turn in
            !events.contains { abs($0.seconds - turn.seconds) <= bar }
                && !(turn.way == .fillsIn
                    && returns.contains { abs($0.seconds - turn.seconds) <= bar })
        }
    }
}
