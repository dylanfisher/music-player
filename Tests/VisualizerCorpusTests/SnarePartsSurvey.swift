import Foundation
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography
@testable import VisualizerCorpus

/// How often the snare's throw takes each part of the body over the corpus (ADR 0442), opt-in
/// by `VISUALIZER_SNARE_PARTS`: corpus ids, comma-separated, or `all`. Each track's cached
/// features through the director at the cache's rate, as `FollowsMusicMeasure` runs them, the
/// tracks side by side, to `.build/visualizer-corpus/snare-parts.tsv`: for each track the
/// snares thrown, those that took the body (not the swimmers alone), how many under each kind,
/// the mean share a part took, and the first throws of each kind, for stills.
/// `VISUALIZER_CORPUS_TUNE` sets levers. No GPU; the copies are read only.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_SNARE_PARTS"] != nil),
    .largeStack)
struct SnarePartsSurvey {
    /// One track's counts.
    struct Counts: Sendable {
        var line: String
        var kinds: [SnareParts.Kind: Int]
    }

    /// The tracks' counts as they come in.
    final class Results: @unchecked Sendable {
        let lock = NSLock()
        var counts: [String: Counts] = [:]
    }

    @Test func survey() throws {
        guard let asked = ProcessInfo.processInfo.environment["VISUALIZER_SNARE_PARTS"] else {
            return
        }
        let manifest = try CorpusManifest.load()
        let ids =
            asked == "all"
            ? manifest.tracks.map(\.id) : asked.split(separator: ",").map(String.init)
        let base = try SnapshotMoment.tuned(
            TuningValues(), ProcessInfo.processInfo.environment["VISUALIZER_CORPUS_TUNE"] ?? "")
        let results = Results()
        DispatchQueue.concurrentPerform(iterations: ids.count) { index in
            let counted =
                (try? Self.count(ids[index], manifest: manifest, base: base))
                ?? Counts(line: "\(ids[index])\tnot cached", kinds: [:])
            print(counted.line)
            results.lock.withLock { results.counts[ids[index]] = counted }
        }
        let kinds = SnareParts.Kind.allCases
        var text =
            "track\tsnares\tbody's\t" + kinds.map(\.rawValue).joined(separator: "\t")
            + "\tmean share\tfirst throws\n"
        var totals = [SnareParts.Kind: Int]()
        for id in ids {
            let counted = results.counts[id]!
            text += counted.line + "\n"
            for (kind, count) in counted.kinds { totals[kind, default: 0] += count }
        }
        text += "all\t\t\t" + kinds.map { "\(totals[$0] ?? 0)" }.joined(separator: "\t") + "\n"
        print(text)
        try FileManager.default.createDirectory(
            at: CorpusPaths.results, withIntermediateDirectories: true)
        try text.write(
            to: CorpusPaths.results.appendingPathComponent("snare-parts.tsv"), atomically: true,
            encoding: .utf8)
    }

    static func count(_ id: String, manifest: CorpusManifest, base: TuningValues) throws -> Counts {
        let track = try manifest.tracks([id])[0]
        let loaded = try CorpusRun.load(
            track, folder: CorpusPaths.folder, hash: try FeatureCache.sourceHash())
        let features = loaded.cache.features
        var director = Director(seed: loaded.seed)
        director.startTrack(loaded.identity, seed: loaded.seed)
        var shaping = AudioShaping()
        let rate = loaded.cache.framesPerSecond
        var counts = [SnareParts.Kind: Int]()
        var (snares, body, shares) = (0, 0, Float(0))
        var firsts = [SnareParts.Kind: [String]]()
        for frame in 1...features.count {
            let seconds = Double(frame) / rate
            if frame == 1 { director.useMap(loaded.cache.map) }
            let heard = shaping.features(
                live: features[frame - 1], mode: .live, smoothingSeconds: base[.audioSmoothing],
                dt: 1 / rate)
            let direction = director.step(
                features: heard, occupancy: nil, dt: Float(1 / rate), base: base,
                position: seconds)
            guard direction.snareTwist != 0 else { continue }
            snares += 1
            guard direction.swimmers.snare != .swimmers else { continue }
            body += 1
            let part = direction.snarePart
            counts[part.kind, default: 0] += 1
            if part.kind != .whole { shares += part.share }
            if (firsts[part.kind]?.count ?? 0) < 3 {
                firsts[part.kind, default: []].append(
                    String(format: "%@ %.2f s (%.2f)", part.kind.rawValue, seconds, part.share))
            }
        }
        let parts = body - (counts[.whole] ?? 0)
        let line =
            "\(id)\t\(snares)\t\(body)\t"
            + SnareParts.Kind.allCases.map { "\(counts[$0] ?? 0)" }.joined(separator: "\t")
            + String(format: "\t%.2f\t", parts > 0 ? shares / Float(parts) : 0)
            + SnareParts.Kind.allCases.flatMap { firsts[$0] ?? [] }.joined(separator: ", ")
        return Counts(line: line, kinds: counts)
    }
}
