import Foundation
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// The flock's speeds over a corpus track with soft speed limits off and on (ADR 0294), opt-in:
/// `VISUALIZER_SPEEDS=<folder> ./scripts/test --filter SoftSpeedCorpus`. The director on,
/// hearing each track's cached features and map with its own seed, at 131,072 particles and 60
/// frames a second; once a second from 10 s the velocities and positions are read back. The
/// pace is the top speed the hard clamp would hold the flock to, the frame's top speed times its
/// force scale, which with soft limits off is 1. `speeds.tsv` gets a line a run: the share of
/// the flock past the pace, the 99th percentile over it, the share under half of it (each the
/// run's mean of the samples), the run's median of the flock's median speed in units a second,
/// and the share of the flock within 5% of the grid's guard (`CorpusPrevalence.guardShare`),
/// its mean and the share of samples with a tenth or more there. `VISUALIZER_SPEEDS_TRACKS`
/// names the tracks (comma-separated ids), `VISUALIZER_SPEEDS_UNTIL` the seconds each runs,
/// `VISUALIZER_SPEEDS_SOFT` the settings run (`off,on` by default) and
/// `VISUALIZER_SPEEDS_TUNE` (comma-separated `name=value`, `Tune`'s raw names) sets panel
/// values for every run, its text a column of the table.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_SPEEDS"] != nil), .serialized,
    .largeStack)
struct SoftSpeedCorpus {
    static let environment = ProcessInfo.processInfo.environment
    static let fps = 60.0
    static let particles = 131_072

    /// One read of the flock.
    struct Sample {
        var above: Float
        var p99: Float
        var under: Float
        var median: Float
        var guardShare: Float
    }

    @Test func measureTheSpeeds() throws {
        let folder = URL(
            fileURLWithPath: try #require(Self.environment["VISUALIZER_SPEEDS"]),
            isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let ids =
            (Self.environment["VISUALIZER_SPEEDS_TRACKS"]
            ?? "03-tma3-incandescent,02-vapourspace-breathe,06-caspa-louder")
            .split(separator: ",").map(String.init)
        let until = Self.environment["VISUALIZER_SPEEDS_UNTIL"].flatMap(Double.init) ?? 180
        let manifest = try CorpusManifest.load()
        let hash = try FeatureCache.sourceHash()
        let table = folder.appendingPathComponent("speeds.tsv")
        for track in try manifest.tracks(ids) {
            let loaded = try CorpusRenderTests.load(track, hash: hash)
            let settings = (Self.environment["VISUALIZER_SPEEDS_SOFT"] ?? "off,on")
                .split(separator: ",").map { $0 == "on" }
            for soft in settings {
                let samples = try run(loaded, soft: soft, until: until)
                func mean(_ part: (Sample) -> Float) -> Float {
                    samples.map(part).reduce(0, +) / Float(max(samples.count, 1))
                }
                func median(_ part: (Sample) -> Float) -> Float {
                    let sorted = samples.map(part).sorted()
                    return sorted.isEmpty ? 0 : sorted[sorted.count / 2]
                }
                let crowded =
                    Float(samples.filter { $0.guardShare >= 0.1 }.count)
                    / Float(max(samples.count, 1))
                let line = String(
                    format: "%@\t%@\t%@\t%d\t%.4f\t%.3f\t%.4f\t%.4f\t%.4f\t%.4f\n", track.id,
                    soft ? "on" : "off", Self.environment["VISUALIZER_SPEEDS_TUNE"] ?? "-",
                    samples.count, mean(\.above), median(\.p99),
                    mean(\.under), median(\.median), mean(\.guardShare), crowded)
                print("SOFT SPEEDS \(line)", terminator: "")
                try Note17Stills.append(
                    line, to: table,
                    header:
                        "track\tsoft\ttune\tsamples\tpast pace\tp99/pace\tunder half\tmedian u/s"
                        + "\tguard mean\tguard>=0.1\n")
            }
        }
    }

    /// The samples of one run of `loaded`, with soft limits `soft`, to `until` seconds.
    func run(_ loaded: CorpusRun.Loaded, soft: Bool, until: Double) throws -> [Sample] {
        let render = try CorpusRender(
            particles: Self.particles, track: loaded.identity, seed: loaded.seed,
            map: loaded.cache.map, width: 480, height: 270)
        render.renderer.tuning[.softLimits] = soft ? 1 : 0
        for pair in (Self.environment["VISUALIZER_SPEEDS_TUNE"] ?? "").split(separator: ",") {
            let parts = pair.split(separator: "=").map(String.init)
            let tune = try #require(Tune(rawValue: parts[0]), "no value \(parts[0])")
            render.renderer.tuning[tune] = try #require(Double(parts[1]))
        }
        let every = Int(Self.fps)
        let first = 10 * every
        let sampled = { (frame: Int) in frame >= first && frame % every == 0 }
        var samples: [Sample] = []
        _ = try render.run(
            features: CorpusRender.heard(loaded.cache, framesPerSecond: Self.fps),
            framesPerSecond: Self.fps, last: Int(until * Self.fps), draws: sampled,
            holds: sampled,
            onHeld: { _, _ in
                let step = try #require(render.renderer.lastStep)
                let pace = max(step.motion.y * step.softSpeed.y, 1e-5)
                let speeds = try render.renderer.readVelocities().map {
                    simd_length(SIMD3($0.x, $0.y, $0.z))
                }.sorted()
                let count = Float(speeds.count)
                samples.append(
                    Sample(
                        above: Float(speeds.filter { $0 > pace * 1.001 }.count) / count,
                        p99: speeds[speeds.count * 99 / 100] / pace,
                        under: Float(speeds.filter { $0 < 0.5 * pace }.count) / count,
                        median: speeds[speeds.count / 2],
                        guardShare: try CorpusPrevalence.guardShare(render.renderer)))
            })
        return samples
    }
}
