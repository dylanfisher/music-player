import AVFoundation
import Analysis
import Foundation
import SoundAnalysis

/// `SoundAnalysis`'s built-in classifier, as `SoundLabels` asks it, over a whole file ahead of
/// time (99v0c3, ADR 0274), with what it knows and what it cost.
enum SoundClassifier {
    static let hopSeconds = SoundLabels.hopSeconds
    static let defaultWindowSeconds = SoundLabels.defaultWindowSeconds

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

    /// The classifier over `file`, keeping `labels`' scores. A label it doesn't know fails.
    static func run(
        _ file: URL, windowSeconds: Double = defaultWindowSeconds,
        labels: [String] = SoundScores.listed
    ) throws -> Run {
        let request = try SoundLabels.request(windowSeconds: windowSeconds)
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
        let collector = SoundLabels.Collector(labels: labels)
        try analyzer.add(request, withObserver: collector)
        let cpuBefore = cpuSeconds()
        let started = Date()
        analyzer.analyze()
        let wall = Date().timeIntervalSince(started)
        let cpu = cpuSeconds() - cpuBefore
        let windows: [SoundScores.Window]
        do {
            windows = try collector.windows()
        } catch SoundReadingError.soundAnalysis(let why) {
            throw CorpusError.badSoundAnalysis(why)
        }
        return Run(
            windows: windows, durationSeconds: durationSeconds, known: known,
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
}
