import Foundation
import StrictKeys

/// The voice, the drums and the bass over a track, as a system framework hears them in the
/// whole file (ADR 0279), each with the reader it came from. A layer no reader on this Mac
/// gives is nil, stored as absent: it is never a layer of zeros, which would say the part is
/// silent. Music Understanding, macOS 27 on, gives all three; below it SoundAnalysis gives the
/// voice alone. Each layer keeps the reader's strength a second, and the stretches the reader
/// calls the part present: about 3 bytes a second for the three, under 2 kB for ten minutes.
package struct SoundLayers: Sendable, Equatable, Codable {
    package enum Reader: String, Sendable, Codable, CaseIterable {
        /// Music Understanding's instrument activity: its ranges and its activity, 0 to 1.
        case musicUnderstanding
        /// SoundAnalysis's classifier `.version1`: the strongest of its voice labels, 0 to 1,
        /// present where that is at least `SoundLabels.heardScore`.
        case soundAnalysis

        /// The reader's name, as the panel's analysis line says it.
        package var name: String {
            switch self {
            case .musicUnderstanding: "Music Understanding"
            case .soundAnalysis: "SoundAnalysis"
            }
        }
    }

    /// A stretch of the track in seconds.
    package struct Stretch: Sendable, Equatable, Codable {
        package var startSeconds: Double
        package var endSeconds: Double

        enum CodingKeys: String, CodingKey, CaseIterable { case startSeconds, endSeconds }

        init(startSeconds: Double, endSeconds: Double) {
            self.startSeconds = startSeconds
            self.endSeconds = endSeconds
        }

        package init(from decoder: any Decoder) throws {
            let container = try strictContainer(decoder, CodingKeys.self)
            startSeconds = try container.decode(Double.self, forKey: .startSeconds)
            endSeconds = try container.decode(Double.self, forKey: .endSeconds)
            guard startSeconds.isFinite, startSeconds >= 0, endSeconds.isFinite,
                endSeconds > startSeconds
            else { throw invalidMap(decoder, "a layer's stretch out of range") }
        }
    }

    /// One part over the track.
    package struct Layer: Sendable, Equatable, Codable {
        package let reader: Reader
        /// A byte a second, 0 to 255 for the reader's strength of 0 to 1.
        let strength: Data
        /// Where the reader calls the part present, in order, apart.
        package let present: [Stretch]

        enum CodingKeys: String, CodingKey, CaseIterable { case reader, strength, present }

        init(reader: Reader, strength: Data, present: [Stretch]) {
            precondition(!strength.isEmpty, "a layer has a strength for each second")
            precondition(Self.inOrder(present), "a layer's stretches in order and apart")
            self.reader = reader
            self.strength = strength
            self.present = present
        }

        package init(from decoder: any Decoder) throws {
            let container = try strictContainer(decoder, CodingKeys.self)
            reader = try container.decode(Reader.self, forKey: .reader)
            strength = try container.decode(Data.self, forKey: .strength)
            present = try container.decode([Stretch].self, forKey: .present)
            guard !strength.isEmpty, Self.inOrder(present) else {
                throw invalidMap(decoder, "a layer with no seconds or stretches out of order")
            }
        }

        private static func inOrder(_ stretches: [Stretch]) -> Bool {
            zip(stretches, stretches.dropFirst()).allSatisfy { $0.endSeconds < $1.startSeconds }
        }

        /// The reader's strength in the second `seconds` into the track falls in, 0 to 1, the
        /// first or last second outside it. A time that isn't a number gives the first second:
        /// this is read on the draw path, which can't fail.
        package func strength(at seconds: Double) -> Float {
            let last = Double(strength.count - 1)
            let second = seconds.isNaN ? 0 : Int(min(max(seconds, 0), last))
            return Float(strength[strength.startIndex + second]) / 255
        }

        /// Whether `seconds` into the track falls in a stretch the reader calls the part
        /// present.
        package func isPresent(at seconds: Double) -> Bool {
            present.contains { $0.startSeconds <= seconds && seconds < $0.endSeconds }
        }

        /// The strength as a course (ADR 0504), with the track's own range of it; 0 outside its
        /// stretches; nil where the part is never present.
        package var course: Course? {
            guard !present.isEmpty else { return nil }
            var values = strength
            for second in 0..<strength.count
            where !present.contains(where: {
                Int($0.startSeconds) <= second && Double(second) < $0.endSeconds
            }) { values[values.startIndex + second] = 0 }
            return Course(values: values, present: present)
        }

        func fits(durationSeconds: Double) -> Bool {
            strength.count == SoundLayers.secondCount(durationSeconds: durationSeconds)
                && (present.last?.endSeconds ?? 0) <= durationSeconds
        }
    }

    package var voice: Layer?
    package var drums: Layer?
    package var bass: Layer?

    enum CodingKeys: String, CodingKey, CaseIterable { case voice, drums, bass }

    init(voice: Layer? = nil, drums: Layer? = nil, bass: Layer? = nil) {
        self.voice = voice
        self.drums = drums
        self.bass = bass
    }

    package init(from decoder: any Decoder) throws {
        let container = try strictContainer(decoder, CodingKeys.self)
        voice = try container.decodeIfPresent(Layer.self, forKey: .voice)
        drums = try container.decodeIfPresent(Layer.self, forKey: .drums)
        bass = try container.decodeIfPresent(Layer.self, forKey: .bass)
    }

    package func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(voice, forKey: .voice)
        try container.encodeIfPresent(drums, forKey: .drums)
        try container.encodeIfPresent(bass, forKey: .bass)
    }

    /// The seconds a layer of a track `durationSeconds` long holds, the last one partial.
    package static func secondCount(durationSeconds: Double) -> Int {
        max(1, Int(durationSeconds.rounded(.up)))
    }

    func fits(durationSeconds: Double) -> Bool {
        [voice, drums, bass].allSatisfy { $0?.fits(durationSeconds: durationSeconds) ?? true }
    }
}

extension SoundLayers {
    /// Music Understanding's vocal, drum and bass activity over a track `durationSeconds`
    /// long: each second's strength the mean of its activity in that second, or its nearest
    /// value where it has none there; present over its ranges. An instrument it doesn't name,
    /// as when it gives no instrument activity, is absent.
    init(instruments: [MusicUnderstandingJSON.Instrument], durationSeconds: Double) {
        func layer(_ name: String) -> Layer? {
            guard let instrument = instruments.first(where: { $0.name == name }) else {
                return nil
            }
            return Layer(
                reader: .musicUnderstanding,
                strength: Self.meanEachSecond(
                    instrument.activity, durationSeconds: durationSeconds),
                present: Self.merged(
                    instrument.ranges.map { ($0.start, $0.end) }, durationSeconds: durationSeconds))
        }
        self.init(
            voice: layer(MusicUnderstandingJSON.vocal), drums: layer(MusicUnderstandingJSON.drum),
            bass: layer(MusicUnderstandingJSON.bass))
    }

    /// SoundAnalysis's voice over a track `durationSeconds` long, from its windows: each
    /// second takes the window centered nearest it and the strongest of `SoundLabels.voice`
    /// there, present where that is at least `SoundLabels.heardScore`, as the corpus measured
    /// it. Drums and bass are absent. A track too short for one window has no voice layer;
    /// a window without a voice label's score fails.
    init(voiceWindows windows: [SoundLabels.Window], durationSeconds: Double) throws {
        guard !windows.isEmpty else {
            self.init()
            return
        }
        let sorted = windows.sorted { $0.startSeconds < $1.startSeconds }
        let seconds = Self.secondCount(durationSeconds: durationSeconds)
        let codes = try SoundLabels.nearest(sorted, seconds: seconds).map { index in
            try SoundLabels.code(
                SoundLabels.voice.map { label in
                    guard let score = sorted[index].scores[label] else {
                        throw SoundLabels.Missing(label: label).reading
                    }
                    return score
                }.max() ?? 0)
        }
        let heard = codes.indices.filter { Float(codes[$0]) / 255 >= SoundLabels.heardScore }
        self.init(
            voice: Layer(
                reader: .soundAnalysis, strength: Data(codes),
                present: Self.merged(
                    heard.map { (Double($0), Double($0 + 1)) }, durationSeconds: durationSeconds)))
    }

    /// `spans` inside the track, in order, those that touch or overlap joined.
    private static func merged(_ spans: [(Double, Double)], durationSeconds: Double) -> [Stretch] {
        var stretches: [Stretch] = []
        for (start, end) in spans.sorted(by: { $0.0 < $1.0 }) {
            let start = max(0, start)
            let end = min(durationSeconds, end)
            guard end > start else { continue }
            if let last = stretches.last, start <= last.endSeconds {
                stretches[stretches.count - 1].endSeconds = max(last.endSeconds, end)
            } else {
                stretches.append(Stretch(startSeconds: start, endSeconds: end))
            }
        }
        return stretches
    }

    /// The mean of `samples`' values each second, in a byte; a second with none takes the
    /// nearest sample's, and a track with no samples is 0 throughout.
    private static func meanEachSecond(
        _ samples: [MusicUnderstandingJSON.Sample], durationSeconds: Double
    ) -> Data {
        let seconds = secondCount(durationSeconds: durationSeconds)
        var sums = [Double](repeating: 0, count: seconds)
        var counts = [Int](repeating: 0, count: seconds)
        for sample in samples where sample.seconds >= 0 && sample.seconds < Double(seconds) {
            sums[Int(sample.seconds)] += Double(sample.value)
            counts[Int(sample.seconds)] += 1
        }
        let sorted = samples.sorted { $0.seconds < $1.seconds }
        return Data(
            (0..<seconds).map { second in
                if counts[second] > 0 {
                    return SoundLabels.code(sums[second] / Double(counts[second]))
                }
                let middle = Double(second) + 0.5
                let nearest = sorted.min { abs($0.seconds - middle) < abs($1.seconds - middle) }
                return SoundLabels.code(Double(nearest?.value ?? 0))
            })
    }
}
