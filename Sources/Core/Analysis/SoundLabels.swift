import CoreMedia
import Foundation
import SoundAnalysis

/// `SoundAnalysis`'s built-in classifier (`.version1`, macOS 12 on) over a whole file, its
/// windows a second apart (ADR 0274), which the corpus tool's labels and the map's voice layer
/// (ADR 0279) both read. The request picks no compute unit: it runs mostly on the CPU, through
/// Core ML, and sends a little work to the GPU through Metal. The file analyzer reads only the
/// file's first channel.
package enum SoundLabels {
    package static let hopSeconds = 1.0
    package static let defaultWindowSeconds = 3.0
    /// The labels read as a voice, the vocal gate.
    package static let voice = ["singing", "rapping", speech, "choir_singing", "humming"]
    /// A voice that speaks, and those with a tune or a beat to it that are heard as it too.
    package static let speech = "speech"
    package static let performed = voice.filter { $0 != speech }
    /// The labels a map keeps, and the corpus tool reads (99v0c3, ADR 0310): the voice,
    /// instruments, a room and a crowd, field sounds, the rest, and `music`, which says
    /// whether the classifier hears music at all. Kept by name, in this order.
    package static let listed =
        voice + [
            "whistling", "yodeling",
            "piano", "electric_piano", "synthesizer", "hammond_organ", "organ", "electric_guitar",
            "acoustic_guitar", "bass_guitar", "double_bass", "drum_kit", "bass_drum", "snare_drum",
            "hi_hat", cymbal, "tabla", "violin_fiddle", "cello", "orchestra", "brass_instrument",
            "saxophone", "flute", "harp", "sitar", "steelpan", "vibraphone", "marimba_xylophone",
            "timpani", "gong", "theremin",
            "applause", "cheering", "crowd", "booing", "laughter",
            "rain", "thunder", "sea_waves", "wind", "bird", "fire_crackle",
            "disc_scratching", "silence", music,
        ]
    /// The groups of labels the reading by kind counts (99v0d, ADR 0311), each heard where
    /// any of its labels is.
    package static let drums = ["drum_kit", "bass_drum", "snare_drum", "hi_hat", cymbal]
    package static let strings = ["orchestra", "violin_fiddle", "cello", "timpani", "harp"]
    package static let jazzBand = ["saxophone", "brass_instrument", "double_bass", "vibraphone"]
    package static let crowd = ["applause", "cheering", "crowd"]
    package static let piano = ["piano"]
    package static let electricGuitar = ["electric_guitar"]
    package static let synthesizer = ["synthesizer"]
    /// The families whose coming in the director answers (ADR 0479), with `strings`,
    /// `synthesizer` and `crowd`.
    package static let keys = piano + ["electric_piano", "hammond_organ", "organ"]
    package static let horns = ["brass_instrument", "saxophone"]
    package static let guitars = electricGuitar + ["acoustic_guitar"]
    /// The crash and ride, which the director's crash reading takes as a prior (ADR 0471).
    package static let cymbal = "cymbal"
    /// The label every second of a track holds.
    package static let music = "music"
    /// The score from which a label counts as heard: over it, the voice labels read a voice in
    /// no second of the corpus's instrumental tracks but 1%, and in at least 22% of every
    /// track with a sung, rapped or spoken part (ADR 0274).
    package static let heardScore: Float = 0.3

    /// One classifier window: where it starts, how long it is, and its scores by label.
    package struct Window: Equatable, Sendable {
        package var startSeconds: Double
        package var seconds: Double
        package var scores: [String: Double]
    }

    /// The request, its windows `windowSeconds` long and `hopSeconds` apart. The overlap
    /// factor is the share of a window the next one repeats, so the hop is the window times
    /// one less the overlap.
    package static func request(windowSeconds: Double) throws -> SNClassifySoundRequest {
        let request = try SNClassifySoundRequest(classifierIdentifier: .version1)
        request.windowDuration = CMTime(seconds: windowSeconds, preferredTimescale: 48_000)
        request.overlapFactor = 1 - hopSeconds / windowSeconds
        return request
    }

    /// The default request's windows over `file`, keeping `labels`' scores, on a task of its
    /// own at utility priority. Cancelling the task cancels the analysis, which then stops
    /// within a window, and throws `CancellationError` rather than the windows read so far.
    static func windows(of file: URL, labels: [String]) async throws -> [Window] {
        let analyzer = Analyzer(try SNAudioFileAnalyzer(url: file))
        let collector = Collector(labels: labels)
        try analyzer.file.add(
            request(windowSeconds: defaultWindowSeconds), withObserver: collector)
        await withTaskCancellationHandler {
            await offMain {
                // A cancel before `analyze()` starts would find nothing to cancel.
                guard !analyzer.cancelled, !Task.isCancelled else { return }
                analyzer.file.analyze()
            }
        } onCancel: {
            analyzer.cancel()
        }
        try Task.checkCancellation()
        return try collector.windows()
    }

    /// The analyzer, reached from the task that runs it and from the cancel handler: Apple
    /// documents `cancelAnalysis()` as the way to stop an `analyze()` running on another
    /// thread. `file` is set once and immutable; `cancelled` is guarded by `lock`.
    private final class Analyzer: @unchecked Sendable {
        let file: SNAudioFileAnalyzer
        private let lock = NSLock()
        private var wasCancelled = false

        init(_ file: SNAudioFileAnalyzer) { self.file = file }

        var cancelled: Bool { lock.withLock { wasCancelled } }

        func cancel() {
            lock.withLock { wasCancelled = true }
            file.cancelAnalysis()
        }
    }

    /// For each of `seconds` seconds, the index in `sorted`, windows in order of their starts,
    /// of the window whose middle is nearest the second's: each second's scores are heard
    /// centered on it.
    package static func nearest(_ sorted: [Window], seconds: Int) -> [Int] {
        precondition(!sorted.isEmpty, "a window to take")
        var nearest = 0
        return (0..<seconds).map { second in
            let middle = Double(second) + 0.5
            func distance(_ index: Int) -> Double {
                abs(sorted[index].startSeconds + sorted[index].seconds / 2 - middle)
            }
            while nearest + 1 < sorted.count, distance(nearest + 1) <= distance(nearest) {
                nearest += 1
            }
            return nearest
        }
    }

    /// A score of 0 to 1 in a byte, clamped.
    /// A label a window has no score for.
    package struct Missing: Error, Equatable {
        package let label: String

        /// The reading's error for it.
        var reading: SoundReadingError { .soundAnalysis("a window without \(label)") }
    }

    /// `labels`' scores each of `seconds` seconds from `sorted`, windows in order of their
    /// starts, a byte a label, second by second, from the window centered nearest each second
    /// (`nearest`). The first label a window lacks fails.
    package static func codes(
        _ sorted: [Window], seconds: Int, labels: [String]
    ) throws(Missing) -> Data {
        var bytes = Data(capacity: seconds * labels.count)
        for nearest in nearest(sorted, seconds: seconds) {
            for label in labels {
                guard let score = sorted[nearest].scores[label] else { throw Missing(label: label) }
                bytes.append(code(score))
            }
        }
        return bytes
    }

    package static func code(_ score: Double) -> UInt8 {
        UInt8((min(max(score, 0), 1) * 255).rounded())
    }

    /// The analyzer's results, kept behind a lock as they come, from whichever thread it calls on.
    package final class Collector: NSObject, SNResultsObserving, @unchecked Sendable {
        let labels: [String]
        // Every access holds `lock`.
        private let lock = NSLock()
        private var kept: [Window] = []
        private var failure: (any Error)?

        package init(labels: [String]) { self.labels = labels }

        package func request(_ request: any SNRequest, didProduce result: any SNResult) {
            guard let result = result as? SNClassificationResult else {
                lock.withLock {
                    failure =
                        failure
                        ?? SoundReadingError.soundAnalysis(
                            "a result of kind \(type(of: result))")
                }
                return
            }
            var scores: [String: Double] = [:]
            for label in labels {
                if let found = result.classification(forIdentifier: label) {
                    scores[label] = found.confidence
                }
            }
            let window = Window(
                startSeconds: result.timeRange.start.seconds,
                seconds: result.timeRange.duration.seconds, scores: scores)
            lock.withLock { kept.append(window) }
        }

        package func request(_ request: any SNRequest, didFailWithError error: any Error) {
            lock.withLock { failure = error }
        }

        /// The windows kept, or the first failure.
        package func windows() throws -> [Window] {
            try lock.withLock {
                if let failure { throw failure }
                return kept
            }
        }
    }
}

/// Why a system framework's reading of a file failed, or doesn't read.
package enum SoundReadingError: Error, Equatable, CustomStringConvertible {
    case soundAnalysis(String)
    case musicUnderstanding(String)

    package var description: String {
        switch self {
        case .soundAnalysis(let why): "SoundAnalysis: \(why)"
        case .musicUnderstanding(let why): "Music Understanding: \(why)"
        }
    }
}
