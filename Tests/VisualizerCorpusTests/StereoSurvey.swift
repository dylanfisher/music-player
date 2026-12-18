import Foundation
import Testing

@testable import Analysis
@testable import VisualizerCorpus

/// The corpus's stereo image from its cached features (ADR 0444), opt-in by
/// `VISUALIZER_STEREO_SURVEY`: corpus ids, comma-separated, or `all`. For each track its width's
/// mean and 90th percentile, each band group's mean and 90th percentile of the pan's size, the
/// share of hits (onsets of a group over 0.5) panned past 0.2, and the widest and the most
/// panned 4 s, for the stills: the most panned by the hits' pan, each group's onset times its
/// pan, summed. To `.build/visualizer-corpus/stereo-survey.tsv`. No GPU; the copies are read
/// only.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_STEREO_SURVEY"] != nil))
struct StereoSurvey {
    static let window = 4.0

    final class Results: @unchecked Sendable {
        let lock = NSLock()
        var lines: [String: String] = [:]
    }

    @Test func survey() throws {
        let asked = try #require(ProcessInfo.processInfo.environment["VISUALIZER_STEREO_SURVEY"])
        let manifest = try CorpusManifest.load()
        let ids =
            asked == "all"
            ? manifest.tracks.map(\.id) : asked.split(separator: ",").map(String.init)
        let hash = try FeatureCache.sourceHash()
        let results = Results()
        DispatchQueue.concurrentPerform(iterations: ids.count) { index in
            let line =
                (try? Self.line(ids[index], manifest: manifest, hash: hash))
                ?? "\(ids[index])\tnot cached"
            print(line)
            results.lock.withLock { results.lines[ids[index]] = line }
        }
        var text =
            "track\twidth mean\twidth p90\t|pan| mean low mid high\t|pan| p90 low mid high"
            + "\thits panned\twidest 4 s (width)\tmost panned 4 s (hits' pan)\n"
        for id in ids { text += results.lines[id]! + "\n" }
        print(text)
        try FileManager.default.createDirectory(
            at: CorpusPaths.results, withIntermediateDirectories: true)
        try text.write(
            to: CorpusPaths.results.appendingPathComponent("stereo-survey.tsv"),
            atomically: true, encoding: .utf8)
    }

    static func line(_ id: String, manifest: CorpusManifest, hash: String) throws -> String {
        let track = try manifest.tracks([id])[0]
        let loaded = try CorpusRun.load(track, folder: CorpusPaths.folder, hash: hash)
        let features = loaded.cache.features
        let rate = loaded.cache.framesPerSecond
        func percentile(_ values: [Float], _ share: Double) -> Float {
            let sorted = values.sorted()
            return sorted.isEmpty ? 0 : sorted[Int(Double(sorted.count - 1) * share)]
        }
        let widths = features.map(\.stereo.width)
        let pans = (0..<3).map { group in features.map { abs($0.stereo.pan[group]) } }
        var (hits, panned) = (0, 0)
        // Each frame's hits' pan, signed: each group's onset over 0.5 times its pan.
        let hitPan = features.map { heard -> Float in
            var sum: Float = 0
            for group in 0..<3 where heard.onsets[group] > 0.5 {
                sum += heard.onsets[group] * heard.stereo.pan[group]
            }
            return sum
        }
        for heard in features {
            for group in 0..<3 where heard.onsets[group] > 0.5 {
                hits += 1
                if abs(heard.stereo.pan[group]) > 0.2 { panned += 1 }
            }
        }
        let span = Int(window * rate)
        func best(_ values: [Float]) -> (second: Double, mean: Float) {
            guard values.count > span else { return (0, 0) }
            var sum = values[0..<span].reduce(0, +)
            var top = (start: 0, sum: sum)
            for start in 1...(values.count - span) {
                sum += values[start + span - 1] - values[start - 1]
                if sum > top.sum { top = (start, sum) }
            }
            return (Double(top.start) / rate, top.sum / Float(span))
        }
        let widest = best(widths)
        let mostPanned = best(hitPan.map(abs))
        let side = hitPan[
            Int(
                mostPanned.second * rate)..<min(
                    Int(mostPanned.second * rate) + span, hitPan.count)
        ].reduce(0, +)
        return String(
            format: "%@\t%.3f\t%.3f\t%.2f %.2f %.2f\t%.2f %.2f %.2f\t%.2f\t%.1f s (%.2f)"
                + "\t%.1f s (%.3f, %@)",
            id, widths.reduce(0, +) / Float(max(widths.count, 1)), percentile(widths, 0.9),
            pans[0].reduce(0, +) / Float(features.count),
            pans[1].reduce(0, +) / Float(features.count),
            pans[2].reduce(0, +) / Float(features.count), percentile(pans[0], 0.9),
            percentile(pans[1], 0.9), percentile(pans[2], 0.9),
            Double(panned) / Double(max(hits, 1)), widest.second, widest.mean,
            mostPanned.second, mostPanned.mean, side < 0 ? "left" : "right")
    }
}
