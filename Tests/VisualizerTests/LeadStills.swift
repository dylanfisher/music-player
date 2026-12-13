import CoreGraphics
import Foundation
import ImageIO
import TestSupport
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
/// `VISUALIZER_LEAD_FIGURES_ONLY=1`, the figures alone, drawing nothing. The figures also give
/// who leads each channel at the default and for what share of the track, and the cast.
///
/// With `VISUALIZER_LEAD_SWING=before` or `after`, C U Soon alone: the start and end of the two
/// stretches of `swingStretch` seconds where the piano leads the hue and holds it closest
/// (`pianoHolds`), drawn at the
/// default in one row, with the picture's dominant hue sampled four times a second through each
/// stretch. Run once on the code before a change of the renderer's swing and once after; the
/// second run puts both rows on the sheet.
@Suite(.largeStack) struct LeadStills {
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
    /// The stretch of the piano's hue the swing's stills take, in seconds.
    static let swingStretch = 20.0

    /// How far a palette's colors come from the base hue, by `Palette.hueUse`.
    static func governed(_ palette: Palette) -> Int { palette.hueUse.rawValue }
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
        var channelLines: [String] = []
        var swingLines: [String] = []
        let swing = Self.environment["VISUALIZER_LEAD_SWING"]
        for id in swing == nil ? Self.tracks : ["05"] {
            let track = try #require(manifest.tracks.first { $0.id.hasPrefix(id) })
            let loaded = try CorpusRenderTests.load(track, hash: hash)
            let cache = loaded.cache
            var figures: [Figures] = []
            var leads: [String] = []
            var runs: [[Float]] = []
            var governed = [Double](repeating: 0, count: 3)
            var channelLeads = [[String: Int]](
                repeating: [:], count: LeadVoice.Channel.allCases.count)
            var cast = "-"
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
                        for channel in LeadVoice.Channel.allCases {
                            let lead = trace.leads.lead(of: channel)?.label ?? "none"
                            channelLeads[channel.rawValue][lead, default: 0] += 1
                        }
                        cast = trace.cast?.description ?? "-"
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
            channelLines.append("- \(track.id), cast \(cast):")
            for channel in LeadVoice.Channel.allCases {
                let counts = channelLeads[channel.rawValue]
                let total = Double(max(counts.values.reduce(0, +), 1))
                channelLines.append(
                    "  - \(channel.label): "
                        + counts.sorted { $0.value > $1.value }.map {
                            String(format: "%@ %.0f%%", $0.key, 100 * Double($0.value) / total)
                        }.joined(separator: ", "))
            }
            if let swing {
                swingLines += try Self.swingStills(
                    loaded, leads: leads, hues: runs[1], phase: swing, strength: strength,
                    folder: folder)
                continue
            }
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
        readme += ["", "Who leads each channel at the default, a share of the track:"]
        readme += channelLines
        if swing != nil {
            readme += ["", "The renderer's hue swing over the piano's stretches:"]
            for phase in ["before", "after"] {
                let file = folder.appendingPathComponent("swing-\(phase).md", isDirectory: false)
                if phase == swing {
                    readme += swingLines
                    try (swingLines.joined(separator: "\n") + "\n").write(
                        to: file, atomically: true, encoding: .utf8)
                } else if let kept = try? String(contentsOf: file, encoding: .utf8) {
                    readme += kept.split(separator: "\n").map(String.init)
                }
            }
        }
        readme += [
            "",
            "The base hue's figures over the stretch each render played, the director "
                + "alone against the render's own director:",
        ]
        readme += renderLines
        try (readme.joined(separator: "\n") + "\n").write(
            to: folder.appendingPathComponent("README.md", isDirectory: false), atomically: true,
            encoding: .utf8)
        if swing != nil {
            let swingRows = try ["before", "after"].map { try Self.swingRow($0, in: folder) }
                .filter { !$0.isEmpty }
            try StillImage.writePNG(
                try DropStills().sheet(
                    swingRows,
                    title: "the hue swing on C U Soon's piano: before (unscaled), then after"),
                to: folder.appendingPathComponent("sheet.png", isDirectory: false))
            return
        }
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

    /// The two stretches of `swingStretch` seconds after the opening, a second's step apart,
    /// whose hue `leads` give to the piano throughout and whose base hue, `hues`, strays least
    /// from its mean, the most it strays first; one a frame at `fps`, in time order, in
    /// seconds, with how far each strays at most, in turns. The piano's hue moves with its
    /// notes, so these are where it holds one hue.
    static func pianoHolds(_ leads: [String], hues: [Float], fps: Double) -> [(
        stretch: ClosedRange<Double>, strays: Float
    )] {
        let length = Int(swingStretch * fps)
        let piano = LeadVoice.Driver.piano.label
        var windows: [(stretch: ClosedRange<Double>, strays: Float)] = []
        for start in stride(from: Int(settle * fps), to: hues.count - length, by: Int(fps)) {
            let range = start..<(start + length)
            guard leads[range].allSatisfy({ $0 == piano }) else { continue }
            let mean = meanHue(hues[range])
            let strays = hues[range].map { abs(KeyHue.wrapped($0 - mean)) }.max() ?? 0
            windows.append((Double(start) / fps...Double(start + length) / fps, strays))
        }
        var chosen: [(stretch: ClosedRange<Double>, strays: Float)] = []
        for window in windows.sorted(by: { $0.strays < $1.strays }) where chosen.count < 2 {
            if chosen.allSatisfy({ !$0.stretch.overlaps(window.stretch) }) { chosen.append(window) }
        }
        return chosen.sorted { $0.stretch.lowerBound < $1.stretch.lowerBound }
    }

    /// The mean of `hues` around the wheel, 0 to 1.
    static func meanHue(_ hues: ArraySlice<Float>) -> Float {
        let x = hues.reduce(0) { $0 + cos(2 * .pi * $1) }
        let y = hues.reduce(0) { $0 + sin(2 * .pi * $1) }
        let mean = atan2(y, x) / (2 * .pi)
        return mean - mean.rounded(.down)
    }

    /// The swing's stills of `loaded` at a Lead voice of `strength`: the start and end of each
    /// of `pianoHolds`, from the director alone's `leads` and `hues`, each written full size as
    /// `swing-<phase>-<n>.png` with its label in `swing-<phase>.tsv`, and the picture's
    /// dominant hue and the render's base hue sampled four times a second through each
    /// stretch. Returns the README's lines.
    static func swingStills(
        _ loaded: CorpusRun.Loaded, leads: [String], hues: [Float], phase: String,
        strength: Double, folder: URL
    ) throws -> [String] {
        let fps = CorpusFull.framesPerSecond
        let holds = pianoHolds(leads, hues: hues, fps: CorpusRun.framesPerSecond)
        let stretches = holds.map(\.stretch)
        guard !stretches.isEmpty else { return ["- \(phase): no stretch found"] }
        let held = stretches.flatMap {
            [Int(($0.lowerBound * fps).rounded()), Int(($0.upperBound * fps).rounded())]
        }
        let sampled = Set(
            stretches.flatMap { stretch in
                stride(
                    from: Int((stretch.lowerBound * fps).rounded()),
                    through: Int((stretch.upperBound * fps).rounded()), by: FocusRun.drawEvery)
            })
        let render = try CorpusRender(
            particles: CorpusFull.particles, track: loaded.identity, seed: loaded.seed,
            map: loaded.cache.map)
        render.renderer.tuning[.leadVoice] = strength
        var baseHues: [Int: Float] = [:]
        var pictureHues: [Int: Float] = [:]
        var labels: [String] = []
        _ = try render.run(
            features: CorpusRender.heard(loaded.cache, framesPerSecond: fps),
            framesPerSecond: fps, last: held.max()! + 1,
            draws: { held.contains($0) || sampled.contains($0) },
            holds: { held.contains($0) }, imageEvery: 1,
            onGrid: { grid in
                if let image = grid.image, let hue = FocusRun.pictureHue(image) {
                    pictureHues[grid.frame] = hue
                }
            },
            onHeld: { _, seconds in
                let image = try StillImage.image(
                    render.pixels(), width: CorpusRender.width, height: CorpusRender.height)
                let director = render.renderer.director
                let lead = director.leadVoice.lead(of: .hue)?.label ?? "none"
                let hue = render.renderer.direction.map { $0.baseHue * 360 } ?? 0
                try StillImage.writePNG(
                    image,
                    to: folder.appendingPathComponent(
                        "swing-\(phase)-\(labels.count).png", isDirectory: false))
                labels.append(
                    "05 \(ContactSheet.clock(seconds)) \(lead)"
                        + String(format: " hue %.0f° free %.2f", hue, director.hueLead.free)
                        + " (\(phase))")
            },
            onStep: { frame, _ in
                if sampled.contains(frame), let direction = render.renderer.direction {
                    baseHues[frame] = direction.baseHue
                }
            })
        // A held frame's picture hue comes from its own grid, which arrives after its hold.
        for (index, frame) in held.enumerated() where index < labels.count {
            if let hue = pictureHues[frame] {
                labels[index] += String(format: ", picture %.0f°", hue * 360)
            }
        }
        try (labels.joined(separator: "\n") + "\n").write(
            to: folder.appendingPathComponent("swing-\(phase).tsv", isDirectory: false),
            atomically: true, encoding: .utf8)
        var lines = ["- \(phase): " + labels.joined(separator: "; ")]
        for (stretch, strays) in holds {
            let frames = sampled.filter { stretch.contains(Double($0) / fps) }.sorted()
            let seconds = stretch.upperBound - stretch.lowerBound
            let picture = frames.compactMap { pictureHues[$0] }
            let base = frames.compactMap { baseHues[$0] }
            let (shown, own) = (figures(picture, seconds: seconds), figures(base, seconds: seconds))
            func moved(_ hues: [Float]) -> Float {
                360 * KeyHue.wrapped((hues.last ?? 0) - (hues.first ?? 0))
            }
            lines.append(
                String(
                    format: "  - %@ to %@ (%@; alone, the base hue strays %.0f° at most): "
                        + "the picture's dominant hue %.1f° spread, "
                        + "%.1f changes/min, first to last %+.0f°; the base hue %.1f°, %.1f/min, "
                        + "first to last %+.0f°",
                    ContactSheet.clock(stretch.lowerBound), ContactSheet.clock(stretch.upperBound),
                    phase, strays * 360, shown.spread, shown.changes, moved(picture), own.spread,
                    own.changes,
                    moved(base)))
        }
        return lines
    }

    /// The swing's stills a run of `phase` wrote in `folder`, none if it hasn't run.
    static func swingRow(_ phase: String, in folder: URL) throws -> [DropStills.Still] {
        let tsv = folder.appendingPathComponent("swing-\(phase).tsv", isDirectory: false)
        guard let text = try? String(contentsOf: tsv, encoding: .utf8) else { return [] }
        return try text.split(separator: "\n").enumerated().map { index, label in
            let url = folder.appendingPathComponent("swing-\(phase)-\(index).png")
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
            else { throw CorpusError.badImage("\(url.path) unreadable") }
            return DropStills.Still(
                label: String(label),
                image: try StillImage.scaled(image, longEdge: DropStills.edge))
        }
    }
}
