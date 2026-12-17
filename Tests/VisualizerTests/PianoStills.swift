import CoreGraphics
import Foundation
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// The piano's glints (ADR 0253, ADR 0432) as stills, opt-in:
/// `VISUALIZER_PIANO_STILLS=<folder> ./scripts/test --filter PianoStills`. On a corpus track
/// (`VISUALIZER_PIANO_TRACK`, the solo piano of 35 by default), the formation the panel holds
/// (`VISUALIZER_PIANO_FORMATION`, the torus by default), at each of the moments
/// `VISUALIZER_PIANO_AT` names (20, 45 and 70 s by default): the first note the analysis
/// reports at or after it, read from the features alone, so a build before a change and one
/// after it draw the same note. In the folder, each moment's strip,
/// `<label>-<moment>.png`, from the first frame drawn after the note to half a second on, the
/// frame at about 125 ms alone, `<label>-<moment>-125ms.png`, and `measures.txt`, the lit edge
/// p99 (ADR 0400) and fog (ADR 0273) over the 2 s from the note, a frame in 6, at each moment
/// and their mean. `<label>` is `VISUALIZER_PIANO_LABEL`. Measures only; it changes nothing.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_PIANO_STILLS"] != nil),
    .serialized, .largeStack)
struct PianoStills {
    static let environment = ProcessInfo.processInfo.environment
    static let fps = 120.0
    /// The strip's frames after the note's, at 120 fps: about 8, 67, 125, 250 and 500 ms.
    static let offsets = [1, 8, 15, 30, 60]
    static let pairOffset = 15
    /// The frames after the note's the measures read: 2 s, a frame in 6.
    static let measured = Set(stride(from: 1, through: 240, by: 6))
    static let edge = 480

    @Test func drawTheGlints() throws {
        let out = URL(fileURLWithPath: try #require(Self.environment["VISUALIZER_PIANO_STILLS"]))
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let label = Self.environment["VISUALIZER_PIANO_LABEL"] ?? "glints"
        let id = Self.environment["VISUALIZER_PIANO_TRACK"] ?? "35-emahoy-homeless-wanderer"
        let formationName = Self.environment["VISUALIZER_PIANO_FORMATION"] ?? "torus"
        let formation = try #require(Formation(rawValue: formationName), "\(formationName)")
        let moments = (Self.environment["VISUALIZER_PIANO_AT"] ?? "20,45,70")
            .split(separator: ",").compactMap { Double(String($0)) }
        let particles =
            Self.environment["VISUALIZER_PIANO_PARTICLES"].flatMap(Int.init) ?? 2_000_000
        let entry = try #require(try CorpusManifest.load().tracks([id]).first)
        let loaded = try CorpusRenderTests.load(entry, hash: try FeatureCache.sourceHash())
        let features = CorpusRender.heard(loaded.cache, framesPerSecond: Self.fps)
        let (width, height) = (960, 540)

        var report = "\(id) \(formationName) \(label):\n"
        var (sharpSum, fogSum) = (0.0, 0.0)
        for moment in moments {
            // The first note at or after the moment: the newest lane's key changed or its
            // strength risen, as the analysis reports a note.
            let from = Int(moment * Self.fps)
            let note = try #require(
                (max(from, 1)..<features.count).first { frame in
                    let (now, last) = (features[frame].notes, features[frame - 1].notes)
                    return now[1] >= 0.1 && (now[0] != last[0] || now[1] > last[1] + 0.05)
                }, "no note after \(moment) s")
            let render = try CorpusRender(
                particles: particles, track: loaded.identity, seed: loaded.seed,
                map: loaded.cache.map, width: width, height: height)
            render.renderer.tuning[.formation] = Double(
                Formation.allCases.firstIndex(of: formation)!)
            var frames: [CGImage] = []
            var (sharpness, fog, count) = (0.0, 0.0, 0)
            _ = try render.run(
                features: features, framesPerSecond: Self.fps, last: note + 241,
                draws: { $0 >= note - Int(Self.fps) },
                holds: { Self.offsets.contains($0 - note) || Self.measured.contains($0 - note) },
                onHeld: { frame, _ in
                    if Self.offsets.contains(frame - note) {
                        frames.append(
                            try StillImage.scaled(
                                try StillImage.image(
                                    try render.pixels(), width: width, height: height),
                                longEdge: Self.edge))
                    }
                    if Self.measured.contains(frame - note) {
                        let image = try render.reducedImage()
                        let (w, h) = (PictureDescriptors.width, PictureDescriptors.height)
                        sharpness +=
                            PictureDescriptors(pixels: image, width: w, height: h).sharpness
                        fog += Fog.of(pixels: image, width: w, height: h)
                        count += 1
                    }
                })
            try #require(frames.count == Self.offsets.count, "\(frames.count) frames held")
            try #require(count == Self.measured.count, "\(count) frames measured")
            let name = "\(label)-\(Int(moment))"
            try StillImage.writePNG(
                try Self.strip(frames, title: name), to: out.appendingPathComponent("\(name).png"))
            try StillImage.writePNG(
                frames[Self.offsets.firstIndex(of: Self.pairOffset)!],
                to: out.appendingPathComponent("\(name)-125ms.png"))
            let (meanSharp, meanFog) = (sharpness / Double(count), fog / Double(count))
            (sharpSum, fogSum) = (sharpSum + meanSharp, fogSum + meanFog)
            report += String(
                format: "  note at %.3f s: lit edge p99 %.4f  fog %.4f\n",
                Double(note) / Self.fps, meanSharp, meanFog)
        }
        report += String(
            format: "  mean: lit edge p99 %.4f  fog %.4f\n", sharpSum / Double(moments.count),
            fogSum / Double(moments.count))
        let url = out.appendingPathComponent("measures.txt")
        let kept = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        try (kept + report).write(to: url, atomically: true, encoding: .utf8)
    }

    /// `frames` side by side, each labelled with its time after the note.
    static func strip(_ frames: [CGImage], title: String) throws -> CGImage {
        let (w, h) = (frames[0].width, frames[0].height)
        let context = try StillImage.context(width: w * frames.count, height: h + 24)
        context.setFillColor(gray: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: w * frames.count, height: h + 24))
        for (index, frame) in frames.enumerated() {
            context.draw(frame, in: CGRect(x: index * w, y: 0, width: w, height: h))
            let ms = Int((Double(offsets[index]) / fps * 1000).rounded())
            StillImage.label(
                index == 0 ? "\(title)   +\(ms) ms" : "+\(ms) ms", in: context,
                x: CGFloat(index * w + 6), y: CGFloat(h + 7))
        }
        return try #require(context.makeImage())
    }
}
