import Foundation
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography
@testable import VisualizerCorpus

/// The body's pace and the accents' over the corpus, for a slow body under fast accents (plan item
/// 29), opt-in by `VISUALIZER_BODY_PACE`: corpus ids, comma-separated. Each track's cached features
/// through the director at the cache's rate, as `CameraStepsMeasure` runs them, at
/// `VISUALIZER_CORPUS_TUNE`'s levers, to `.build/visualizer-corpus/body-pace/<id>.tsv`, a row a
/// tenth of a second: the tier and the character as shown, the share of a slow body, the body's
/// values (top speed, force scale, flow, path, orbs' spin, orbit), the look's changes and ease, the
/// camera's move, and the accents' largest in the tenth (kick, its wave, shock, snare, burst,
/// comet, light, a cut) and the hue. No GPU; the copies are read only.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_BODY_PACE"] != nil),
    .largeStack)
struct BodyPaceMeasure {
    @Test func measure() throws {
        guard let asked = ProcessInfo.processInfo.environment["VISUALIZER_BODY_PACE"] else {
            return
        }
        let manifest = try CorpusManifest.load()
        let tune = ProcessInfo.processInfo.environment["VISUALIZER_CORPUS_TUNE"] ?? ""
        let base = try SnapshotMoment.tuned(TuningValues(), tune)
        let folder = CorpusPaths.results.appendingPathComponent("body-pace")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let tag = tune.isEmpty ? "tip" : tune.replacingOccurrences(of: ",", with: "_")
        _ = try CorpusRun.eachTrack(
            try manifest.tracks(asked.split(separator: ",").map(String.init))
        ) {
            track in
            let text = try Self.run(track.id, manifest: manifest, base: base)
            try text.write(
                to: folder.appendingPathComponent("\(track.id)-\(tag).tsv"), atomically: true,
                encoding: .utf8)
            print("\(track.id) done")
        }
    }

    static let header =
        "s\tbpm\ttier\tcalm\thardness\tshare\ttopSpeed\tforceScale\tflowSpeed\tpathSpeed"
        + "\torbSpin\torbitSpeed\tlooks\tease\ttween\tkick\tkickWave\tshock\tsnare\tburst"
        + "\tcomet\tlight\tcut\thue\n"

    static func run(_ id: String, manifest: CorpusManifest, base: TuningValues) throws -> String {
        let track = try manifest.tracks([id])[0]
        let loaded = try CorpusRun.load(
            track, folder: CorpusPaths.folder, hash: try FeatureCache.sourceHash())
        let features = loaded.cache.features
        var director = Director(seed: loaded.seed)
        director.startTrack(loaded.identity, seed: loaded.seed)
        var shaping = AudioShaping()
        let rate = loaded.cache.framesPerSecond
        let every = max(Int((rate / 10).rounded()), 1)
        let dt = Float(1 / rate)
        var text = header
        var most = [Float](repeating: 0, count: 8)
        for frame in 1...features.count {
            let seconds = Double(frame) / rate
            if frame == 1 { director.useMap(loaded.cache.map) }
            let heard = shaping.features(
                live: features[frame - 1], mode: .live, smoothingSeconds: base[.audioSmoothing],
                dt: 1 / rate)
            let d = director.step(
                features: heard, occupancy: nil, dt: dt, base: base, position: seconds)
            let accents: [Float] = [
                d.kick, d.kickWave, d.shock, d.snareTwist, d.burst, d.comet, d.light,
                d.camera.cut ? 1 : 0,
            ]
            for index in most.indices { most[index] = max(most[index], accents[index]) }
            guard frame % every == 0 else { continue }
            let shown = director.shown
            let body = BodyPace(base, director.shown, director.bodyWhen.share)
            var values: [String] = [
                String(format: "%.2f", seconds),
                String(format: "%.1f", 60 / director.clock.beatSeconds),
                director.cuts.tier.map { "\($0)" } ?? "-",
            ]
            values += [shown.calm, shown.hardness, body.share, d.topSpeed, d.forceScale]
                .map { String(format: "%.5f", $0) }
            values += [d.flowSpeed, d.pathSpeed, d.orbSpin, d.orbitSpeed]
                .map { String(format: "%.5f", $0) }
            values += [
                "\(director.looks.changes)", String(format: "%.3f", director.looks.easeTime),
                String(format: "%.3f", director.cuts.tween?.duration ?? 0),
            ]
            values += most.map { String(format: "%.4f", $0) }
            values.append(String(format: "%.5f", d.baseHue))
            text += values.joined(separator: "\t") + "\n"
            most = [Float](repeating: 0, count: 8)
        }
        return text
    }
}
