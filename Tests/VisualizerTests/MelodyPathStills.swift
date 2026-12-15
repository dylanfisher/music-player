import Foundation
import TestSupport
import Testing

@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// Stills of the melody's path (ADR 0271) on corpus tracks, for judging its default, opt-in:
/// `VISUALIZER_MELODY_STILLS=<folder> VISUALIZER_MELODY_TRACKS=<ids> ./scripts/test --filter
/// MelodyPathStills`. Each track through the renderer with the director on, as `Note17Stills`
/// draws it, at `VISUALIZER_MELODY_PARTICLES` (2 million by default): a first run draws nothing
/// and finds the frames of the first `VISUALIZER_MELODY_SECONDS` (180 by default) where the
/// path's weight, the place's pull, is at least a half; six of them spread over those frames
/// are drawn with Melody Path at 0, then at `VISUALIZER_MELODY_VALUE` (1 by default). The
/// two rows, one above the other, are `<folder>/<id>/sheet.png`, the frames full size beside
/// it, and each frame's weight and the place's lead in `<folder>/<id>/frames.txt`. Measures
/// only; it changes no default.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_MELODY_STILLS"] != nil),
    .serialized, .largeStack)
struct MelodyPathStills {
    static let environment = ProcessInfo.processInfo.environment
    static let fps = 60.0
    static let moments = 6
    /// A weight this high counts as the path gathering; the frames are taken after the first
    /// `settleSeconds`, when the lead voice has had time to choose.
    static let gathering: Float = 0.5
    static let settleSeconds = 10.0

    @Test func writeTheSheets() throws {
        let out = URL(
            fileURLWithPath: try #require(Self.environment["VISUALIZER_MELODY_STILLS"]),
            isDirectory: true)
        let ids = try #require(Self.environment["VISUALIZER_MELODY_TRACKS"]).split(separator: ",")
            .map(String.init)
        let particles =
            Self.environment["VISUALIZER_MELODY_PARTICLES"].flatMap(Int.init)
            ?? 2_000_000
        let seconds = Self.environment["VISUALIZER_MELODY_SECONDS"].flatMap(Double.init) ?? 180
        let value = Self.environment["VISUALIZER_MELODY_VALUE"].flatMap(Double.init) ?? 1
        let hash = try FeatureCache.sourceHash()
        for track in try CorpusManifest.load().tracks(ids) {
            let loaded = try CorpusRenderTests.load(track, hash: hash)
            let features = Array(
                CorpusRender.heard(loaded.cache, framesPerSecond: Self.fps)
                    .prefix(Int(seconds * Self.fps)))
            func render(_ melodyPath: Double) throws -> CorpusRender {
                let render = try CorpusRender(
                    particles: particles, track: loaded.identity, seed: loaded.seed,
                    map: loaded.cache.map)
                render.renderer.tuning[.melodyPath] = melodyPath
                return render
            }
            // The path's weight and the place's lead each frame, drawing nothing.
            var weights: [Float] = []
            var leads: [String] = []
            let scan = try render(0)
            _ = try scan.run(
                features: features, framesPerSecond: Self.fps, draws: { _ in false },
                onStep: { _, _ in
                    weights.append(scan.renderer.direction?.melodyPath.w ?? 0)
                    leads.append(scan.renderer.director.leadVoice.describe(.place))
                })
            let settled = Int(Self.settleSeconds * Self.fps)
            var gathered = weights.indices.filter {
                $0 >= settled && weights[$0] >= Self.gathering
            }
            if gathered.count < Self.moments {
                // Too few: the strongest frames, apart, so the sheet still shows the most.
                gathered = weights.indices.filter { $0 >= settled }
                    .sorted { weights[$0] > weights[$1] }.prefix(Self.moments * 60).sorted()
            }
            try #require(gathered.count >= Self.moments, "\(track.id) too short")
            // The middle of each sixth of the frames, 1-based as the run counts them.
            let frames = (0..<Self.moments).map {
                gathered[(2 * $0 + 1) * gathered.count / (2 * Self.moments)] + 1
            }
            let folder = out.appendingPathComponent(track.id, isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var text = String(
                format:
                    "%@, %d particles, the first %.0f s: the path's weight at least %.1f on %.1f%% of frames after %.0f s\nframe  seconds  weight  place\n",
                track.id, particles, seconds, Self.gathering,
                100
                    * Double(
                        weights.indices.filter {
                            $0 >= settled && weights[$0] >= Self.gathering
                        }.count) / Double(max(weights.count - settled, 1)), Self.settleSeconds)
            for frame in frames {
                text += String(
                    format: "%5d  %7.2f  %6.2f  %@\n", frame, Double(frame) / Self.fps,
                    weights[frame - 1], leads[frame - 1])
            }
            var rows: [[DropStills.Still]] = []
            for melodyPath in [0, value] {
                let run = try render(melodyPath)
                var row: [DropStills.Still] = []
                _ = try run.run(
                    features: features, framesPerSecond: Self.fps, last: frames.max(),
                    draws: { frames.contains($0) }, holds: { frames.contains($0) },
                    onHeld: { frame, at in
                        let pixels = try run.pixels()
                        let name = String(format: "path%.2f-%06.2fs", melodyPath, at)
                        try FlockClipTests.writePNG(
                            pixels, to: folder.appendingPathComponent(name + ".png"))
                        let image = try StillImage.image(
                            pixels, width: CorpusRender.width, height: CorpusRender.height)
                        row.append(
                            DropStills.Still(
                                label: String(
                                    format: "Melody Path %.2f, %.1f s, weight %.2f", melodyPath,
                                    at, weights[frame - 1]),
                                image: try StillImage.scaled(image, longEdge: 320)))
                    })
                rows.append(row)
            }
            try text.write(
                to: folder.appendingPathComponent("frames.txt"), atomically: true, encoding: .utf8)
            print(text)
            try StillImage.writePNG(
                try DropStills().sheet(
                    rows,
                    title: String(
                        format:
                            "%@: Melody Path 0 (top) and %.2f (bottom), six moments the path gathers",
                        track.id, value)),
                to: folder.appendingPathComponent("sheet.png", isDirectory: false))
        }
    }
}
