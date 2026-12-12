import CoreGraphics
import Foundation
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// Stills of the hue through the lead voice (99u2, ADR 0271), opt-in:
/// `VISUALIZER_LEAD_STILLS=<folder> ./scripts/test --filter LeadStills`. For each track the
/// director alone runs the whole track at a Lead voice of 0 and of its default, for the hue's
/// spread and its large changes a minute; the four moments are the middles of the longest
/// stretches of the hue's different leads at the default. Each moment is drawn at 2 million
/// particles, played from the track's start, in two rows, before (0) and after (the default).
/// One labelled sheet, `sheet.png`, and `README.md` with the figures, in the folder; with
/// `VISUALIZER_LEAD_FIGURES_ONLY=1`, the figures alone, drawing nothing.
@Suite struct LeadStills {
    static let environment = ProcessInfo.processInfo.environment

    /// The tracks the brief named, by id prefix: the piano, the melody some of the time, the
    /// layers and the key.
    static let tracks = ["05", "02", "30"]
    /// A stretch of one lead shorter than this is no moment, and the opening is skipped while
    /// the drivers settle.
    static let shortest = 4.0
    static let settle = 10.0
    /// Two moments at least this far apart.
    static let apart = 15.0
    /// A change of hue counted, in turns: 30 degrees.
    static let change: Float = 30.0 / 360

    /// How far a palette's colors come from the base hue: all of them (the orbs' hues, two or
    /// three hues set from it), a few particles in it and the rest gray or dark, or none (a
    /// ramp by speed, a hue by heading, blue and orange by speed and crowding).
    static func governed(_ palette: Palette) -> Int {
        switch palette {
        case .director, .hues, .duotone, .complement, .triad: 0
        case .mono, .tracer, .melody: 1
        case .ember, .heading, .shadows: 2
        }
    }
    static let governance = ["all from the base hue", "a few in it", "none from it"]

    /// One run's hue figures.
    struct Figures {
        /// The hue's circular standard deviation, in degrees.
        var spread: Double
        /// Changes of more than `change` from the hue last counted, a minute.
        var changes: Double
    }

    /// The figures of `hues`, one a frame over `seconds`.
    static func figures(_ hues: [Float], seconds: Double) -> Figures {
        var (x, y) = (0.0, 0.0)
        for hue in hues {
            x += cos(2 * .pi * Double(hue))
            y += sin(2 * .pi * Double(hue))
        }
        let length = (x * x + y * y).squareRoot() / Double(max(hues.count, 1))
        let spread = (-2 * log(max(length, 1e-9))).squareRoot() / (2 * .pi) * 360
        var anchor = hues.first ?? 0
        var count = 0
        for hue in hues where abs(KeyHue.wrapped(hue - anchor)) > change {
            count += 1
            anchor = hue
        }
        return Figures(spread: spread, changes: Double(count) / (seconds / 60))
    }

    /// The moments of a run whose hue lead was `leads`, one a frame at `fps`: for each lead,
    /// most time first, the middle of its longest stretch, then the middles of the next
    /// longest stretches, then points within the longest, up to four, in time order.
    static func moments(_ leads: [String], fps: Double) -> [Double] {
        var stretches: [(lead: String, start: Double, length: Double)] = []
        var start = 0
        for index in 1...leads.count where index == leads.count || leads[index] != leads[start] {
            let (from, to) = (Double(start) / fps, Double(index) / fps)
            if to - max(from, settle) >= shortest {
                stretches.append((leads[start], max(from, settle), to - max(from, settle)))
            }
            start = index
        }
        let longest = stretches.sorted { $0.length > $1.length }
        var totals: [String: Double] = [:]
        for stretch in stretches { totals[stretch.lead, default: 0] += stretch.length }
        var chosen: [Double] = []
        func take(_ stretch: (lead: String, start: Double, length: Double)) {
            let middle = stretch.start + stretch.length / 2
            if chosen.count < 4, chosen.allSatisfy({ abs($0 - middle) >= apart }) {
                chosen.append(middle)
            }
        }
        for lead in totals.keys.sorted(by: { totals[$0]! > totals[$1]! }) {
            if let stretch = longest.first(where: { $0.lead == lead }) { take(stretch) }
        }
        for stretch in longest { take(stretch) }
        // A track with few stretches gives more moments within its longest.
        for stretch in longest {
            for start in stride(
                from: stretch.start, to: stretch.start + stretch.length - shortest, by: apart)
            {
                take((stretch.lead, start, shortest))
            }
        }
        return chosen.sorted()
    }

    @Test func renderTheHueThroughTheLead() throws {
        guard let out = Self.environment["VISUALIZER_LEAD_STILLS"] else { return }
        let folder = URL(fileURLWithPath: out, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let manifest = try CorpusManifest.load()
        let hash = try FeatureCache.sourceHash()
        let strength = Tune.leadVoice.defaultValue
        var rows: [[DropStills.Still]] = []
        var readme = [
            "# The hue through the lead voice", "",
            "Lead voice 0 (before) against \(strength) (after). Figures over each whole track, "
                + "the director alone at \(CorpusRun.framesPerSecond) fps: the base hue's "
                + "circular standard deviation and its changes of over 30 degrees a minute.", "",
            "| track | spread before | spread after | changes/min before | changes/min after |",
            "|---|---|---|---|---|",
        ]
        var momentLines: [String] = []
        var governLines: [String] = []
        var renderLines: [String] = []
        for id in Self.tracks {
            let track = try #require(manifest.tracks.first { $0.id.hasPrefix(id) })
            let loaded = try CorpusRenderTests.load(track, hash: hash)
            let cache = loaded.cache
            var figures: [Figures] = []
            var leads: [String] = []
            var runs: [[Float]] = []
            var governed = [Double](repeating: 0, count: 3)
            for value in [0, strength] {
                var base = TuningValues()
                base[.leadVoice] = value
                var hues: [Float] = []
                let run = DirectorTimeline.run(
                    track: loaded.identity, seed: loaded.seed, map: cache.map,
                    framesPerSecond: CorpusRun.framesPerSecond, base: base,
                    observe: { _, direction, trace in
                        hues.append(direction.baseHue)
                        guard value != 0 else { return }
                        leads.append(trace.leads.lead(of: .hue)?.label ?? "none")
                        let look = direction.look
                        let share = Double(look.paletteShare)
                        governed[Self.governed(look.palette)] += share
                        governed[Self.governed(look.fromPalette)] += 1 - share
                    },
                    features: { frame in
                        frame <= cache.features.count ? cache.features[frame - 1] : nil
                    })
                figures.append(Self.figures(hues, seconds: run.seconds))
                runs.append(hues)
            }
            readme.append(
                String(
                    format: "| %@ | %.1f° | %.1f° | %.1f | %.1f |", track.id, figures[0].spread,
                    figures[1].spread, figures[0].changes, figures[1].changes))
            var moments = Self.moments(leads, fps: CorpusRun.framesPerSecond)
            // The piano's hue two seconds on, to see how far a few notes move it.
            if id == "05", moments.count > 2 { moments.insert(moments[2] + 2, at: 3) }
            let total = governed.reduce(0, +)
            governLines.append(
                "- \(track.id): "
                    + zip(Self.governance, governed).map {
                        String(format: "%@ %.0f%%", $0, 100 * $1 / max(total, 1))
                    }.joined(separator: ", "))
            let draws = Self.environment["VISUALIZER_LEAD_FIGURES_ONLY"] == nil
            for (index, value) in [0, strength].enumerated() where draws {
                let (stills, hues) = try Self.stills(of: id, loaded, at: moments, strength: value)
                rows.append(stills)
                // The director alone over the stretch the render played.
                let seconds = Double(hues.count) / CorpusFull.framesPerSecond
                let alone = Array(runs[index].prefix(Int(seconds * CorpusRun.framesPerSecond)))
                let rendered = Self.figures(hues, seconds: seconds)
                let own = Self.figures(alone, seconds: seconds)
                renderLines.append(
                    String(
                        format: "- %@ at %.0f, first %.0f s: alone %.1f° %.1f/min, "
                            + "rendering %.1f° %.1f/min",
                        track.id, value, seconds, own.spread, own.changes, rendered.spread,
                        rendered.changes))
            }
            momentLines.append(
                "- \(track.id): "
                    + (rows.last ?? []).map {
                        $0.label.replacingOccurrences(of: "\(id) ", with: "")
                    }.joined(separator: "; "))
        }
        readme += ["", "Moments (time, the hue's lead there, the base hue in degrees after):"]
        readme += momentLines
        readme += [
            "",
            "The palettes shown at the default, weighted by their blend: how much of the "
                + "particles' color comes from the base hue:",
        ]
        readme += governLines
        readme += [
            "",
            "The base hue's figures over the stretch each render played, the director "
                + "alone against the render's own director:",
        ]
        readme += renderLines
        try (readme.joined(separator: "\n") + "\n").write(
            to: folder.appendingPathComponent("README.md", isDirectory: false), atomically: true,
            encoding: .utf8)
        guard !rows.isEmpty else { return }
        try StillImage.writePNG(
            try DropStills().sheet(
                rows, title: "the hue through the lead voice: each track before (0), then after"),
            to: folder.appendingPathComponent("sheet.png", isDirectory: false))
    }

    /// The stills of `loaded` at `moments`, in seconds, at a Lead voice of `strength`, and the
    /// render's director's base hue at each frame it played.
    static func stills(
        of id: String, _ loaded: CorpusRun.Loaded, at moments: [Double], strength: Double
    ) throws -> ([DropStills.Still], [Float]) {
        let fps = CorpusFull.framesPerSecond
        let render = try CorpusRender(
            particles: CorpusFull.particles, track: loaded.identity, seed: loaded.seed,
            map: loaded.cache.map)
        render.renderer.tuning[.leadVoice] = strength
        let frames = Set(moments.map { Int(($0 * fps).rounded()) })
        var made: [DropStills.Still] = []
        var hues: [Float] = []
        _ = try render.run(
            features: CorpusRender.heard(loaded.cache, framesPerSecond: fps),
            framesPerSecond: fps, last: frames.max()! + 1, draws: { frames.contains($0) },
            holds: { frames.contains($0) },
            onHeld: { _, seconds in
                let image = try StillImage.image(
                    render.pixels(), width: CorpusRender.width, height: CorpusRender.height)
                let director = render.renderer.director
                let hue = render.renderer.direction.map { $0.baseHue * 360 } ?? 0
                let label =
                    "\(id) \(ContactSheet.clock(seconds)) "
                    + "\(director.leadVoice.lead(of: .hue)?.label ?? "none")"
                    + String(format: " hue %.0f°", hue) + (strength == 0 ? " (before)" : "")
                made.append(
                    DropStills.Still(
                        label: label,
                        image: try StillImage.scaled(image, longEdge: DropStills.edge)))
            },
            onStep: { _, _ in
                if let direction = render.renderer.direction { hues.append(direction.baseHue) }
            })
        return (made, hues)
    }
}
