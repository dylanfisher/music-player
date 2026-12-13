import CoreGraphics
import Foundation
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// Stills of the drops' moves on corpus tracks (ADR 0249), opt-in:
/// `VISUALIZER_DROP_STILLS=<folder> VISUALIZER_DROP_MOVE=<move or drawn>
/// VISUALIZER_CORPUS_TRACKS=06,17 ./scripts/test --filter DropStills`. Each track at 2 million
/// particles from its start, every drop that takes over playing the move (or its own draw), a
/// still at the frame before the drop, its first frame, half a beat, a beat, two beats and a
/// bar on, and a bar after the move ends; one labelled sheet in the folder, `<move>-sheet.png`.
@Suite(.largeStack) struct DropStills {
    static let environment = ProcessInfo.processInfo.environment
    static let edge = 640

    /// The beats after the drop each still is taken at, past the first frame, and the move's
    /// own end, from which the last still is a bar on.
    static let beats: [Double] = [0.5, 1, 2, 4]
    static func ends(_ move: DropMove) -> Double {
        switch move {
        case .zoom: Double(MacroEvents.zoomBeats) + Double(DropMoves.zoomBeats)
        case .compress: Double(MacroEvents.compressBeats)
        case .shatter: Double(MacroEvents.shatterBeats)
        case .bands: Double(MacroEvents.bandsBeats)
        case .shockwave: Double(MacroEvents.shockwaveBeats)
        case .morph: 1
        case .cut: 0
        }
    }

    struct Still {
        var label: String
        var image: CGImage
    }

    @Test func renderTheDropsMoves() throws {
        guard let out = Self.environment["VISUALIZER_DROP_STILLS"] else { return }
        let name = Self.environment["VISUALIZER_DROP_MOVE"] ?? "drawn"
        let forced = DropMove(rawValue: name)
        let folder = URL(fileURLWithPath: out, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let manifest = try CorpusManifest.load()
        let tracks = try manifest.tracks(
            (Self.environment["VISUALIZER_CORPUS_TRACKS"]
                ?? "06-caspa-louder,17-josh-wink-higher-state").split(separator: ",")
                .map(String.init))
        let hash = try FeatureCache.sourceHash()
        var rows: [[Still]] = []
        for track in tracks {
            let loaded = try CorpusRenderTests.load(track, hash: hash)
            rows += try drops(of: String(track.id.prefix(2)), loaded, forced: forced)
        }
        try StillImage.writePNG(
            try sheet(rows, title: "drop moves: \(name)"),
            to: folder.appendingPathComponent("\(name)-sheet.png", isDirectory: false))
    }

    /// The stills of every drop with a move on one track.
    func drops(of id: String, _ loaded: CorpusRun.Loaded, forced: DropMove?) throws -> [[Still]] {
        let fps = CorpusFull.framesPerSecond
        let render = try CorpusRender(
            particles: CorpusFull.particles, track: loaded.identity, seed: loaded.seed,
            map: loaded.cache.map)
        render.renderer.director.dropMoves.forced = forced
        let planned = (render.renderer.director.plan?.events ?? []).filter(\.isDrop).map {
            Int($0.seconds * fps)
        }
        let window = Int(2 * fps)
        // Drops fired: their frame, move, and the frames of the stills still to take.
        var fired: [(frame: Int, move: DropMove, at: [Int: String])] = []
        var rows: [[Still]] = []
        var before: Still?
        var count = render.renderer.director.dropMoves.count
        let lastPlanned = (planned.max() ?? 0) + Int(16 * fps)
        func still(_ label: String) throws -> Still {
            let image = try StillImage.image(
                render.pixels(), width: CorpusRender.width, height: CorpusRender.height)
            return Still(label: label, image: try StillImage.scaled(image, longEdge: Self.edge))
        }
        func waiting(_ frame: Int) -> Bool { fired.contains { $0.at[frame] != nil } }
        _ = try render.run(
            features: CorpusRender.heard(loaded.cache, framesPerSecond: fps),
            framesPerSecond: fps, last: lastPlanned,
            draws: { frame in
                planned.contains { abs($0 - frame) <= window } || waiting(frame)
                    || fired.contains { frame > $0.frame && frame <= $0.at.keys.max()! }
            },
            holds: { frame in planned.contains { abs($0 - frame) <= window } || waiting(frame) },
            onHeld: { frame, seconds in
                let clock = ContactSheet.clock(seconds)
                let director = render.renderer.director
                if director.dropMoves.count != count, let move = director.dropMoves.last {
                    count = director.dropMoves.count
                    let beat = Double(director.clock.beatSeconds)
                    var at: [Int: String] = [:]
                    for beats in Self.beats {
                        at[frame + Int((beats * beat * fps).rounded())] = "+\(beats)b"
                    }
                    at[frame + Int(((Self.ends(move) + 4) * beat * fps).rounded())] =
                        "end+1bar"
                    rows.append(
                        [before, try still("\(id) \(clock) \(move.rawValue) drop")].compactMap {
                            $0
                        })
                    fired.append((frame, move, at))
                    return
                }
                for (index, drop) in fired.enumerated() {
                    guard let label = drop.at[frame] else { continue }
                    let row = rows.count - fired.count + index
                    rows[row].append(try still("\(id) \(clock) \(drop.move.rawValue) \(label)"))
                }
                if !fired.contains(where: { frame - $0.frame <= window }) {
                    before = try still("\(id) \(clock) before")
                }
            },
            onStep: { _, _ in
                // The renderer makes its director again on its first directed frame.
                render.renderer.director.dropMoves.forced = forced
            })
        return rows
    }

    /// Stills of a drop's build and stop (99v-a), opt-in:
    /// `VISUALIZER_BUILD_STILLS=<folder> VISUALIZER_BUILD_DROPS=06@54.9,17@79.1
    /// ./scripts/test --filter DropStills`, each drop by its track's id and its hit's second
    /// within a bar. For each, two rows, the lead-in shown and not (`DropLeadIn.shown`): the bar
    /// before its build, the build's middle and last bar, the stop's middle, and the hit half a
    /// beat and two beats on. One labelled sheet, `sheet.png`, in the folder.
    @Test func renderBuildsAndStops() throws {
        guard let out = Self.environment["VISUALIZER_BUILD_STILLS"] else { return }
        let folder = URL(fileURLWithPath: out, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let wanted = (Self.environment["VISUALIZER_BUILD_DROPS"] ?? "").split(separator: ",").map {
            let parts = $0.split(separator: "@")
            return (id: String(parts[0]), seconds: Double(parts[1])!)
        }
        let manifest = try CorpusManifest.load()
        let hash = try FeatureCache.sourceHash()
        var rows: [[Still]] = []
        for (id, seconds) in wanted {
            let track = try #require(manifest.tracks.first { $0.id.hasPrefix(id) })
            let loaded = try CorpusRenderTests.load(track, hash: hash)
            for shown in [true, false] {
                rows.append(try leadIn(of: id, loaded, hit: seconds, shown: shown))
            }
        }
        try StillImage.writePNG(
            try sheet(rows, title: "builds and stops: each drop with its lead-in, then without"),
            to: folder.appendingPathComponent("sheet.png", isDirectory: false))
    }

    /// The stills of the drop of `loaded` hitting within a bar of `hit`, its lead-in `shown`.
    func leadIn(of id: String, _ loaded: CorpusRun.Loaded, hit: Double, shown: Bool) throws
        -> [Still]
    {
        let fps = CorpusFull.framesPerSecond
        let render = try CorpusRender(
            particles: CorpusFull.particles, track: loaded.identity, seed: loaded.seed,
            map: loaded.cache.map)
        let map = loaded.cache.map
        let beat = map.deep?.bars?.grid.beatSeconds ?? map.beats?.beatSeconds ?? 0.5
        let bar = beat * Double(map.deep?.bars?.beatsPerBar ?? 4)
        let reading = try #require(
            map.deep?.drops.first { abs($0.seconds - hit) < bar }, "no drop read at \(hit) s")
        let cut = reading.stopStart ?? reading.seconds
        var moments: [(String, Double)] = []
        if let start = reading.buildStart {
            moments += [
                ("bar before build", start - bar / 2), ("build middle", (start + cut) / 2),
                ("build last bar", cut - bar / 2),
            ]
        }
        if let stop = reading.stopStart {
            moments.append(("stop middle", (stop + reading.seconds) / 2))
        }
        moments += [
            ("drop +0.5b", reading.seconds + beat / 2), ("drop +2b", reading.seconds + 2 * beat),
        ]
        let at = Dictionary(
            moments.map { (Int(($0.1 * fps).rounded()), $0.0) }, uniquingKeysWith: { a, _ in a })
        var stills: [Still] = []
        _ = try render.run(
            features: CorpusRender.heard(loaded.cache, framesPerSecond: fps),
            framesPerSecond: fps, last: at.keys.max()!, draws: { at[$0] != nil },
            holds: { at[$0] != nil },
            onHeld: { frame, seconds in
                let image = try StillImage.image(
                    render.pixels(), width: CorpusRender.width, height: CorpusRender.height)
                // The lead-in's build and stop, and the share a takeover, macro-event, field
                // or drop's move holds, which fades them (`Director.stepLeadIn`).
                let director = render.renderer.director
                let held =
                    render.renderer.direction.map {
                        max(
                            $0.look.shape.takeover, $0.macro.weight, $0.field.weight,
                            director.dropMoves.closing)
                    } ?? 0
                let label =
                    "\(id) \(ContactSheet.clock(seconds)) \(at[frame]!)\(shown ? "" : " (none)")"
                    + String(
                        format: " b%.2f s%.2f held %.2f", director.leadIn.build.value,
                        director.leadIn.stop.value, held)
                stills.append(
                    Still(label: label, image: try StillImage.scaled(image, longEdge: Self.edge)))
            },
            onStep: { _, _ in
                // The renderer makes its director again on its first directed frame.
                render.renderer.director.leadIn.shown = shown
            })
        return stills
    }

    /// One sheet: a row a drop, labelled.
    func sheet(_ rows: [[Still]], title: String) throws -> CGImage {
        let (thumbWidth, thumbHeight, label, gap, top) = (320, 180, 22, 6, 34)
        let columns = max(rows.map(\.count).max() ?? 1, 1)
        let width = columns * thumbWidth + (columns + 1) * gap
        let height = top + max(rows.count, 1) * (thumbHeight + label)
        let context = try StillImage.context(width: width, height: height)
        context.setFillColor(CGColor(gray: 0.1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        StillImage.label(title, in: context, x: 8, y: CGFloat(height - 24), size: 18)
        for (row, stills) in rows.enumerated() {
            for (column, still) in stills.enumerated() {
                let x = gap + column * (thumbWidth + gap)
                let y = height - top - row * (thumbHeight + label) - thumbHeight
                context.draw(
                    still.image, in: CGRect(x: x, y: y, width: thumbWidth, height: thumbHeight))
                StillImage.label(
                    still.label, in: context, x: CGFloat(x + 2), y: CGFloat(y - 15), size: 11)
            }
        }
        guard let image = context.makeImage() else { throw CorpusError.badImage("a drop sheet") }
        return image
    }
}
