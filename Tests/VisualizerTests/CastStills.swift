import CoreGraphics
import Foundation
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// Stills of the track's cast (99u2, ADR 0271), opt-in:
/// `VISUALIZER_CAST_STILLS=<folder> ./scripts/test --filter CastStills`. For each track the
/// director alone runs the whole track with the cast off and on, for the share of time whose
/// palette takes all its color from the base hue, a few particles' or none, and the cast; two
/// moments, the first and last of `LeadStills.moments` of the run with the cast, are drawn at
/// 2 million particles, played from the track's start, before (off) and after (on). One
/// labelled sheet, `sheet.png`, and `README.md` with the figures, in the folder; with
/// `VISUALIZER_CAST_FIGURES_ONLY=1`, the figures alone, drawing nothing.
@Suite(.largeStack) struct CastStills {
    static let environment = ProcessInfo.processInfo.environment

    @Test func renderTheCast() throws {
        guard let out = Self.environment["VISUALIZER_CAST_STILLS"] else { return }
        let folder = URL(fileURLWithPath: out, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let manifest = try CorpusManifest.load()
        let hash = try FeatureCache.sourceHash()
        var rows: [[DropStills.Still]] = []
        var readme = [
            "# The track's cast", "",
            "Cast off (before) against on (after), the director alone over each whole track at "
                + "\(CorpusRun.framesPerSecond) fps. The palettes shown, weighted by their blend: "
                + "the share of time whose palette takes all its color from the base hue, a few "
                + "particles' or none.", "",
            "| track | before: all / a few / none | after: all / a few / none | cast |",
            "|---|---|---|---|",
        ]
        var cellLines: [String] = []
        for id in LeadStills.tracks {
            let track = try #require(manifest.tracks.first { $0.id.hasPrefix(id) })
            let loaded = try CorpusRenderTests.load(track, hash: hash)
            let cache = loaded.cache
            var shares: [String] = []
            var leads: [String] = []
            var cast = "-"
            for on in [0.0, 1] {
                var base = TuningValues()
                base[.trackCast] = on
                var governed = [Double](repeating: 0, count: Palette.HueUse.allCases.count)
                _ = DirectorTimeline.run(
                    track: loaded.identity, seed: loaded.seed, map: cache.map,
                    framesPerSecond: CorpusRun.framesPerSecond, base: base,
                    observe: { _, direction, trace in
                        let look = direction.look
                        let share = Double(look.paletteShare)
                        governed[look.palette.hueUse.rawValue] += share
                        governed[look.fromPalette.hueUse.rawValue] += 1 - share
                        guard on == 1 else { return }
                        leads.append(trace.leads.lead(of: .hue)?.label ?? "none")
                        cast = trace.cast?.description ?? "-"
                    },
                    features: { frame in
                        frame <= cache.features.count ? cache.features[frame - 1] : nil
                    })
                let total = max(governed.reduce(0, +), 1)
                shares.append(
                    governed.map { String(format: "%.0f%%", 100 * $0 / total) }.joined(
                        separator: " / "))
            }
            readme.append("| \(track.id) | \(shares[0]) | \(shares[1]) | \(cast) |")
            let found = LeadStills.moments(leads, fps: CorpusRun.framesPerSecond)
            let moments = found.count > 1 ? [found.first!, found.last!] : found
            guard Self.environment["VISUALIZER_CAST_FIGURES_ONLY"] == nil else { continue }
            for on in [false, true] {
                let stills = try Self.stills(of: id, loaded, at: moments, cast: on)
                rows.append(stills)
                cellLines += stills.map { "- \($0.label)" }
            }
        }
        readme += [
            "",
            "Cells, row by row (track, time, formation, palette, the hue's lead, the "
                + "base hue):",
        ]
        readme += cellLines
        try (readme.joined(separator: "\n") + "\n").write(
            to: folder.appendingPathComponent("README.md", isDirectory: false), atomically: true,
            encoding: .utf8)
        guard !rows.isEmpty else { return }
        try StillImage.writePNG(
            try DropStills().sheet(
                rows, title: "the track's cast: each track before (off), then after (on)"),
            to: folder.appendingPathComponent("sheet.png", isDirectory: false))
    }

    /// The stills of `loaded` at `moments`, in seconds, with the cast on or off.
    static func stills(
        of id: String, _ loaded: CorpusRun.Loaded, at moments: [Double], cast: Bool
    ) throws -> [DropStills.Still] {
        let fps = CorpusFull.framesPerSecond
        let render = try CorpusRender(
            particles: CorpusFull.particles, track: loaded.identity, seed: loaded.seed,
            map: loaded.cache.map)
        render.renderer.tuning[.trackCast] = cast ? 1 : 0
        let frames = Set(moments.map { Int(($0 * fps).rounded()) })
        var made: [DropStills.Still] = []
        _ = try render.run(
            features: CorpusRender.heard(loaded.cache, framesPerSecond: fps),
            framesPerSecond: fps, last: frames.max()! + 1, draws: { frames.contains($0) },
            holds: { frames.contains($0) },
            onHeld: { _, seconds in
                let image = try StillImage.image(
                    render.pixels(), width: CorpusRender.width, height: CorpusRender.height)
                let director = render.renderer.director
                let look = director.looks.look
                let hue = render.renderer.direction.map { $0.baseHue * 360 } ?? 0
                let label =
                    "\(id) \(ContactSheet.clock(seconds)) \(look.formation.rawValue) "
                    + "\(look.palette.rawValue) "
                    + "\(director.leadVoice.lead(of: .hue)?.label ?? "none")"
                    + String(format: " hue %.0f°", hue) + (cast ? "" : " (before)")
                made.append(
                    DropStills.Still(
                        label: label,
                        image: try StillImage.scaled(image, longEdge: DropStills.edge)))
            },
            onStep: { _, _ in })
        return made
    }
}
