import AVFoundation
import CoreMedia
import Foundation
import SoundAnalysis

/// `SoundAnalysis`'s built-in classifier (`.version1`) over a whole file ahead of time
/// (99v0c3, ADR 0274), its windows a second apart. The request picks no compute unit: it runs
/// mostly on the CPU, through Core ML, and sends a little work to the GPU through Metal.
/// The file analyzer reads only the file's first channel.
enum SoundClassifier {
    static let hopSeconds = 1.0
    static let defaultWindowSeconds = 3.0

    /// One file's windows and what they cost.
    struct Run {
        var windows: [SoundScores.Window]
        var durationSeconds: Double
        /// Every label the classifier gives.
        var known: [String]
        /// The window lengths it accepts.
        var allowed: ClosedRange<Double>
        var wallSeconds: Double
        /// The process's CPU time over the analysis, user and system.
        var cpuSeconds: Double
    }

    /// The request, its windows `windowSeconds` long and `hopSeconds` apart. The overlap
    /// factor is the share of a window the next one repeats, so the hop is the window times
    /// one less the overlap.
    static func request(windowSeconds: Double) throws -> SNClassifySoundRequest {
        let request = try SNClassifySoundRequest(classifierIdentifier: .version1)
        request.windowDuration = CMTime(seconds: windowSeconds, preferredTimescale: 48_000)
        request.overlapFactor = 1 - hopSeconds / windowSeconds
        return request
    }

    /// The classifier over `file`, keeping `labels`' scores. A label it doesn't know fails.
    static func run(
        _ file: URL, windowSeconds: Double = defaultWindowSeconds,
        labels: [String] = SoundScores.listed
    ) throws -> Run {
        let request = try request(windowSeconds: windowSeconds)
        let known = request.knownClassifications
        for label in labels where !known.contains(label) {
            throw CorpusError.badSoundAnalysis("the classifier has no label \(label)")
        }
        let allowed: ClosedRange<Double> =
            switch request.windowDurationConstraint {
            case .durationRange(let range): range.start.seconds...range.end.seconds
            case .enumeratedDurations(let durations):
                if let first = durations.first, let last = durations.last {
                    first.seconds...last.seconds
                } else {
                    throw CorpusError.badSoundAnalysis("no window lengths allowed")
                }
            @unknown default:
                throw CorpusError.badSoundAnalysis("a window constraint of an unknown kind")
            }
        let audio = try AVAudioFile(forReading: file)
        let durationSeconds = Double(audio.length) / audio.processingFormat.sampleRate
        let analyzer = try SNAudioFileAnalyzer(url: file)
        let collector = Collector(labels: labels)
        try analyzer.add(request, withObserver: collector)
        let cpuBefore = cpuSeconds()
        let started = Date()
        analyzer.analyze()
        let wall = Date().timeIntervalSince(started)
        let cpu = cpuSeconds() - cpuBefore
        return Run(
            windows: try collector.windows(), durationSeconds: durationSeconds, known: known,
            allowed: allowed, wallSeconds: wall, cpuSeconds: cpu)
    }

    static func cpuSeconds() -> Double {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        func seconds(_ time: timeval) -> Double {
            Double(time.tv_sec) + Double(time.tv_usec) / 1_000_000
        }
        return seconds(usage.ru_utime) + seconds(usage.ru_stime)
    }

    /// The analyzer's results, kept behind a lock as they come, from whichever thread it calls on.
    private final class Collector: NSObject, SNResultsObserving, @unchecked Sendable {
        let labels: [String]
        // Every access holds `lock`.
        private let lock = NSLock()
        private var kept: [SoundScores.Window] = []
        private var failure: (any Error)?

        init(labels: [String]) { self.labels = labels }

        func request(_ request: any SNRequest, didProduce result: any SNResult) {
            guard let result = result as? SNClassificationResult else {
                lock.withLock {
                    failure =
                        failure
                        ?? CorpusError.badSoundAnalysis("a result of kind \(type(of: result))")
                }
                return
            }
            var scores: [String: Double] = [:]
            for label in labels {
                if let found = result.classification(forIdentifier: label) {
                    scores[label] = found.confidence
                }
            }
            let window = SoundScores.Window(
                startSeconds: result.timeRange.start.seconds,
                seconds: result.timeRange.duration.seconds, scores: scores)
            lock.withLock { kept.append(window) }
        }

        func request(_ request: any SNRequest, didFailWithError error: any Error) {
            lock.withLock { failure = error }
        }

        func windows() throws -> [SoundScores.Window] {
            try lock.withLock {
                if let failure { throw failure }
                return kept
            }
        }
    }
}
