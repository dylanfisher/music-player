#if canImport(MusicUnderstanding)
    import AVFoundation
    import Foundation
    import MusicUnderstanding

    /// Apple's Music Understanding over a whole file (99v0c2, ADR 0274), every analysis it has. It
    /// exists from macOS 27 on, and the SDK has it for Intel as well as Apple silicon; its
    /// interface picks no compute unit and names none, so the run records the process's CPU time
    /// beside the wall clock. Its results are `Codable`: they are stored as it encodes them and
    /// read back by `MusicReading`, on any macOS.
    @available(macOS 27, *)
    enum MusicAnalyzer {
        /// One file's results, as the framework encodes them, and what they cost.
        struct Run {
            var json: Data
            var facts: MusicReading.RunFacts
        }

        static func run(_ file: URL) async throws -> Run {
            let audio = try AVAudioFile(forReading: file)
            let durationSeconds = Double(audio.length) / audio.processingFormat.sampleRate
            let cpuBefore = SoundClassifier.cpuSeconds()
            let started = Date()
            let session = try await MusicUnderstandingSession(asset: AVURLAsset(url: file))
            let result = try await session.analyze()
            let wall = Date().timeIntervalSince(started)
            let cpu = SoundClassifier.cpuSeconds() - cpuBefore
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            // Silence's loudness is minus infinity, which JSON has no number for.
            encoder.nonConformingFloatEncodingStrategy = .convertToString(
                positiveInfinity: MusicReading.infinity,
                negativeInfinity: "-" + MusicReading.infinity,
                nan: MusicReading.notANumber)
            return Run(
                json: try encoder.encode(result),
                facts: MusicReading.RunFacts(
                    durationSeconds: durationSeconds, wallSeconds: wall, cpuSeconds: cpu,
                    system: ProcessInfo.processInfo.operatingSystemVersionString,
                    machine: try MusicReading.RunFacts.machine()))
        }
    }
#endif
