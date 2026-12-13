import Foundation
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// The focus figure over whole corpus tracks (99u2 slice 1, ADR 0271), opt-in:
/// `VISUALIZER_FOCUS=<folder> ./scripts/test --filter FocusRun`. Each track plays at 2 million
/// particles, stepped every frame and drawn four times a second, each drawn frame's light grid
/// giving the corpus's figure and the renderer's last count of the drawn light the live one. In the folder: each
/// track's figures a drawn frame (`<id>.tsv`), the stills of its lowest and highest Gini after
/// the opening, and `summary.md` with the mean, the share in the band and at each end, and the
/// longest stretches out of the band with their looks, and the spread and large changes of the
/// picture's dominant hue against the render's base hue at the same frames.
/// `VISUALIZER_FOCUS_HOLD=<strength>` sets the Focus hold (slice 5);
/// `VISUALIZER_FOCUS_STILLS=05@10,02@178` also keeps the drawn frame nearest each named track's
/// second, as `<id>-<seconds>s.png`, its figure in the summary.
@Suite(.largeStack) struct FocusRun {
    static let environment = ProcessInfo.processInfo.environment
    /// The tracks the brief named, by id prefix: C U Soon, Breathe, Wormhole.
    static let tracks = ["05", "02", "30"]
    /// A frame drawn this many frames apart.
    static let drawEvery = 15
    /// The opening skipped while the flock and the drivers settle.
    static let settle = 10.0

    struct Sample {
        var seconds: Double
        var corpus: FocusFigure?
        var live: FocusFigure?
        var look: String
        /// The drawn frame's dominant hue and the render's base hue, 0 to 1.
        var picture: Float?
        var base: Float?
    }

    /// The dominant hue of a reduced frame, RGBA floats, 0 to 1: the pixels' hues averaged
    /// around the wheel, each weighted by its chroma, so gray and dark pixels count for
    /// nothing; nil for a frame with no color.
    static func pictureHue(_ image: [Float]) -> Float? {
        var (x, y, weight): (Float, Float, Float) = (0, 0, 0)
        for start in stride(from: 0, to: image.count - 3, by: 4) {
            let color = SIMD3(image[start], image[start + 1], image[start + 2])
            let chroma = color.max() - color.min()
            guard chroma > 1e-4 else { continue }
            let angle = 2 * Float.pi * ColorShaderTests.hue(color)
            x += chroma * cos(angle)
            y += chroma * sin(angle)
            weight += chroma
        }
        guard weight > 1e-3 else { return nil }
        let hue = atan2(y, x) / (2 * .pi)
        return hue - hue.rounded(.down)
    }

    /// The hue's figures over `samples`, by `LeadStills.figures`, read by `hue`, and the
    /// seconds the samples span.
    static func hueLine(_ samples: [Sample], _ hue: (Sample) -> Float?) -> String {
        let hues = samples.compactMap(hue)
        let seconds = (samples.last?.seconds ?? 0) - (samples.first?.seconds ?? 0)
        let figures = LeadStills.figures(hues, seconds: max(seconds, 1))
        return String(
            format: "spread %.1f°, %.1f changes of over 30° a minute, %d frames",
            figures.spread, figures.changes, hues.count)
    }

    /// The stills asked for: each track's id prefix and the seconds into it.
    static var stills: [(id: String, seconds: Double)] {
        (environment["VISUALIZER_FOCUS_STILLS"] ?? "").split(separator: ",").compactMap {
            let parts = $0.split(separator: "@")
            guard parts.count == 2, let seconds = Double(parts[1]) else { return nil }
            return (String(parts[0]), seconds)
        }
    }

    /// Which side of the band `gini` is on: -1 under, 0 in, 1 over.
    static func side(_ gini: Float) -> Int {
        gini < FocusFigure.band.lowerBound ? -1 : gini > FocusFigure.band.upperBound ? 1 : 0
    }

    /// The figures' summary over `samples`, read by `figure`.
    static func summary(_ samples: [Sample], _ figure: (Sample) -> FocusFigure?) -> String {
        let read = samples.compactMap(figure)
        let n = Float(max(read.count, 1))
        let mean = { (value: (FocusFigure) -> Float) in read.map(value).reduce(0, +) / n }
        let sides = read.map { side($0.gini) }
        func share(_ side: Int) -> Float { Float(sides.filter { $0 == side }.count) / n }
        return String(
            format: "Gini %.3f, in band %.0f%%, under %.0f%%, over %.0f%%; dark %.3f, "
                + "compact %.3f; %d frames, %d black",
            mean(\.gini), 100 * share(0), 100 * share(-1), 100 * share(1), mean(\.dark),
            mean(\.compact), read.count, samples.count - read.count)
    }

    /// The longest stretches of `samples` out of the band by the corpus's figure, longest
    /// first, up to `count`.
    static func worst(_ samples: [Sample], count: Int) -> [String] {
        var stretches: [(start: Int, end: Int, side: Int)] = []
        var start = 0
        for index in 1...samples.count {
            let side = { (i: Int) in samples[i].corpus.map { Self.side($0.gini) } ?? 0 }
            if index == samples.count || side(index) != side(start) {
                if side(start) != 0 { stretches.append((start, index - 1, side(start))) }
                start = index
            }
        }
        return stretches.sorted { $0.end - $0.start > $1.end - $1.start }.prefix(count).map {
            let part = samples[$0.start...$0.end]
            let ginis = part.compactMap(\.corpus?.gini)
            var looks: [String] = []
            for sample in part where looks.last != sample.look { looks.append(sample.look) }
            return String(
                format: "%@ to %@, %.1f s %@ the band, Gini %.2f to %.2f; looks %@",
                ContactSheet.clock(part.first!.seconds), ContactSheet.clock(part.last!.seconds),
                part.last!.seconds - part.first!.seconds + Double(drawEvery) / 60,
                $0.side < 0 ? "under" : "over", ginis.min() ?? 0, ginis.max() ?? 0,
                looks.joined(separator: ", "))
        }
    }

    @Test func measureTheFocus() throws {
        guard let out = Self.environment["VISUALIZER_FOCUS"] else { return }
        let folder = URL(fileURLWithPath: out, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let manifest = try CorpusManifest.load()
        let hash = try FeatureCache.sourceHash()
        let fps = CorpusFull.framesPerSecond
        let strength = Self.environment["VISUALIZER_FOCUS_HOLD"].flatMap(Double.init)
        var readme = [
            "# The focus figure over three tracks", "",
            "2 million particles at \(Int(fps)) fps, a frame drawn every \(Self.drawEvery), the "
                + "first \(Int(Self.settle)) s skipped. Band \(FocusFigure.band) on the Gini "
                + "index. Corpus: the drawn frame's light grid; live: the renderer's last count "
                + "of the drawn light, read at the same frames. Focus hold "
                + "\(strength ?? TuningValues()[.focusHold]).", "",
        ]
        for id in Self.tracks {
            let track = try #require(manifest.tracks.first { $0.id.hasPrefix(id) })
            let loaded = try CorpusRenderTests.load(track, hash: hash)
            let render = try CorpusRender(
                particles: CorpusFull.particles, track: loaded.identity, seed: loaded.seed,
                map: loaded.cache.map)
            if let strength { render.renderer.tuning[.focusHold] = strength }
            let wanted = Self.stills.filter { track.id.hasPrefix($0.id) }.map(\.seconds)
            var kept: [String] = []
            var samples: [Sample] = []
            var live: [Int: FocusFigure] = [:]
            var looks: [Int: String] = [:]
            var bases: [Int: Float] = [:]
            var lowest: (gini: Float, seconds: Double, image: [Float])?
            var highest: (gini: Float, seconds: Double, image: [Float])?
            _ = try render.run(
                features: CorpusRender.heard(loaded.cache, framesPerSecond: fps),
                framesPerSecond: fps, draws: { $0 % Self.drawEvery == 0 }, imageEvery: 1,
                onGrid: { grid in
                    let half = Double(Self.drawEvery) / fps / 2
                    if let image = grid.image,
                        let at = wanted.first(where: { abs($0 - grid.seconds) < half })
                    {
                        let file = "\(track.id)-\(Int(at))s.png"
                        try StillImage.writePNG(
                            try StillImage.image(
                                image, width: PictureDescriptors.width,
                                height: PictureDescriptors.height),
                            to: folder.appendingPathComponent(file, isDirectory: false))
                        kept.append(
                            String(
                                format: "- still at %@: corpus Gini %@, live %@: %@",
                                ContactSheet.clock(grid.seconds),
                                grid.grid.focusFigure.map { String(format: "%.3f", $0.gini) }
                                    ?? "-",
                                render.renderer.focus.map { String(format: "%.3f", $0.gini) }
                                    ?? "-", file))
                    }
                    guard grid.seconds >= Self.settle else { return }
                    let figure = grid.grid.focusFigure
                    samples.append(
                        Sample(
                            seconds: grid.seconds, corpus: figure,
                            live: live.removeValue(forKey: grid.frame),
                            look: looks.removeValue(forKey: grid.frame) ?? "-",
                            picture: grid.image.flatMap(Self.pictureHue),
                            base: bases.removeValue(forKey: grid.frame)))
                    guard let figure, let image = grid.image else { return }
                    if figure.gini < lowest?.gini ?? .infinity {
                        lowest = (figure.gini, grid.seconds, image)
                    }
                    if figure.gini > highest?.gini ?? -.infinity {
                        highest = (figure.gini, grid.seconds, image)
                    }
                },
                onStep: { frame, _ in
                    guard frame % Self.drawEvery == 0 else { return }
                    live[frame] = render.renderer.focus
                    if let direction = render.renderer.direction {
                        bases[frame] = direction.baseHue
                        looks[frame] = TimelineRecorder.label(
                            render.renderer.director.trace(direction))
                    }
                })
            var rows = [
                "seconds\tgini\tdark\tcompact\tlive gini\tlive dark\tlive compact\tlook\tpicture hue\tbase hue"
            ]
            func cells(_ figure: FocusFigure?) -> String {
                figure.map { String(format: "%.3f\t%.3f\t%.3f", $0.gini, $0.dark, $0.compact) }
                    ?? "-\t-\t-"
            }
            func degrees(_ hue: Float?) -> String {
                hue.map { String(format: "%.0f", $0 * 360) } ?? "-"
            }
            for sample in samples {
                rows.append(
                    String(format: "%.2f\t", sample.seconds) + cells(sample.corpus) + "\t"
                        + cells(sample.live) + "\t" + sample.look + "\t" + degrees(sample.picture)
                        + "\t" + degrees(sample.base))
            }
            try (rows.joined(separator: "\n") + "\n").write(
                to: folder.appendingPathComponent("\(track.id).tsv", isDirectory: false),
                atomically: true, encoding: .utf8)
            let pairs = samples.compactMap { sample in
                sample.corpus.flatMap { c in sample.live.map { (Double(c.gini), Double($0.gini)) } }
            }
            readme += [
                "## \(track.id)", "",
                "- corpus: " + Self.summary(samples, \.corpus),
                "- live: " + Self.summary(samples, \.live),
                String(
                    format: "- live against corpus Gini: r %.2f over %d frames",
                    Scorecard.correlation(pairs.map(\.0), pairs.map(\.1)), pairs.count),
                "- the picture's dominant hue: " + Self.hueLine(samples, \.picture),
                "- the render's base hue at the same frames: " + Self.hueLine(samples, \.base),
                "- longest stretches out of the band (corpus):",
            ]
            readme += Self.worst(samples, count: 3).map { "  - " + $0 }
            for (name, still) in [("lowest", lowest), ("highest", highest)] {
                guard let still else { continue }
                let file = "\(track.id)-\(name).png"
                try StillImage.writePNG(
                    try StillImage.image(
                        still.image, width: PictureDescriptors.width,
                        height: PictureDescriptors.height),
                    to: folder.appendingPathComponent(file, isDirectory: false))
                let look = samples.first { $0.seconds == still.seconds }?.look ?? "-"
                readme.append(
                    String(
                        format: "- %@ Gini %.3f at %@ (%@): %@", name, still.gini,
                        ContactSheet.clock(still.seconds), look, file))
            }
            readme += kept
            readme.append("")
        }
        try (readme.joined(separator: "\n") + "\n").write(
            to: folder.appendingPathComponent("summary.md", isDirectory: false), atomically: true,
            encoding: .utf8)
    }
}
