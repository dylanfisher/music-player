import Foundation
import StrictKeys

/// How strongly each bar repeats the ones before it, and how long the loop is (ADR 0627). The
/// units' similarity (`StructureFinder.units`) can't say it: it centers the bands on the track's
/// mean and scales the flux by it, so a track that never changes reads by its noise, and it has
/// four steps a bar, on which a loop's onsets hardly look alike. Here each bar is taken against
/// its own mean alone, in 16ths, so the same loop reads the same in any track. Without bars there
/// is no reading.
enum LoopFinder {
    /// The steps a beat is cut into, and how much of a step before its start belongs to it, since
    /// a hit's flux peaks a little to either side of its place.
    static let stepsPerBeat = 4
    static let stepLead = 0.25
    /// What is added to two bars' power, so silence and a held sound, whose bars have no figure,
    /// aren't alike.
    static let floor: Float = 0.02
    /// The pitches' share of the likeness, the onsets and the levels having half the rest each,
    /// and how much faster it falls than the pitches' cosine, which is high between any two bars
    /// in one key.
    static let pitchShare: Float = 0.25
    static let pitchSteepness: Float = 2.5

    /// A bar's figure: its onsets (each flux's peak in each step) and its band groups' levels, each
    /// less its mean over the bar, and each beat's pitch classes at length 1.
    struct Figure {
        var onsets: [Float]
        var levels: [Float]
        var pitches: [Float]
    }

    /// A bar read: where it starts and how long it is, in seconds, and its beats.
    struct Bar {
        var start: Double
        var length: Double
        var beats: Int
    }

    /// The whole bars of `beat`, on a grid or on spans, in order.
    static func bars(_ beat: TrackBeat, durationSeconds: Double) -> [Bar] {
        var found: [Bar] = []
        for bars in beat.everyBars {
            let length = bars.grid.beatSeconds * Double(bars.beatsPerBar)
            for first in stride(from: bars.firstDownbeat, to: bars.grid.count, by: bars.beatsPerBar)
            {
                let start = bars.grid.seconds(ofBeat: first)
                // A span's last bar can reach into the next span's first.
                guard start >= max(found.last.map { $0.start + $0.length - length / 2 } ?? 0, 0),
                    start + length <= durationSeconds
                else { continue }
                found.append(Bar(start: start, length: length, beats: bars.beatsPerBar))
            }
        }
        return found
    }

    /// The loops over the bars of `beat`; nil with no bars.
    static func loops(
        _ beat: TrackBeat, _ input: DeepMapInput, frameSeconds: Double, durationSeconds: Double
    ) -> DeepMap.Loops? {
        let bars = bars(beat, durationSeconds: durationSeconds)
        guard !bars.isEmpty else { return nil }
        let starts = bars.map(\.start)
        let ends = bars.map { $0.start + $0.length }
        let figures = bars.map {
            figure(
                input, start: $0.start, length: $0.length, beats: $0.beats,
                frameSeconds: frameSeconds)
        }
        var alike: [Float] = []
        for bar in starts.indices {
            for lag in DeepMap.Loops.lags {
                let back = Double(lag) * (ends[bar] - starts[bar])
                // Over a gap between spans the bar so many before isn't the one listed there.
                let follows =
                    bar >= lag
                    && abs(starts[bar] - starts[bar - lag] - back) < (ends[bar] - starts[bar]) / 2
                alike.append(follows ? likeness(figures[bar], figures[bar - lag]) : 0)
            }
        }
        return DeepMap.Loops(
            starts: starts, endSeconds: ends[ends.count - 1], alike: DeepMath.codes(alike))
    }

    private static func figure(
        _ input: DeepMapInput, start: Double, length: Double, beats: Int, frameSeconds: Double
    ) -> Figure {
        let steps = beats * stepsPerBeat
        let edges = (0...steps).map {
            input.hop(at: start + length * (Double($0) - stepLead) / Double(steps))
        }
        func row(_ value: (Range<Int>) -> Float) -> [Float] {
            let row = (0..<steps).map { value(edges[$0]..<max(edges[$0 + 1], edges[$0] + 1)) }
            let mean = DeepMath.mean(row)
            return row.map { $0 - mean }
        }
        let onsets = [input.lowFlux, input.midFlux, input.highFlux].flatMap { flux in
            row { hops in max(flux[hops].max() ?? 0, 0).squareRoot() }
        }
        let levels = DeepMap.Pulse.groupBands.indices.flatMap { group in
            row { hops in
                hops.reduce(0) { $0 + input.groupLevel(group, hop: $1) } / Float(hops.count)
            }
        }
        let frames = input.chroma.count / 12
        let pitches = (0..<beats).flatMap { beat -> [Float] in
            let from = start + length * Double(beat) / Double(beats)
            let first = min(max(Int(from / frameSeconds), 0), frames - 1)
            let end = Int(((from + length / Double(beats)) / frameSeconds).rounded())
            var pitches = [Float](repeating: 0, count: 12)
            for frame in first..<min(max(end, first + 1), frames) {
                for pitch in 0..<12 { pitches[pitch] += input.chroma[frame * 12 + pitch] }
            }
            return DeepMath.normalized(pitches)
        }
        return Figure(onsets: onsets, levels: levels, pitches: pitches)
    }

    /// How alike two bars are, 0 to 1: 1 where every step is the same.
    static func likeness(_ a: Figure, _ b: Figure) -> Float {
        guard a.onsets.count == b.onsets.count else { return 0 }
        func same(_ a: [Float], _ b: [Float]) -> Float {
            max(2 * DeepMath.dot(a, b) / (DeepMath.dot(a, a) + DeepMath.dot(b, b) + floor), 0)
        }
        let cosine = DeepMath.dot(a.pitches, b.pitches) / Float(a.pitches.count / 12)
        let pitches = max(1 - pitchSteepness * (1 - cosine), 0)
        return (1 - pitchShare) * (same(a.onsets, b.onsets) + same(a.levels, b.levels)) / 2
            + pitchShare * pitches
    }
}

extension DeepMap {
    /// The loops over the track, a bar at a time (ADR 0627): how alike each bar is to the bars 1, 2,
    /// 4 and 8 before it, 0 to 1 in a byte each, and from those, on decode as when made, how
    /// strongly it repeats and which of them is the loop's length. Not scaled to the track, so two
    /// tracks' readings compare.
    package struct Loops: Sendable, Equatable, Codable {
        /// The bars back each bar is held against.
        package static let lags = [1, 2, 4, 8]
        /// The bars a loop's likeness is averaged over: those up to a bar or those from it, the
        /// better of the two, so a loop's edge stays an edge.
        package static let window = 4
        /// How much more alike a longer loop must be to be taken over a shorter one.
        package static let longerGain: Float = 0.06

        /// The seconds each bar starts at, and the last one's end.
        package let starts: [Double]
        package let endSeconds: Double
        /// A bar's likeness to those 1, 2, 4 and 8 before it, a bar after another.
        let alike: Data
        /// How strongly each bar repeats, 0 to 1, and the loop's length there, in bars.
        package private(set) var strengths: [Float] = []
        package private(set) var lengths: [Int] = []

        enum CodingKeys: String, CodingKey, CaseIterable { case starts, endSeconds, alike }

        init(starts: [Double], endSeconds: Double, alike: Data) {
            precondition(Self.isSound(starts, endSeconds, alike), "a likeness for each bar and lag")
            (self.starts, self.endSeconds, self.alike) = (starts, endSeconds, alike)
            findLoops()
        }

        package init(from decoder: any Decoder) throws {
            let container = try strictContainer(decoder, CodingKeys.self)
            starts = try container.decode([Double].self, forKey: .starts)
            endSeconds = try container.decode(Double.self, forKey: .endSeconds)
            alike = try container.decode(Data.self, forKey: .alike)
            guard Self.isSound(starts, endSeconds, alike) else {
                throw invalidMap(decoder, "loops with no bars, out of order or cut short")
            }
            findLoops()
        }

        package func encode(to encoder: any Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(starts, forKey: .starts)
            try container.encode(endSeconds, forKey: .endSeconds)
            try container.encode(alike, forKey: .alike)
        }

        private static func isSound(_ starts: [Double], _ end: Double, _ alike: Data) -> Bool {
            guard let first = starts.first, let last = starts.last else { return false }
            return first >= 0 && end.isFinite && last < end
                && alike.count == starts.count * lags.count
                && zip(starts, starts.dropFirst()).allSatisfy { $0 < $1 }
        }

        private mutating func findLoops() {
            let codes = [UInt8](alike)
            for bar in starts.indices {
                let sums = Self.lags.indices.map { lag -> Float in
                    func mean(from first: Int) -> Float {
                        guard first >= 0, first + Self.window <= starts.count else { return 0 }
                        var sum: Float = 0
                        for near in first..<first + Self.window {
                            sum += Float(codes[near * Self.lags.count + lag]) / 255
                        }
                        return sum / Float(Self.window)
                    }
                    return max(mean(from: bar - Self.window + 1), mean(from: bar))
                }
                let best = sums.max() ?? 0
                let lag = sums.firstIndex { $0 >= best - Self.longerGain } ?? 0
                strengths.append(sums[lag])
                lengths.append(Self.lags[lag])
            }
        }

        /// The bar `seconds` into the track falls in; nil before the first and past the last.
        package func bar(at seconds: Double) -> Int? {
            guard let first = starts.first, seconds >= first, seconds < endSeconds else {
                return nil
            }
            // Bisected: this is read on the draw path.
            var (low, high) = (0, starts.count)
            while high - low > 1 {
                let middle = (low + high) / 2
                if starts[middle] <= seconds { low = middle } else { high = middle }
            }
            return low
        }

        /// The bar that bar `bar` repeats: a loop's length before it, or where that is under `apart`
        /// bars, as many rounds of the loop as make them up. Nil before the first round.
        package func repeated(_ bar: Int, apart: Int = 1) -> Int? {
            var back = lengths[bar]
            while back < apart { back *= 2 }
            return bar >= back ? bar - back : nil
        }

        func fits(durationSeconds: Double) -> Bool { endSeconds <= durationSeconds }
    }
}
