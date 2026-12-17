import Foundation
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography
@testable import VisualizerCorpus

/// The director's answers to the beat frame by frame (item 23, part 3), opt-in by
/// `VISUALIZER_FOLLOWS`: `<id>:<from>-<to>` windows, comma-separated, each frame of each window
/// over the track's cached features at the cache's rate, to
/// `.build/visualizer-corpus/follows/<id>-<from>-<to>.tsv`: the clock, the breath's lane and
/// its swell, the pulse's period, the kick and its wave, the low pulse, the pump's gate and
/// the light, and the audio's low onset, level and the drum tracker's kick.
/// `VISUALIZER_CORPUS_TUNE`, `name=value` pairs split by commas, sets those levers. No GPU; the
/// copies are read only.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_FOLLOWS"] != nil), .largeStack)
struct FollowsMusicMeasure {
    struct Window {
        var id: String
        var from: Double
        var to: Double
    }

    @Test func measure() throws {
        guard let asked = ProcessInfo.processInfo.environment["VISUALIZER_FOLLOWS"] else { return }
        let windows = asked.split(separator: ",").map { part -> Window in
            let halves = part.split(separator: ":")
            let span = halves[1].split(separator: "-").map { Double($0)! }
            return Window(id: String(halves[0]), from: span[0], to: span[1])
        }
        let manifest = try CorpusManifest.load()
        let hash = try FeatureCache.sourceHash()
        let folder = CorpusPaths.results.appendingPathComponent("follows")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for id in Set(windows.map(\.id)) {
            let mine = windows.filter { $0.id == id }
            let track = try manifest.tracks([id])[0]
            let loaded = try CorpusRun.load(track, folder: CorpusPaths.folder, hash: hash)
            let features = loaded.cache.features
            var rows = [String](repeating: Self.header, count: mine.count)
            // `DirectorTimeline.run`'s loop, with the director itself in reach.
            var director = Director(seed: loaded.seed)
            director.startTrack(loaded.identity, seed: loaded.seed)
            var shaping = AudioShaping()
            let base = try SnapshotMoment.tuned(
                TuningValues(), ProcessInfo.processInfo.environment["VISUALIZER_CORPUS_TUNE"] ?? "")
            let rate = loaded.cache.framesPerSecond
            for frame in 1...features.count {
                let seconds = Double(frame) / rate
                if frame == 1 { director.useMap(loaded.cache.map) }
                let live = features[frame - 1]
                let heard = shaping.features(
                    live: live, mode: .live, smoothingSeconds: base[.audioSmoothing],
                    dt: 1 / rate)
                let direction = director.step(
                    features: heard, occupancy: nil, dt: Float(1 / rate), base: base,
                    position: seconds)
                let trace = director.trace(direction)
                for (index, window) in mine.enumerated()
                where seconds >= window.from && seconds <= window.to {
                    rows[index] += Self.row(seconds, direction, trace, live, director)
                }
            }
            for (index, window) in mine.enumerated() {
                let name = "\(id)-\(Int(window.from))-\(Int(window.to)).tsv"
                try rows[index].write(
                    to: folder.appendingPathComponent(name), atomically: true, encoding: .utf8)
            }
        }
    }

    static let header =
        "s\tbeats\tphase\tlocked\tbpm\tint\tbreathX\tbreathY\tbreathW\tswell\tperiod\tkick"
        + "\tlowOnset\tkickWave\tpumpGate\tlight\tshock\tkickPush\tthump\taudioLow\tlevel"
        + "\tdrumKick\tkickConf\tformation\tdropShare\tdrumsOut\thearing\tdrive\tswimDrums\tswimShare\n"

    static func row(
        _ seconds: Double, _ d: Direction, _ t: DirectorTrace, _ f: LiveFeatures,
        _ director: Director
    ) -> String {
        // The swell as `PulseBreath.swelled` works it out, which lives with the renderer.
        let b = d.breath
        let place = b.y - b.y.rounded(.down)
        let x = place < 0.5 ? place / 0.5 : 1 - (place - 0.5) / 0.5
        let swell =
            0.05 * max(b.x, 0) * min(max(b.z, 0) / 0.6, 1) * max(b.w, 0)
            * x * x * (3 - 2 * x)
        let values: [String] = [
            String(format: "%.4f", seconds), "\(t.beats)", String(format: "%.3f", t.beatPhase),
            t.isLocked ? "1" : "0", String(format: "%.1f", t.bpm),
            String(format: "%.3f", t.intensity), String(format: "%.3f", b.x),
            String(format: "%.3f", b.y), String(format: "%.3f", b.w),
            String(format: "%.5f", swell), "\(d.pulsePeriod)", String(format: "%.3f", d.kick),
            String(format: "%.3f", d.lowOnset ?? -1), String(format: "%.3f", d.kickWave),
            String(format: "%.3f", d.pumpGate), String(format: "%.3f", d.light),
            String(format: "%.3f", d.shock),
            String(format: "%.3f", d.orchestrated[.kickWavePush]),
            String(format: "%.3f", d.orchestrated[.thumpPush]),
            String(format: "%.3f", f.onsets.x), String(format: "%.3f", f.level),
            String(format: "%.3f", f.drums.kick), String(format: "%.3f", f.drums.kickConfidence),
            "\(t.formation)", String(format: "%.3f", director.afterDrop.share),
            String(format: "%.3f", director.layers.drums.value),
            director.heardKick.hearing ? "1" : "0", String(format: "%.3f", director.drive),
            String(format: "%.3f", director.heardSnare.swimmers.frame.drums),
            String(format: "%.3f", director.heardSnare.swimmers.frame.share),
        ]
        return values.joined(separator: "\t") + "\n"
    }
}
