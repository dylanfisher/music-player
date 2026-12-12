import Foundation

/// Apple's Music Understanding results for one track (99v0c2, ADR 0274), read from the JSON
/// its `SessionResult` encodes to, on any macOS: times in seconds. Every analysis is asked
/// for; one it gives no result for, as it can for a track with no clear key, is named in
/// `missing`, its values left empty.
struct MusicReading: Equatable {
    struct Span: Equatable {
        var start: Double
        var end: Double
        var seconds: Double { end - start }
    }

    struct Sample: Equatable {
        var seconds: Double
        var value: Float
    }

    struct Key: Equatable {
        var span: Span
        /// The tonic and mode as the framework spells them: `fSharp minor`.
        var name: String
    }

    struct Instrument: Equatable {
        var name: String
        var ranges: [Span]
        var activity: [Sample]
    }

    struct Pace: Equatable {
        var span: Span
        var value: Double
    }

    var beats: [Double]
    var bars: [Double]
    var beatsPerMinute: Double?
    var sections: [Span]
    var segments: [Span]
    var phrases: [Span]
    var keys: [Key]
    var pace: [Pace]
    /// In `instrumentOrder`, then any other the framework names.
    var instruments: [Instrument]
    var integratedLUFS: Double?
    /// The analyses it gave no result for, in `analyses`' order.
    var missing: [String] = []

    /// The analyses' names, as the report gives them.
    static let analyses = ["rhythm", "structure", "key", "pace", "instrument activity", "loudness"]

    /// The instrument categories the framework names.
    static let vocal = "vocal"
    static let drum = "drum"
    static let bass = "bass"
    static let other = "other"
    static let instrumentOrder = [vocal, drum, bass, other]

    func instrument(_ name: String) -> Instrument? { instruments.first { $0.name == name } }

    /// The tempo, when there are at least `leastBeats` beats: the framework's, or from the
    /// beats' median spacing when it gives none.
    func gridBPM(leastBeats: Int) -> Double? {
        guard beats.count >= leastBeats else { return nil }
        if let beatsPerMinute { return beatsPerMinute }
        return Self.median(zip(beats.dropFirst(), beats).map { $0 - $1 }).map { 60 / $0 }
    }

    /// The median bar's length, from two bars on.
    var medianBarSeconds: Double? { Self.median(zip(bars.dropFirst(), bars).map { $0 - $1 }) }

    /// Each instrument's share of `durationSeconds` inside its ranges.
    func instrumentShares(durationSeconds: Double) -> [String: Double] {
        guard durationSeconds > 0 else { return [:] }
        return Dictionary(
            uniqueKeysWithValues: instruments.map {
                ($0.name, $0.ranges.reduce(0) { $0 + $1.seconds } / durationSeconds)
            })
    }

    /// How the stored JSON spells the floats it has no number for: silence's loudness is minus
    /// infinity.
    static let infinity = "inf"
    static let notANumber = "nan"

    /// The reading of the framework's JSON.
    static func decode(_ json: Data) throws -> MusicReading {
        let result: Encoded.Result
        let decoder = JSONDecoder()
        decoder.nonConformingFloatDecodingStrategy = .convertFromString(
            positiveInfinity: infinity, negativeInfinity: "-" + infinity, nan: notANumber)
        do {
            result = try decoder.decode(Encoded.Result.self, from: json)
        } catch {
            throw CorpusError.badMusicUnderstanding("its results don't read: \(error)")
        }
        let present: [Bool] = [
            result.rhythm != nil, result.structure != nil, result.key != nil,
            result.pace != nil, result.instrumentActivity != nil, result.loudness != nil,
        ]
        let activity = result.instrumentActivity
        let names = Set(activity.map { Array($0.ranges.keys) + Array($0.activity.keys) } ?? [])
        let order = instrumentOrder + names.subtracting(instrumentOrder).sorted()
        return MusicReading(
            beats: try (result.rhythm?.beats ?? []).map { try $0.seconds() },
            bars: try (result.rhythm?.bars ?? []).map { try $0.seconds() },
            beatsPerMinute: result.rhythm?.beatsPerMinute.map(Double.init),
            sections: try (result.structure?.sections ?? []).map { try $0.span() },
            segments: try (result.structure?.segments ?? []).map { try $0.span() },
            phrases: try (result.structure?.phrases ?? []).map { try $0.span() },
            keys: try (result.key?.ranges ?? []).map {
                Key(span: try $0.range.span(), name: "\($0.value.tonic) \($0.value.mode)")
            },
            pace: try (result.pace?.ranges ?? []).map {
                Pace(span: try $0.range.span(), value: $0.value)
            },
            instruments: try order.filter(names.contains).map { name in
                Instrument(
                    name: name,
                    ranges: try (activity?.ranges[name] ?? []).map { try $0.span() },
                    activity: try (activity?.activity[name] ?? []).map {
                        Sample(seconds: try $0.time.seconds(), value: $0.value)
                    })
            },
            integratedLUFS: result.loudness.map { Double($0.integrated.value) },
            missing: zip(analyses, present).filter { !$0.1 }.map(\.0))
    }

    /// The framework's results as it encodes them, the parts read.
    enum Encoded {
        /// A `CMTime` as the framework encodes it: also `epoch`, unread.
        struct Time: Decodable {
            var value: Int64
            var timescale: Int32
            var flags: UInt32

            func seconds() throws -> Double {
                // Bit 0 is `CMTimeFlags.valid`; bit 1, rounded, is allowed; infinite or
                // indefinite times aren't.
                guard timescale > 0, flags & 1 == 1, flags & 0b11100 == 0 else {
                    throw CorpusError.badMusicUnderstanding(
                        "a time of value \(value), timescale \(timescale), flags \(flags)")
                }
                return Double(value) / Double(timescale)
            }
        }

        struct Range: Decodable {
            var start: Time
            var duration: Time

            func span() throws -> Span {
                let start = try start.seconds()
                return Span(start: start, end: start + (try duration.seconds()))
            }
        }

        struct Timed<Value: Decodable>: Decodable {
            var time: Time
            var value: Value
        }

        struct Ranged<Value: Decodable>: Decodable {
            var range: Range
            var value: Value
        }

        struct Rhythm: Decodable {
            var beats: [Time]
            var bars: [Time]
            var beatsPerMinute: Float?
        }

        struct Structure: Decodable {
            var sections: [Range]
            var segments: [Range]
            var phrases: [Range]
        }

        struct KeySignature: Decodable {
            var tonic: String
            var mode: String
        }

        struct KeyResult: Decodable { var ranges: [Ranged<KeySignature>] }
        struct PaceResult: Decodable { var ranges: [Ranged<Double>] }

        struct Activity: Decodable {
            var ranges: [String: [Range]]
            var activity: [String: [Timed<Float>]]
        }

        struct Loudness: Decodable { var integrated: Timed<Float> }

        struct Result: Decodable {
            var rhythm: Rhythm?
            var structure: Structure?
            var key: KeyResult?
            var pace: PaceResult?
            var instrumentActivity: Activity?
            var loudness: Loudness?
        }
    }

    static func median(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        return values.sorted()[values.count / 2]
    }

    /// What a run cost and where it ran, stored beside the results.
    struct RunFacts: Codable, Equatable {
        var durationSeconds: Double
        var wallSeconds: Double
        /// The process's CPU time over the analysis, user and system, every thread.
        var cpuSeconds: Double
        var system: String
        var machine: String

        /// The Mac's model identifier, such as `MacBookPro18,2`.
        static func machine() throws -> String {
            var size = 0
            guard sysctlbyname("hw.model", nil, &size, nil, 0) == 0, size > 0 else {
                throw CorpusError.badMusicUnderstanding("no hw.model, errno \(errno)")
            }
            var bytes = [CChar](repeating: 0, count: size)
            guard sysctlbyname("hw.model", &bytes, &size, nil, 0) == 0 else {
                throw CorpusError.badMusicUnderstanding("no hw.model, errno \(errno)")
            }
            return String(decoding: bytes.prefix { $0 != 0 }.map(UInt8.init), as: UTF8.self)
        }
    }

    /// The summary `music-summary.txt` holds.
    func summary(_ facts: RunFacts) -> String {
        func clock(_ seconds: Double) -> String { ReadingReport.clock(seconds) }
        func spans(_ spans: [Span]) -> String {
            spans.map { clock($0.start) }.joined(separator: " ")
        }
        let loudness: String =
            integratedLUFS.map { String(format: "integrated loudness %.1f LUFS", $0) }
            ?? "no loudness"
        let keyText = keys.map { "\(clock($0.span.start)) \($0.name)" }
        let paceText = pace.map { String(format: "%@ %.2f", clock($0.span.start), $0.value) }
        var lines: [String] = [
            String(
                format: "length %@, analyzed in %.1f s of wall clock, %.1f s of CPU, on %@, %@",
                clock(facts.durationSeconds), facts.wallSeconds, facts.cpuSeconds, facts.machine,
                facts.system),
            "tempo "
                + (beatsPerMinute.map { String(format: "%.2f BPM", $0) } ?? "not given")
                + ", \(beats.count) beats, \(bars.count) bars"
                + (medianBarSeconds.map { String(format: ", median bar %.3f s", $0) } ?? ""),
            "sections (\(sections.count)): " + spans(sections),
            "segments (\(segments.count)): " + spans(segments),
            "phrases (\(phrases.count))",
            "keys: " + keyText.joined(separator: ", "),
            "pace: " + paceText.joined(separator: ", "),
            loudness,
            "no result for: " + (missing.isEmpty ? "–" : missing.joined(separator: ", ")),
        ]
        let shares = instrumentShares(durationSeconds: facts.durationSeconds)
        for instrument in instruments {
            let values = instrument.activity.map(\.value)
            lines.append(
                String(
                    format: "%@: %.0f%% of seconds in %d ranges, mean activity %.2f",
                    instrument.name, (shares[instrument.name] ?? 0) * 100,
                    instrument.ranges.count,
                    values.isEmpty ? 0 : values.reduce(0, +) / Float(values.count)))
        }
        return lines.joined(separator: "\n") + "\n"
    }
}
