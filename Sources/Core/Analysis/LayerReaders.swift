import Foundation

#if canImport(MusicUnderstanding)
    import MusicUnderstanding
#endif

/// Where a song map's sound layers come from (ADR 0279): the system frameworks this Mac has,
/// each a closure, so tests choose them without the frameworks. A nil reader is one the system
/// doesn't have.
package struct LayerReaders: Sendable {
    /// Music Understanding's instrument activity and rhythm of a file, as the JSON its
    /// `SessionResult` encodes to.
    var instruments: (@Sendable (URL) async throws -> Data)?
    /// SoundAnalysis's windows over a file, with the scores of `SoundLabels.listed`, the voice
    /// labels among them.
    var sounds: (@Sendable (URL) async throws -> [SoundLabels.Window])?

    /// The readers of this Mac: Music Understanding from macOS 27, SoundAnalysis on every
    /// macOS the app runs on.
    static var system: LayerReaders {
        LayerReaders(
            instruments: systemInstruments,
            sounds: { try await SoundLabels.windows(of: $0, labels: SoundLabels.listed) })
    }

    /// No readers, so a map's layers are all absent; for benchmarks of the map alone.
    package static let none = LayerReaders(instruments: nil, sounds: nil)

    private static var systemInstruments: (@Sendable (URL) async throws -> Data)? {
        #if canImport(MusicUnderstanding)
            if #available(macOS 27, *) {
                return { file in
                    try MusicUnderstandingJSON.encode(
                        await MusicUnderstandingJSON.analyze(
                            file, for: [.instrumentActivity, .rhythm]))
                }
            }
        #endif
        return nil
    }

    /// What the readers give for a file, before the map's length is known: Music
    /// Understanding's JSON and SoundAnalysis's windows, each nil where this Mac hasn't the
    /// reader.
    struct Reading: Sendable {
        var instruments: Data?
        var sounds: [SoundLabels.Window]?
        /// The seconds inside each reader, nil for one this Mac hasn't (ADR 0418).
        var instrumentsSeconds: Double?
        var soundsSeconds: Double?

        /// The layers of a track `durationSeconds` long: Music Understanding's, which hears
        /// all three parts, else SoundAnalysis's voice, else none.
        func layers(durationSeconds: Double) throws -> SoundLayers {
            if let instruments {
                return SoundLayers(
                    instruments: try MusicUnderstandingJSON.instruments(
                        MusicUnderstandingJSON.decode(instruments).instrumentActivity),
                    durationSeconds: durationSeconds)
            }
            if let sounds {
                return try SoundLayers(voiceWindows: sounds, durationSeconds: durationSeconds)
            }
            return SoundLayers()
        }

        /// What SoundAnalysis names over a track `durationSeconds` long; nil without it.
        func names(durationSeconds: Double) throws -> SoundNames? {
            try sounds.flatMap { try SoundNames.make($0, durationSeconds: durationSeconds) }
        }

        /// Music Understanding's beats, kept where they pass on `map` (ADR 0301) and lie inside
        /// it; nil from any other reader, and from one that gave no rhythm.
        func beatSpans(on map: SongMap) throws -> BeatSpans? {
            guard let instruments,
                let rhythm = try MusicUnderstandingJSON.decode(instruments).rhythm
            else { return nil }
            return BeatSpans.make(
                beats: try rhythm.beats.map { try $0.seconds() }, calm: map.character.calm,
                tempoSpans: map.deep?.tempoSpans ?? [], lowPeaks: map.lowPeaks
            )?.trimmed(to: map.durationSeconds)
        }
    }

    /// The reading of `file` by every reader the system has, one after the other: Music
    /// Understanding, then SoundAnalysis, which names what plays on every Mac. Off the
    /// calling thread, at utility priority. `clock` times each reader, in seconds.
    func read(_ file: URL, clock: @Sendable () -> Double = steadySeconds) async throws -> Reading {
        var reading = Reading()
        if let instruments {
            let started = clock()
            let task = Task.detached(priority: .utility) { try await instruments(file) }
            reading.instruments = try await withTaskCancellationHandler {
                try await task.value
            } onCancel: {
                task.cancel()
            }
            reading.instrumentsSeconds = clock() - started
        }
        if let sounds {
            let started = clock()
            reading.sounds = try await sounds(file)
            reading.soundsSeconds = clock() - started
        }
        return reading
    }
}
