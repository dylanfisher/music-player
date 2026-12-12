import Foundation

#if canImport(MusicUnderstanding)
    import MusicUnderstanding
#endif

/// Where a song map's sound layers come from (ADR 0279): the system frameworks this Mac has,
/// each a closure, so tests choose them without the frameworks. A nil reader is one the system
/// doesn't have.
package struct LayerReaders: Sendable {
    /// Music Understanding's instrument activity of a file, as the JSON its `SessionResult`
    /// encodes to.
    var instruments: (@Sendable (URL) async throws -> Data)?
    /// SoundAnalysis's windows over a file, with the voice labels' scores. Blocks the calling
    /// thread.
    var voice: (@Sendable (URL) throws -> [SoundLabels.Window])?

    /// The readers of this Mac: Music Understanding from macOS 27, SoundAnalysis on every
    /// macOS the app runs on.
    static var system: LayerReaders {
        LayerReaders(
            instruments: systemInstruments,
            voice: { try SoundLabels.windows(of: $0, labels: SoundLabels.voice) })
    }

    /// No readers, so a map's layers are all absent; for benchmarks of the map alone.
    package static let none = LayerReaders(instruments: nil, voice: nil)

    private static var systemInstruments: (@Sendable (URL) async throws -> Data)? {
        #if canImport(MusicUnderstanding)
            if #available(macOS 27, *) {
                return { file in
                    try MusicUnderstandingJSON.encode(
                        await MusicUnderstandingJSON.analyze(file, for: [.instrumentActivity]))
                }
            }
        #endif
        return nil
    }

    /// What one reader gives for a file, before the map's length is known.
    enum Reading: Sendable {
        case instruments(Data)
        case voice([SoundLabels.Window])
        case nothing

        /// The layers of a track `durationSeconds` long.
        func layers(durationSeconds: Double) throws -> SoundLayers {
            switch self {
            case .instruments(let json):
                SoundLayers(
                    instruments: try MusicUnderstandingJSON.instruments(
                        MusicUnderstandingJSON.decode(json).instrumentActivity),
                    durationSeconds: durationSeconds)
            case .voice(let windows):
                try SoundLayers(voiceWindows: windows, durationSeconds: durationSeconds)
            case .nothing: SoundLayers()
            }
        }
    }

    /// The reading of `file` by the first reader the system has: Music Understanding, which
    /// hears all three parts, before SoundAnalysis, which hears only the voice. Off the
    /// calling thread, at utility priority.
    func read(_ file: URL) async throws -> Reading {
        if let instruments {
            let task = Task.detached(priority: .utility) { try await instruments(file) }
            return .instruments(
                try await withTaskCancellationHandler {
                    try await task.value
                } onCancel: {
                    task.cancel()
                })
        }
        if let voice { return .voice(try await offMain { try voice(file) }) }
        return .nothing
    }
}
