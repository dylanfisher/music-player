import CoreGraphics
import Foundation
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// A bass return's answer (ADR 0437) as a strip, opt-in:
/// `VISUALIZER_RETURN_STILLS=<folder> ./scripts/test --filter BassReturnStills`. On a corpus
/// track (`VISUALIZER_RETURN_TRACK`, Chubrub by default) at the second `VISUALIZER_RETURN_AT`
/// names (49.385, Chubrub's return, by default), with every lever at its default and 2 million
/// particles (`VISUALIZER_RETURN_PARTICLES`): `<label>.png`, frames from a second before the
/// moment to two after, and `measures.txt`, the lit edge p99 (ADR 0400) and fog (ADR 0273)
/// over the 2 s from the moment, a frame in 6. `<label>` is `VISUALIZER_RETURN_LABEL`. A before
/// and after read the same features; with `VISUALIZER_CORPUS_LANE` a lane whose map is the
/// one before the change. Measures only; it changes nothing.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_RETURN_STILLS"] != nil),
    .serialized, .largeStack)
struct BassReturnStills {
    static let environment = ProcessInfo.processInfo.environment
    static let fps = 120.0
    /// The strip's frames from the moment's, at 120 fps: -1 s, -250 ms, 8, 67, 125, 250 and
    /// 500 ms, 1 s and 2 s.
    static let offsets = [-120, -30, 1, 8, 15, 30, 60, 120, 240]
    /// The frames after the moment's the measures read: 2 s, a frame in 6.
    static let measured = Set(stride(from: 1, through: 240, by: 6))
    static let edge = 480

    @Test func drawTheReturn() throws {
        let out = URL(fileURLWithPath: try #require(Self.environment["VISUALIZER_RETURN_STILLS"]))
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let label = Self.environment["VISUALIZER_RETURN_LABEL"] ?? "return"
        let id = Self.environment["VISUALIZER_RETURN_TRACK"] ?? "27-edrush-chubrub"
        let at = Self.environment["VISUALIZER_RETURN_AT"].flatMap(Double.init) ?? 49.385
        let particles =
            Self.environment["VISUALIZER_RETURN_PARTICLES"].flatMap(Int.init) ?? 2_000_000
        let entry = try #require(try CorpusManifest.load().tracks([id]).first)
        let loaded = try CorpusRenderTests.load(entry, hash: try FeatureCache.sourceHash())
        let features = CorpusRender.heard(loaded.cache, framesPerSecond: Self.fps)
        let (width, height) = (960, 540)
        let moment = Int(at * Self.fps)
        let render = try CorpusRender(
            particles: particles, track: loaded.identity, seed: loaded.seed,
            map: loaded.cache.map, width: width, height: height)
        var frames: [CGImage] = []
        var (sharpness, fog, count) = (0.0, 0.0, 0)
        _ = try render.run(
            features: features, framesPerSecond: Self.fps, last: moment + 241,
            draws: { $0 >= moment - 2 * Int(Self.fps) },
            holds: { Self.offsets.contains($0 - moment) || Self.measured.contains($0 - moment) },
            onHeld: { frame, _ in
                if Self.offsets.contains(frame - moment) {
                    frames.append(
                        try StillImage.scaled(
                            try StillImage.image(try render.pixels(), width: width, height: height),
                            longEdge: Self.edge))
                }
                if Self.measured.contains(frame - moment) {
                    let image = try render.reducedImage()
                    let (w, h) = (PictureDescriptors.width, PictureDescriptors.height)
                    sharpness += PictureDescriptors(pixels: image, width: w, height: h).sharpness
                    fog += Fog.of(pixels: image, width: w, height: h)
                    count += 1
                }
            })
        try #require(frames.count == Self.offsets.count, "\(frames.count) frames held")
        try #require(count == Self.measured.count, "\(count) frames measured")
        try StillImage.writePNG(
            try Self.strip(frames, title: label), to: out.appendingPathComponent("\(label).png"))
        let report = String(
            format: "%@ %@ at %.3f s, %d particles: lit edge p99 %.4f  fog %.4f\n", label, id,
            at, particles, sharpness / Double(count), fog / Double(count))
        let url = out.appendingPathComponent("measures.txt")
        let kept = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        try (kept + report).write(to: url, atomically: true, encoding: .utf8)
    }

    /// `frames` side by side, each labelled with its time from the moment.
    static func strip(_ frames: [CGImage], title: String) throws -> CGImage {
        let (w, h) = (frames[0].width, frames[0].height)
        let context = try StillImage.context(width: w * frames.count, height: h + 24)
        context.setFillColor(gray: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: w * frames.count, height: h + 24))
        for (index, frame) in frames.enumerated() {
            context.draw(frame, in: CGRect(x: index * w, y: 0, width: w, height: h))
            let ms = Int((Double(offsets[index]) / fps * 1000).rounded())
            StillImage.label(
                index == 0 ? "\(title)   \(ms) ms" : "\(ms > 0 ? "+" : "")\(ms) ms", in: context,
                x: CGFloat(index * w + 6), y: CGFloat(h + 7))
        }
        return try #require(context.makeImage())
    }
}
