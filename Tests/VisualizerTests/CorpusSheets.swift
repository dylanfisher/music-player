import CoreGraphics
import Foundation

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// The sheets depth of a corpus run (ADR 0273): the flock stepped over the whole track at a
/// reduced count that keeps the composition, drawn only around the moments flagged, for a
/// contact sheet with each still beside it, the critics' stills and each moment's strip. The
/// looks and shapes are the render's own director's, whose looks part from a timeline run's (it
/// hears the GPU's counts), unless a before run's moments are given. Results in `<id>/sheets/`
/// under the results folder.
enum CorpusSheets {
    /// The count the sheets draw at: a quarter of the full run's, the same composition.
    static let particles = 500_000
    static let framesPerSecond = 60.0

    struct Result {
        var row: Scorecard.Row
        var descriptors: PictureDescriptors?
        var stills: Int
        var seconds: Double
        var renderSeconds: Double
        /// The moments drawn, for `moments.tsv`: a later run given them draws the same times.
        var moments: [FlaggedMoment]
    }

    /// Where a run's look and shape moments come from.
    enum Looks {
        /// The render's own director: each look it starts is drawn once it has held to its
        /// still, so a still's label is the look drawn. The given moments' looks and shapes are
        /// dropped; their bursts, stretches and windows are drawn as given.
        case own
        /// The moments as given, a before run's, so an after run draws the same times; a look
        /// still's label is the look this render drew there.
        case given
    }

    /// One planned still: its moment, its time, and its strip's frames.
    struct Planned {
        var moment: FlaggedMoment
        var seconds: Double
        var spaced: [Int]
        var consecutive: [Int]
        var drawn: ClosedRange<Int>
        var still: Int { spaced[0] }

        init(_ moment: FlaggedMoment, trackSeconds: Double, framesPerSecond: Double) {
            self.init(
                moment, seconds: StripPlan.stillSeconds(moment, trackSeconds: trackSeconds),
                framesPerSecond: framesPerSecond)
        }

        /// The still of `moment` at `seconds`, not the delay its kind gives.
        init(_ moment: FlaggedMoment, seconds: Double, framesPerSecond: Double) {
            self.moment = moment
            self.seconds = seconds
            spaced = StripPlan.spaced(from: seconds, framesPerSecond: framesPerSecond)
            consecutive = StripPlan.consecutive(from: seconds, framesPerSecond: framesPerSecond)
            drawn = StripPlan.drawn(from: seconds, framesPerSecond: framesPerSecond)
        }
    }

    /// The stills of `moments`; moments whose stills fall on one frame share it, their labels
    /// joined.
    static func plan(_ moments: [FlaggedMoment], trackSeconds: Double, framesPerSecond: Double)
        -> [Planned]
    {
        var planned: [Planned] = []
        for moment in moments {
            let still = Planned(
                moment, trackSeconds: trackSeconds, framesPerSecond: framesPerSecond)
            if let same = planned.firstIndex(where: { $0.still == still.still }) {
                planned[same].moment.label += "; \(moment.kind.rawValue) \(moment.label)"
            } else {
                planned.append(still)
            }
        }
        return planned
    }

    /// The look a still's label names first, before any joined moment's.
    static func labelLook(_ label: String) -> String {
        String(label.prefix { $0 != ";" })
    }

    /// `moments` in time order, a look before the shape and burst of its frame.
    static func ordered(_ moments: [FlaggedMoment]) -> [FlaggedMoment] {
        let kinds = FlaggedMoment.Kind.allCases
        return moments.enumerated().sorted {
            ($0.element.seconds, kinds.firstIndex(of: $0.element.kind)!, $0.offset)
                < ($1.element.seconds, kinds.firstIndex(of: $1.element.kind)!, $1.offset)
        }.map(\.element)
    }

    /// The sheets of `loaded`, flagged at `moments`, its looks and shapes from `looks`,
    /// written under `folder`.
    static func run(
        _ loaded: CorpusRun.Loaded, moments given: [FlaggedMoment], looks: Looks, title: String,
        folder: URL, particles: Int = particles, framesPerSecond: Double = framesPerSecond,
        width: Int = CorpusRender.width, height: Int = CorpusRender.height,
        tuning: TuningValues = TuningValues()
    ) throws -> Result {
        let started = Date()
        let manager = FileManager.default
        if manager.fileExists(atPath: folder.path) { try manager.removeItem(at: folder) }
        for sub in ["stills", "critics", "strips"] {
            try manager.createDirectory(
                at: folder.appendingPathComponent(sub, isDirectory: true),
                withIntermediateDirectories: true)
        }
        let trackSeconds = Double(loaded.cache.features.count) / loaded.cache.framesPerSecond
        let fixed =
            looks == .own ? given.filter { $0.kind != .look && $0.kind != .shape } : given
        var drawn = IndexSet()
        var held = Set<Int>()
        var stillFrames = Set<Int>()
        func schedule(_ still: Planned) {
            drawn.insert(integersIn: still.drawn)
            held.formUnion(still.spaced + still.consecutive)
            stillFrames.insert(still.still)
        }
        let fixedPlan = plan(fixed, trackSeconds: trackSeconds, framesPerSecond: framesPerSecond)
        fixedPlan.forEach(schedule)
        let fixedStills = Set(fixedPlan.map(\.still))
        let render = try CorpusRender(
            particles: particles, track: loaded.identity, seed: loaded.seed, map: loaded.cache.map,
            width: width, height: height, tuning: tuning,
            memoryLog: folder.appendingPathComponent("memory.tsv", isDirectory: false))
        var grids: [Int: LightGrid] = [:]
        var thumbs: [Int: CGImage] = [:]
        var stills: [Int: CGImage] = [:]
        var descriptors: [Int: PictureDescriptors] = [:]
        var fog: [Int: Double] = [:]
        var drawnLooks: [Int: String] = [:]
        // The render's own looks still short of their stills, by the frame each started on,
        // and those that held to theirs.
        var waiting: [Int: Planned] = [:]
        var kept = Set<Int>()
        // The camera ten times a second and on every frame drawn, for `camera.tsv`.
        var cameraLog = "time\t" + TimelineRecorder.cameraHeader + "\n"
        let cameraEvery = max(Int(framesPerSecond / TimelineRecorder.seriesPerSecond), 1)
        let result = try render.run(
            features: CorpusRender.heard(loaded.cache, framesPerSecond: framesPerSecond),
            framesPerSecond: framesPerSecond, draws: { drawn.contains($0) },
            holds: { held.contains($0) },
            onGrid: { grids[$0.frame] = $0.grid },
            onHeld: { frame, _ in
                let image = try StillImage.image(
                    render.pixels(), width: render.target.width, height: render.target.height)
                thumbs[frame] = try StillImage.scaled(
                    image, longEdge: ContactSheet.stripThumbWidth)
                guard stillFrames.contains(frame) else { return }
                stills[frame] = image
                if let direction = render.renderer.direction {
                    drawnLooks[frame] = TimelineRecorder.label(
                        render.renderer.director.trace(direction))
                }
                let reduced = try render.reducedImage()
                descriptors[frame] = PictureDescriptors(
                    pixels: reduced, width: PictureDescriptors.width,
                    height: PictureDescriptors.height)
                fog[frame] = Fog.of(
                    pixels: reduced, width: PictureDescriptors.width,
                    height: PictureDescriptors.height)
            },
            onStep: { frame, look in
                if frame % cameraEvery == 0 || drawn.contains(frame),
                    let direction = render.renderer.direction
                {
                    cameraLog +=
                        String(format: "%.3f\t", Double(frame) / framesPerSecond)
                        + TimelineRecorder.cameraColumns(direction, camera: render.camera) + "\n"
                }
                guard looks == .own else { return }
                for (start, still) in waiting where still.still < frame {
                    kept.insert(start)
                    waiting[start] = nil
                }
                guard let look else { return }
                // A look another replaced at or before its still has none: the still would
                // show the other look.
                for still in waiting.values where !fixedStills.contains(still.still) {
                    stillFrames.remove(still.still)
                    stills[still.still] = nil
                }
                waiting.removeAll()
                let still = Planned(
                    FlaggedMoment(
                        seconds: Double(frame) / framesPerSecond, kind: .look, label: look,
                        look: look, section: "-", leads: "-"),
                    trackSeconds: trackSeconds, framesPerSecond: framesPerSecond)
                // Near the track's end a still is pulled back to frames already past.
                guard still.drawn.lowerBound > frame else { return }
                schedule(still)
                waiting[frame] = still
            })
        kept.formUnion(waiting.filter { stills[$0.value.still] != nil }.keys)
        var moments = given
        if looks == .own {
            // The render's own looks and shapes that kept a still, as a timeline names them.
            moments = ordered(
                fixed
                    + DirectorTimeline.moments(
                        result.recorder, map: loaded.cache.map, windows: []
                    ).filter {
                        ($0.kind == .look || $0.kind == .shape)
                            && kept.contains(
                                StripPlan.frame($0.seconds, framesPerSecond: framesPerSecond))
                    })
        }
        let planned = plan(moments, trackSeconds: trackSeconds, framesPerSecond: framesPerSecond)
        var sheet: [ContactSheet.Still] = []
        var index =
            "file\tseconds\tmoment\tkind\tlabel\tdrawn\tlook\tsection\tleads\tfog\tlit\tsharp\t"
            + "frame flicker\tcell blinks\n"
        var flickers: [(frame: Double, cells: Double)] = []
        for (number, still) in planned.enumerated() {
            guard let image = stills[still.still] else {
                throw CorpusError.badRender("no still at \(still.seconds) s")
            }
            let name = String(
                format: "%03d-%07.2fs-%@", number + 1, still.seconds, still.moment.kind.rawValue)
            try StillImage.writePNG(
                image, to: folder.appendingPathComponent("stills/\(name).png", isDirectory: false))
            try StillImage.writePNG(
                StillImage.scaled(image, longEdge: StillImage.criticEdge),
                to: folder.appendingPathComponent("critics/\(name).png", isDirectory: false))
            var shown = still.moment
            // A before run's look is relabelled with the look this render drew there.
            if looks == .given, shown.kind == .look, let look = drawnLooks[still.still] {
                shown.label = look + shown.label.dropFirst(labelLook(shown.label).count)
            }
            let label = shown.label
            shown.look = "drawn " + (drawnLooks[still.still] ?? "-")
            sheet.append(
                ContactSheet.Still(
                    moment: shown, seconds: still.seconds,
                    image: try StillImage.scaled(image, longEdge: ContactSheet.thumbWidth)))
            index +=
                String(format: "%@.png\t%.3f\t%.3f\t", name, still.seconds, still.moment.seconds)
                + [
                    still.moment.kind.rawValue, label, drawnLooks[still.still] ?? "-",
                    still.moment.look, still.moment.section, still.moment.leads,
                    fog[still.still].map { String(format: "%.3f", $0) } ?? "-",
                    grids[still.still].map { String(format: "%.3f", $0.lit) } ?? "-",
                    descriptors[still.still].map { String(format: "%.3f", $0.sharpness) } ?? "-",
                ].joined(separator: "\t")
            let flicker = flicker(still, grids: grids, framesPerSecond: framesPerSecond)
            flickers.append(flicker)
            index += String(format: "\t%.3f\t%.4f\n", flicker.frame, flicker.cells)
            try writeStrip(
                still, name: name, thumbs: thumbs, grids: grids, flicker: flicker, title: title,
                framesPerSecond: framesPerSecond, folder: folder)
        }
        for (page, image) in try ContactSheet.pages(sheet, title: title).enumerated() {
            try StillImage.writePNG(
                image,
                to: folder.appendingPathComponent("sheet-\(page + 1).png", isDirectory: false))
        }
        try index.write(
            to: folder.appendingPathComponent("stills.tsv", isDirectory: false), atomically: true,
            encoding: .utf8)
        try CauseLog.text(result.causes).write(
            to: folder.appendingPathComponent("render-causes.tsv", isDirectory: false),
            atomically: true, encoding: .utf8)
        try cameraLog.write(
            to: folder.appendingPathComponent("camera.tsv", isDirectory: false),
            atomically: true, encoding: .utf8)
        try result.recorder.rows.joined(separator: "\n").appending("\n").write(
            to: folder.appendingPathComponent("timeline.tsv", isDirectory: false),
            atomically: true, encoding: .utf8)
        try (result.log.joined(separator: "\n") + "\n").write(
            to: folder.appendingPathComponent("render-log.txt", isDirectory: false),
            atomically: true, encoding: .utf8)
        let atStills = planned.compactMap { grids[$0.still] }
        let n = Double(max(atStills.count, 1))
        var row: Scorecard.Row = [
            Scorecard.sheetsPrefix + Scorecard.Figure.lit.rawValue:
                atStills.reduce(0) { $0 + Double($1.lit) } / n,
            Scorecard.sheetsPrefix + Scorecard.Figure.white.rawValue:
                atStills.reduce(0) { $0 + Double($1.white) } / n,
            Scorecard.sheetsPrefix + Scorecard.Figure.lumaWhite.rawValue:
                atStills.reduce(0) { $0 + Double($1.lumaWhite) } / n,
            Scorecard.sheetsPrefix + Scorecard.Figure.focus.rawValue:
                atStills.reduce(0) { $0 + Double($1.focus) } / n,
        ]
        let ginis = atStills.compactMap { $0.focusFigure?.gini }
        if !ginis.isEmpty {
            row[Scorecard.sheetsPrefix + Scorecard.Figure.focusGini.rawValue] =
                Double(ginis.reduce(0, +)) / Double(ginis.count)
        }
        var empty = EmptyFrames(map: loaded.cache.map)
        for still in planned {
            if let grid = grids[still.still] { empty.add(lit: grid.lit, seconds: still.seconds) }
        }
        for (figure, value) in empty.figures {
            row[Scorecard.sheetsPrefix + figure.rawValue] = value
        }
        let fogs = planned.compactMap { fog[$0.still] }
        if !fogs.isEmpty {
            row[Scorecard.sheetsPrefix + Scorecard.Figure.fog.rawValue] =
                fogs.reduce(0, +) / Double(fogs.count)
        }
        if !flickers.isEmpty {
            let n = Double(flickers.count)
            row[Scorecard.sheetsPrefix + Scorecard.Figure.frameFlicker.rawValue] =
                flickers.reduce(0) { $0 + $1.frame } / n
            row[Scorecard.sheetsPrefix + Scorecard.Figure.cellBlinks.rawValue] =
                flickers.reduce(0) { $0 + $1.cells } / n
        }
        let mean = PictureDescriptors.mean(planned.compactMap { descriptors[$0.still] })
        if let mean { row.merge(Scorecard.row(mean, prefix: Scorecard.sheetsPrefix)) { $1 } }
        return Result(
            row: row, descriptors: mean, stills: planned.count, seconds: result.seconds,
            renderSeconds: Date().timeIntervalSince(started), moments: moments)
    }

    /// The two flickers (`LightFlicker`, ADR 0402) over the frames drawn for `still`.
    static func flicker(_ still: Planned, grids: [Int: LightGrid], framesPerSecond: Double)
        -> (frame: Double, cells: Double)
    {
        let drawn = still.drawn.compactMap { grids[$0] }
        return (
            LightFlicker.wholeFrame(drawn.map(\.mean), framesPerSecond: framesPerSecond),
            LightFlicker.cellBlinks(drawn, framesPerSecond: framesPerSecond)
        )
    }

    /// The strip of `still`: its frames' thumbnails and m(t) over the frames drawn for it, with
    /// its two flickers.
    static func writeStrip(
        _ still: Planned, name: String, thumbs: [Int: CGImage], grids: [Int: LightGrid],
        flicker: (frame: Double, cells: Double), title: String, framesPerSecond: Double,
        folder: URL
    ) throws {
        var motion: [(Double, Float)] = []
        for frame in still.drawn.dropFirst() {
            guard let now = grids[frame], let before = grids[frame - 1] else { continue }
            motion.append(
                (
                    Double(frame) / framesPerSecond,
                    now.change(from: before) * Float(framesPerSecond / 60)
                ))
        }
        func images(_ frames: [Int]) throws -> [CGImage] {
            try frames.map {
                guard let image = thumbs[$0] else { throw CorpusError.badRender("no frame \($0)") }
                return image
            }
        }
        let strip = try ContactSheet.strip(
            spaced: images(still.spaced), consecutive: images(still.consecutive), motion: motion,
            figures: String(
                format: "frame flicker %.2f, cell blinks %.3f/s", flicker.frame, flicker.cells),
            spacedSeconds: still.spaced.map { Double($0) / framesPerSecond },
            consecutiveSeconds: still.consecutive.map { Double($0) / framesPerSecond },
            title: "\(title)  \(ContactSheet.clock(still.seconds))  \(still.moment.kind.rawValue): "
                + "\(still.moment.label)  ·  \(still.moment.look)  ·  \(still.moment.section)")
        try StillImage.writePNG(
            strip, to: folder.appendingPathComponent("strips/\(name).png", isDirectory: false))
    }
}
