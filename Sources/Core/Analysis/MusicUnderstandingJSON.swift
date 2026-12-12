import Foundation

#if canImport(MusicUnderstanding)
    import AVFoundation
    import MusicUnderstanding
#endif

/// Apple's Music Understanding (ADR 0274), a system framework from macOS 27 on, weak-linked:
/// its run over a file and its results as its `SessionResult` encodes them to JSON, read on any
/// macOS, times in seconds. The corpus tool reads every analysis from this JSON; the map's
/// layers (ADR 0279) read its instrument activity the same way, so both read one shape.
package enum MusicUnderstandingJSON {
    package struct Span: Equatable, Sendable {
        package var start: Double
        package var end: Double
        package var seconds: Double { end - start }

        init(start: Double, end: Double) {
            self.start = start
            self.end = end
        }
    }

    package struct Sample: Equatable, Sendable {
        package var seconds: Double
        package var value: Float
    }

    /// One instrument category's ranges, where the framework calls it playing, and its
    /// activity, 0 to 1, about twenty times a second.
    package struct Instrument: Equatable, Sendable {
        package var name: String
        package var ranges: [Span]
        package var activity: [Sample]
    }

    /// The instrument categories the framework names.
    package static let vocal = "vocal"
    package static let drum = "drum"
    package static let bass = "bass"
    package static let other = "other"
    package static let instrumentOrder = [vocal, drum, bass, other]

    /// How the stored JSON spells the floats it has no number for: silence's loudness is minus
    /// infinity.
    static let infinity = "inf"
    static let notANumber = "nan"

    /// The framework's results as it encodes them, every analysis it has.
    package static func decode(_ json: Data) throws -> Encoded.Result {
        let decoder = JSONDecoder()
        decoder.nonConformingFloatDecodingStrategy = .convertFromString(
            positiveInfinity: infinity, negativeInfinity: "-" + infinity, nan: notANumber)
        do {
            return try decoder.decode(Encoded.Result.self, from: json)
        } catch {
            throw SoundReadingError.musicUnderstanding("its results don't read: \(error)")
        }
    }

    /// The instruments of `activity`, in `instrumentOrder`, then any other the framework
    /// names; none without a result.
    package static func instruments(_ activity: Encoded.Activity?) throws -> [Instrument] {
        let names = Set(activity.map { Array($0.ranges.keys) + Array($0.activity.keys) } ?? [])
        let order = instrumentOrder + names.subtracting(instrumentOrder).sorted()
        return try order.filter(names.contains).map { name in
            Instrument(
                name: name,
                ranges: try (activity?.ranges[name] ?? []).map { try $0.span() },
                activity: try (activity?.activity[name] ?? []).map {
                    Sample(seconds: try $0.time.seconds(), value: $0.value)
                })
        }
    }

    #if canImport(MusicUnderstanding)
        /// The framework's analyses of `file`, every one when `types` is nil. Cancelling the
        /// task cancels the session.
        @available(macOS 27, *)
        package static func analyze(
            _ file: URL, for types: Set<AnalysisType>? = nil
        ) async throws -> MusicUnderstandingSession.SessionResult {
            let session = try await MusicUnderstandingSession(asset: AVURLAsset(url: file))
            return try await withTaskCancellationHandler {
                if let types {
                    try await session.analyze(for: types)
                } else {
                    try await session.analyze()
                }
            } onCancel: {
                Task { await session.cancel() }
            }
        }

        /// `result` as JSON, its keys sorted.
        @available(macOS 27, *)
        package static func encode(_ result: MusicUnderstandingSession.SessionResult) throws
            -> Data
        {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            // Silence's loudness is minus infinity, which JSON has no number for.
            encoder.nonConformingFloatEncodingStrategy = .convertToString(
                positiveInfinity: infinity, negativeInfinity: "-" + infinity, nan: notANumber)
            return try encoder.encode(result)
        }
    #endif

    /// The framework's results as it encodes them, the parts read.
    package enum Encoded {
        /// A `CMTime` as the framework encodes it: also `epoch`, unread.
        package struct Time: Decodable {
            var value: Int64
            var timescale: Int32
            var flags: UInt32

            package func seconds() throws -> Double {
                // Bit 0 is `CMTimeFlags.valid`; bit 1, rounded, is allowed; infinite or
                // indefinite times aren't.
                guard timescale > 0, flags & 1 == 1, flags & 0b11100 == 0 else {
                    throw SoundReadingError.musicUnderstanding(
                        "a time of value \(value), timescale \(timescale), flags \(flags)")
                }
                return Double(value) / Double(timescale)
            }
        }

        package struct Range: Decodable {
            var start: Time
            var duration: Time

            package func span() throws -> Span {
                let start = try start.seconds()
                return Span(start: start, end: start + (try duration.seconds()))
            }
        }

        package struct Timed<Value: Decodable>: Decodable {
            package var time: Time
            package var value: Value
        }

        package struct Ranged<Value: Decodable>: Decodable {
            package var range: Range
            package var value: Value
        }

        package struct Rhythm: Decodable {
            package var beats: [Time]
            package var bars: [Time]
            package var beatsPerMinute: Float?
        }

        package struct Structure: Decodable {
            package var sections: [Range]
            package var segments: [Range]
            package var phrases: [Range]
        }

        package struct KeySignature: Decodable {
            package var tonic: String
            package var mode: String
        }

        package struct KeyResult: Decodable { package var ranges: [Ranged<KeySignature>] }
        package struct PaceResult: Decodable { package var ranges: [Ranged<Double>] }

        package struct Activity: Decodable {
            var ranges: [String: [Range]]
            var activity: [String: [Timed<Float>]]
        }

        package struct Loudness: Decodable { package var integrated: Timed<Float> }

        package struct Result: Decodable {
            package var rhythm: Rhythm?
            package var structure: Structure?
            package var key: KeyResult?
            package var pace: PaceResult?
            package var instrumentActivity: Activity?
            package var loudness: Loudness?
        }
    }
}
