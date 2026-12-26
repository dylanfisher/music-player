import Foundation
import StrictKeys

/// What each part plays, kept in the map (ADR 0632): every drum hit the pass heard, and for each
/// of the loops' bars the bass's and the melody's pitch in each of its 16ths. Both are read back
/// as plain values once, on decode as when made, so a reader on the draw path allocates nothing.
extension DeepMap {
    /// The drum hits, in order, each when it struck and not when it was told. A map made before
    /// they were kept has none.
    package struct Hits: Sendable, Equatable, Codable {
        package enum Drum: UInt8, Sendable, CaseIterable { case kick, snare, tom, clap, hat }

        package struct Hit: Sendable, Equatable {
            package var seconds: Double
            package var drum: Drum
            /// The tracker's strength and how sure it is, 0 to 1. It gives a tom and a clap no
            /// confidence: they are told only once judged, so they are as sure as a hit must be
            /// to be heard (`DrumReading.heard`).
            package var strength: Float
            package var confidence: Float

            /// Whether the live path heard it as a hit. The kept confidence is coarse, and a snare's
            /// is its strength's share of the most a snare has, so its strength says it finer.
            package var isHeard: Bool {
                drum == .snare
                    ? strength * DrumTracker.snareTrust >= DrumReading.heard
                    : confidence >= DrumReading.heard
            }
        }

        /// Times are kept to a millisecond, the confidence in 5 bits beside the drum's 3.
        static let step = 0.001
        static let confidenceSteps: Float = 31

        let all: [Hit]

        enum CodingKeys: String, CodingKey, CaseIterable { case times, kinds, strengths }

        init(_ hits: [Hit]) {
            let sorted = hits.sorted {
                ($0.seconds, $0.drum.rawValue) < ($1.seconds, $1.drum.rawValue)
            }
            // As the coding gives them back, so a map made and one read are the same.
            all = Self.hits(
                times: Self.times(of: sorted), kinds: Self.kinds(of: sorted),
                strengths: Self.strengths(of: sorted))!
        }

        package init(from decoder: any Decoder) throws {
            let container = try strictContainer(decoder, CodingKeys.self)
            let hits = Self.hits(
                times: try container.decode(Data.self, forKey: .times),
                kinds: try container.decode(Data.self, forKey: .kinds),
                strengths: try container.decode(Data.self, forKey: .strengths))
            guard let hits else { throw invalidMap(decoder, "drum hits cut short") }
            all = hits
        }

        package func encode(to encoder: any Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(Self.times(of: all), forKey: .times)
            try container.encode(Self.kinds(of: all), forKey: .kinds)
            try container.encode(Self.strengths(of: all), forKey: .strengths)
        }

        private static func times(of hits: [Hit]) -> Data {
            SongMap.encodePeaks(hits.map(\.seconds), step: step)
        }

        private static func kinds(of hits: [Hit]) -> Data {
            Data(
                hits.map {
                    let sure = UInt8((DeepMath.clamp($0.confidence) * confidenceSteps).rounded())
                    return $0.drum.rawValue << 5 | sure
                })
        }

        private static func strengths(of hits: [Hit]) -> Data {
            DeepMath.codes(hits.map(\.strength))
        }

        /// Nil where the parts don't fit together.
        private static func hits(times: Data, kinds: Data, strengths: Data) -> [Hit]? {
            let seconds = SongMap.decodePeaks(times, step: step)
            guard seconds.count == kinds.count, seconds.count == strengths.count else { return nil }
            var hits: [Hit] = []
            hits.reserveCapacity(seconds.count)
            for (at, (kind, strength)) in zip(seconds, zip(kinds, strengths)) {
                guard let drum = Drum(rawValue: kind >> 5) else { return nil }
                hits.append(
                    Hit(
                        seconds: at, drum: drum, strength: Float(strength) / 255,
                        confidence: Float(kind & 31) / confidenceSteps))
            }
            return hits
        }

        /// The hits from `start` up to `end`, in seconds into the track.
        package func from(_ start: Double, to end: Double) -> ArraySlice<Hit> {
            let first = index(at: start)
            return all[first..<max(index(at: end), first)]
        }

        /// The first hit at or after `seconds`, bisected.
        private func index(at seconds: Double) -> Int {
            var (low, high) = (0, all.count)
            while low < high {
                let middle = (low + high) / 2
                if all[middle].seconds < seconds { low = middle + 1 } else { high = middle }
            }
            return low
        }

        func fits(durationSeconds: Double) -> Bool {
            (all.last?.seconds ?? 0) <= durationSeconds + Self.step
        }
    }

    /// Each bar's figure, for the bars `Loops` lists, in its order. A track with no bars has none,
    /// nor has a map made before they were kept.
    package struct Figures: Sendable, Equatable, Codable {
        /// One bar: the pitch in each 16th as a MIDI key to half a semitone, nil where the tracker
        /// isn't sure of one.
        package struct Bar: Sendable, Equatable {
            package var bass: [Float?]
            package var melody: [Float?]
        }

        /// The codes a semitone.
        static let codesASemitone: Float = 2

        package let bars: [Bar]

        enum CodingKeys: String, CodingKey, CaseIterable { case steps, bass, melody }

        init(_ bars: [Bar]) {
            precondition(bars.allSatisfy { $0.bass.count == $0.melody.count }, "the same steps")
            self.bars = bars.map { bar in
                Bar(
                    bass: bar.bass.map { Self.key(Self.code($0)) },
                    melody: bar.melody.map { Self.key(Self.code($0)) })
            }
        }

        package init(from decoder: any Decoder) throws {
            let container = try strictContainer(decoder, CodingKeys.self)
            // How many steps each bar has, a byte each, then a byte a step.
            let steps = try container.decode(Data.self, forKey: .steps)
            let bass = [UInt8](try container.decode(Data.self, forKey: .bass))
            let melody = [UInt8](try container.decode(Data.self, forKey: .melody))
            let count = steps.reduce(0) { $0 + Int($1) }
            guard bass.count == count, melody.count == count else {
                throw invalidMap(decoder, "bars' figures cut short")
            }
            var first = 0
            bars = steps.map { steps in
                let bar = first..<first + Int(steps)
                first = bar.upperBound
                return Bar(bass: bass[bar].map(Self.key), melody: melody[bar].map(Self.key))
            }
        }

        package func encode(to encoder: any Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(Data(bars.map { UInt8($0.bass.count) }), forKey: .steps)
            try container.encode(Data(bars.flatMap { $0.bass.map(Self.code) }), forKey: .bass)
            try container.encode(Data(bars.flatMap { $0.melody.map(Self.code) }), forKey: .melody)
        }

        private static func code(_ key: Float?) -> UInt8 {
            key.map { UInt8(min(max(($0 * codesASemitone).rounded(), 1), 255)) } ?? 0
        }

        private static func key(_ code: UInt8) -> Float? {
            code == 0 ? nil : Float(code) / codesASemitone
        }
    }

    /// The figure of the bar `seconds` into the track falls in; nil with none there.
    func figure(at seconds: Double) -> Figures.Bar? {
        guard let figures, let bar = loops?.bar(at: seconds) else { return nil }
        return figures.bars[bar]
    }
}

/// The bass's and the melody's sure pitches over the pass, and from them each bar's figure.
struct FigureFinder {
    /// The share of a step's readings that must be sure, and within `sameSemitones` of the pitch
    /// in their middle, for the step to have that pitch.
    static let leastSure = 0.5
    static let sameSemitones: Float = 0.5

    /// One reading, in order, at the middle of its window: a key, or nan where the tracker isn't
    /// sure.
    private var seconds: [Double] = []
    private var bass: [Float] = []
    private var melody: [Float] = []

    mutating func add(bass bassKey: Float?, melody melodyKey: Float?, at time: Double) {
        seconds.append(time)
        bass.append(bassKey ?? .nan)
        melody.append(melodyKey ?? .nan)
    }

    /// The figure of each of `bars`, in order; nil with no bars or nothing heard.
    func figures(_ bars: [LoopFinder.Bar]) -> DeepMap.Figures? {
        guard !bars.isEmpty, !seconds.isEmpty else { return nil }
        var next = 0
        return DeepMap.Figures(
            bars.map { bar in
                let steps = bar.beats * LoopFinder.stepsPerBeat
                var figure = DeepMap.Figures.Bar(bass: [], melody: [])
                // A span's last bar can reach into the next span's first.
                while next > 0, seconds[next - 1] >= bar.start { next -= 1 }
                while next < seconds.count, seconds[next] < bar.start { next += 1 }
                for step in 1...steps {
                    let end = bar.start + bar.length * Double(step) / Double(steps)
                    let first = next
                    while next < seconds.count, seconds[next] < end { next += 1 }
                    figure.bass.append(Self.pitch(bass[first..<next]))
                    figure.melody.append(Self.pitch(melody[first..<next]))
                }
                return figure
            })
    }

    /// The pitch most of `keys` agree on, nil where too few are sure of one.
    static func pitch(_ keys: ArraySlice<Float>) -> Float? {
        let sure = keys.filter { !$0.isNaN }.sorted()
        guard !sure.isEmpty else { return nil }
        let middle = sure[sure.count / 2]
        let same = sure.filter { abs($0 - middle) <= sameSemitones }
        return Double(same.count) >= leastSure * Double(keys.count) ? middle : nil
    }
}
