import CoreGraphics
import Foundation

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// The sheets depth of a corpus run (ADR 0273): the flock stepped over the whole track at a
/// reduced count that keeps the composition, drawn only around the moments the timeline flags,
/// for a contact sheet with each still beside it, the critics' stills and each moment's strip.
/// Results in `<id>/sheets/` under the results folder.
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
    }

    /// One planned still: its moment, its time, and its strip's frames.
    struct Planned {
        var moment: FlaggedMoment
        var seconds: Double
        var spaced: [Int]
        var consecutive: [Int]
        var drawn: ClosedRange<Int>
        var still: Int { spaced[0] }
    }

    /// The stills of `moments`; moments whose stills fall on one frame share it, their labels
    /// joined.
    static func plan(_ moments: [FlaggedMoment], trackSeconds: Double, framesPerSecond: Double)
        -> [Planned]
    {
        var planned: [Planned] = []
        for moment in moments {
            let seconds = StripPlan.stillSeconds(moment, trackSeconds: trackSeconds)
            let still = Planned(
                moment: moment, seconds: seconds,
                spaced: StripPlan.spaced(from: seconds, framesPerSecond: framesPerSecond),
                consecutive: StripPlan.consecutive(from: seconds, framesPerSecond: framesPerSecond),
                drawn: StripPlan.drawn(from: seconds, framesPerSecond: framesPerSecond))
            if let same = planned.firstIndex(where: { $0.still == still.still }) {
                planned[same].moment.label += "; \(moment.kind.rawValue) \(moment.label)"
            } else {
                planned.append(still)
            }
        }
        return planned
    }

    /// The sheets of `loaded`, flagged at `moments`, written under `folder`.
    static func run(
        _ loaded: CorpusRun.Loaded, moments: [FlaggedMoment], title: String, folder: URL,
        particles: Int = particles, framesPerSecond: Double = framesPerSecond,
        width: Int = CorpusRender.width, height: Int = CorpusRender.height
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
        let planned = plan(moments, trackSeconds: trackSeconds, framesPerSecond: framesPerSecond)
        var drawn = IndexSet()
        var held = Set<Int>()
        for still in planned {
            drawn.insert(integersIn: still.drawn)
            held.formUnion(still.spaced + still.consecutive)
        }
        let render = try CorpusRender(
            particles: particles, track: loaded.identity, seed: loaded.seed, map: loaded.cache.map,
            width: width, height: height,
            memoryLog: folder.appendingPathComponent("memory.tsv", isDirectory: false))
        var grids: [Int: LightGrid] = [:]
        var thumbs: [Int: CGImage] = [:]
        var stills: [Int: CGImage] = [:]
        var descriptors: [Int: PictureDescriptors] = [:]
        var drawnLooks: [Int: String] = [:]
        let stillFrames = Set(planned.map(\.still))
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
                descriptors[frame] = PictureDescriptors(
                    pixels: try render.reducedImage(), width: PictureDescriptors.width,
                    height: PictureDescriptors.height)
            })
        var sheet: [ContactSheet.Still] = []
        var index = "file\tseconds\tmoment\tkind\tlabel\tdrawn\tlook\tsection\tleads\n"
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
            shown.look = "drawn " + (drawnLooks[still.still] ?? "-")
            sheet.append(
                ContactSheet.Still(
                    moment: shown, seconds: still.seconds,
                    image: try StillImage.scaled(image, longEdge: ContactSheet.thumbWidth)))
            index +=
                String(format: "%@.png\t%.3f\t%.3f\t", name, still.seconds, still.moment.seconds)
                + [
                    still.moment.kind.rawValue, still.moment.label,
                    drawnLooks[still.still] ?? "-", still.moment.look,
                    still.moment.section, still.moment.leads,
                ].joined(separator: "\t") + "\n"
            try writeStrip(
                still, name: name, thumbs: thumbs, grids: grids, title: title,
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
        let atStills = planned.compactMap { grids[$0.still] }
        let n = Double(max(atStills.count, 1))
        var row: Scorecard.Row = [
            Scorecard.sheetsPrefix + Scorecard.Figure.lit.rawValue:
                atStills.reduce(0) { $0 + Double($1.lit) } / n,
            Scorecard.sheetsPrefix + Scorecard.Figure.white.rawValue:
                atStills.reduce(0) { $0 + Double($1.white) } / n,
            Scorecard.sheetsPrefix + Scorecard.Figure.focus.rawValue:
                atStills.reduce(0) { $0 + Double($1.focus) } / n,
        ]
        let mean = PictureDescriptors.mean(planned.compactMap { descriptors[$0.still] })
        if let mean { row.merge(Scorecard.row(mean, prefix: Scorecard.sheetsPrefix)) { $1 } }
        return Result(
            row: row, descriptors: mean, stills: planned.count, seconds: result.seconds,
            renderSeconds: Date().timeIntervalSince(started))
    }

    /// The strip of `still`: its frames' thumbnails and m(t) over the frames drawn for it.
    static func writeStrip(
        _ still: Planned, name: String, thumbs: [Int: CGImage], grids: [Int: LightGrid],
        title: String, framesPerSecond: Double, folder: URL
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
            spacedSeconds: still.spaced.map { Double($0) / framesPerSecond },
            consecutiveSeconds: still.consecutive.map { Double($0) / framesPerSecond },
            title: "\(title)  \(ContactSheet.clock(still.seconds))  \(still.moment.kind.rawValue): "
                + "\(still.moment.label)  ·  \(still.moment.look)  ·  \(still.moment.section)")
        try StillImage.writePNG(
            strip, to: folder.appendingPathComponent("strips/\(name).png", isDirectory: false))
    }
}
