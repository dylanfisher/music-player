import CoreGraphics
import Foundation
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// The populations (ADR 0457), opt-in: `VISUALIZER_POPULATIONS_STILLS=<folder>
/// VISUALIZER_POPULATIONS_TRACK=<id> ./scripts/test --filter PopulationStills`. On the corpus
/// track, at its map's first `VISUALIZER_POPULATIONS_EVENTS` (3) layer events after 20 s (or
/// the seconds `VISUALIZER_POPULATIONS_AT` names, comma-separated), with `VISUALIZER_CORPUS_TUNE`'s
/// levers (`populations=1,formation=field` for the spike's own), at
/// `VISUALIZER_CORPUS_PARTICLES` (500,000): `<label>-<seconds>.png`, a strip from 2 s before the
/// event to 6 s after, and `measures.txt`, every half second's species apart: the mean distance
/// between the species' centres over their mean spread (and each pair's), the share of the
/// light each one gives, the frame's fog (ADR 0273) and lit share, the director's populations,
/// and the means. `<label>` is `VISUALIZER_POPULATIONS_LABEL`. Measures only.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_POPULATIONS_STILLS"] != nil),
    .serialized, .largeStack)
struct PopulationStills {
    static let environment = ProcessInfo.processInfo.environment
    static let fps = 60.0
    static let offsets = [-120, -30, 30, 90, 180, 360]
    /// The measured frames: every half second of the strip's span.
    static let measured = Array(stride(from: -120, through: 360, by: 30))
    static let edge = 400

    @Test func drawThePopulations() throws {
        let out = URL(
            fileURLWithPath: try #require(Self.environment["VISUALIZER_POPULATIONS_STILLS"]))
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let label = Self.environment["VISUALIZER_POPULATIONS_LABEL"] ?? "populations"
        let id = try #require(Self.environment["VISUALIZER_POPULATIONS_TRACK"])
        let particles =
            Self.environment["VISUALIZER_CORPUS_PARTICLES"].flatMap(Int.init) ?? 500_000
        let tuning = try SnapshotMoment.tuned(
            TuningValues(), Self.environment["VISUALIZER_CORPUS_TUNE"] ?? "")
        let entry = try #require(try CorpusManifest.load().tracks([id]).first)
        let loaded = try CorpusRenderTests.load(entry, hash: try FeatureCache.sourceHash())
        // The corpus caches' maps carry no layers: the stored Music Understanding results
        // under `VISUALIZER_POPULATIONS_RESULTS` (the repository's results folder) give them.
        var map = loaded.cache.map
        let results =
            Self.environment["VISUALIZER_POPULATIONS_RESULTS"].map {
                URL(fileURLWithPath: $0, isDirectory: true)
            } ?? CorpusPaths.results
        if map.layers == nil,
            let (reading, _) = try UnderstandingRun.storedMusic(
                of: id, results: results)
        {
            map.layers = SoundLayers(
                instruments: reading.instruments, durationSeconds: map.durationSeconds)
        }
        let events = LayerEvents(map: map).events
        let count = Self.environment["VISUALIZER_POPULATIONS_EVENTS"].flatMap(Int.init) ?? 3
        let moments: [(Double, String)] =
            Self.environment["VISUALIZER_POPULATIONS_AT"].map {
                $0.split(separator: ",").map { (Double(String($0))!, "at") }
            }
            ?? Array(events.filter { $0.seconds > 20 }.prefix(count)).map {
                ($0.seconds, $0.kind.rawValue)
            }
        try #require(!moments.isEmpty, "no layer events: \(events.map(\.kind))")
        let features = CorpusRender.heard(loaded.cache, framesPerSecond: Self.fps)
        let (width, height) = (800, 450)
        let frames = moments.map { Int($0.0 * Self.fps) }
        var held: [Int: CGImage] = [:]
        var gpu: [Double] = []
        var (fogs, lits) = ([Double](), [Double]())
        var report = "\(label) \(id), \(particles) particles, \(tuning.float(.populations))\n"
        let render = try CorpusRender(
            particles: particles, track: loaded.identity, seed: loaded.seed, map: map,
            width: width, height: height, tuning: tuning)
        func wanted(_ frame: Int) -> Bool {
            frames.contains { Self.measured.contains(frame - $0) }
        }
        _ = try render.run(
            features: features, framesPerSecond: Self.fps, last: frames.max()! + 361,
            draws: { frame in frames.contains { frame >= $0 - 150 && frame <= $0 + 361 } },
            holds: wanted,
            onGrid: { grid in gpu.append(grid.gpuMilliseconds) },
            onHeld: { frame, seconds in
                if frames.contains(where: { Self.offsets.contains(frame - $0) }) {
                    held[frame] = try StillImage.scaled(
                        try StillImage.image(try render.pixels(), width: width, height: height),
                        longEdge: Self.edge)
                }
                let image = try render.reducedImage()
                let fog = Fog.of(
                    pixels: image, width: PictureDescriptors.width,
                    height: PictureDescriptors.height)
                let lit = Double(render.renderer.litShare ?? -1)
                fogs.append(fog)
                lits.append(lit)
                report +=
                    String(format: "%7.2f s  ", seconds)
                    + Self.apart(
                        try render.renderer.readPositions(),
                        try render.renderer.readLights())
                    + String(format: "  fog %.3f lit %.3f", fog, lit)
                    + Self.frame(render.renderer.direction?.populations) + "\n"
            })
        for (index, frame) in frames.enumerated() {
            let strip = try Self.offsets.map { try #require(held[frame + $0]) }
            let name = String(format: "%@-%03.0f", label, moments[index].0)
            try StillImage.writePNG(
                try Self.strip(strip, title: "\(label) \(moments[index].1)"),
                to: out.appendingPathComponent("\(name).png"))
        }
        report += String(
            format: "means over %d frames: fog %.4f lit %.4f\n", fogs.count,
            fogs.reduce(0, +) / Double(max(fogs.count, 1)),
            lits.reduce(0, +) / Double(max(lits.count, 1)))
        let sorted = gpu.sorted()
        report += String(
            format: "GPU ms over %d drawn frames: mean %.2f  p95 %.2f  worst %.2f\n",
            sorted.count, sorted.reduce(0, +) / Double(max(sorted.count, 1)),
            sorted.isEmpty ? 0 : sorted[sorted.count * 95 / 100], sorted.last ?? 0)
        let url = out.appendingPathComponent("measures.txt")
        let kept = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        try (kept + report).write(to: url, atomically: true, encoding: .utf8)
    }

    /// How far apart the three species are: the mean distance between their centres over the
    /// mean of their spreads (each one's RMS distance from its centre), and each one's share
    /// of the light.
    static func apart(_ positions: [SIMD4<Float>], _ lights: [SIMD4<Float>]) -> String {
        var sums = [SIMD3<Double>](repeating: .zero, count: 3)
        var squares = [Double](repeating: 0, count: 3)
        var counts = [Double](repeating: 0, count: 3)
        var light = [Double](repeating: 0, count: 3)
        for (index, value) in positions.enumerated() {
            let kind = min(Int((value.w * 3571).truncatingRemainder(dividingBy: 1) * 3), 2)
            let at = SIMD3<Double>(Double(value.x), Double(value.y), Double(value.z))
            sums[kind] += at
            squares[kind] += simd_length_squared(at)
            counts[kind] += 1
            let lit = lights[index]
            light[kind] += Double(lit.x + lit.y + lit.z)
        }
        let centres = (0..<3).map { sums[$0] / max(counts[$0], 1) }
        let spreads = (0..<3).map {
            sqrt(max(squares[$0] / max(counts[$0], 1) - simd_length_squared(centres[$0]), 0))
        }
        let between =
            (simd_distance(centres[0], centres[1]) + simd_distance(centres[1], centres[2])
                + simd_distance(centres[0], centres[2])) / 3
        // Two species' apart alone: their centres' distance over their mean spread.
        func pair(_ a: Int, _ b: Int) -> Double {
            simd_distance(centres[a], centres[b]) / max((spreads[a] + spreads[b]) / 2, 1e-9)
        }
        let total = max(light.reduce(0, +), 1e-9)
        return String(
            format: "apart %.3f (bv %.2f bd %.2f vd %.2f)  spreads %.3f %.3f %.3f  "
                + "light bass %.2f voice %.2f drums %.2f",
            between / max(spreads.reduce(0, +) / 3, 1e-9), pair(0, 1), pair(0, 2), pair(1, 2),
            spreads[0], spreads[1], spreads[2],
            light[0] / total, light[1] / total, light[2] / total)
    }

    /// The director's populations: share, pulls (bass, voice, drums) and the centres.
    static func frame(_ frame: Populations.Frame?) -> String {
        guard let frame else { return "  no direction" }
        func at(_ v: SIMD3<Float>) -> String { String(format: "%.2f,%.2f,%.2f", v.x, v.y, v.z) }
        return String(
            format: "  share %.2f pulls %.2f %.2f %.2f  at %@ %@ %@", frame.share, frame.pulls.x,
            frame.pulls.y, frame.pulls.z, at(frame.bassAt), at(frame.voiceAt), at(frame.drumsAt))
    }

    static func strip(_ frames: [CGImage], title: String) throws -> CGImage {
        let (w, h) = (frames[0].width, frames[0].height)
        let context = try StillImage.context(width: w * frames.count, height: h + 24)
        context.setFillColor(gray: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: w * frames.count, height: h + 24))
        for (index, frame) in frames.enumerated() {
            context.draw(frame, in: CGRect(x: index * w, y: 0, width: w, height: h))
            let s = Double(offsets[index]) / fps
            StillImage.label(
                index == 0 ? "\(title)   \(s) s" : String(format: "%+.1f s", s), in: context,
                x: CGFloat(index * w + 6), y: CGFloat(h + 7))
        }
        return try #require(context.makeImage())
    }
}
