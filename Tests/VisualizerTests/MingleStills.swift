import CoreGraphics
import Foundation
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// Stills of a mingle between two looks (ADR 0281) beside the plain change, opt-in:
/// `VISUALIZER_MINGLE_STILLS=<folder> ./scripts/test --filter MingleStills`. On corpus track
/// 06, neutral by its map, in its long drop section: look `from` from 80 s, then at 90 s a
/// change to `to` over 8 bars, mingled or plain, with the camera held to an orbit so the
/// change is the formation's. A still at 25, 50 and 75% of the change, at 2 million
/// particles. One labelled sheet, `sheet.png`, and `README.md`, in the folder.
@Suite(.largeStack) struct MingleStills {
    static let pairs: [(from: Formation, to: Formation)] = [
        (.torus, .vortex), (.torusKnot, .sphere), (.vortex, .sphere),
    ]
    static let shares = [0.25, 0.5, 0.75]
    static let (settle, start) = (80.0, 90.0)

    @Test func renderTheMingles() throws {
        guard let out = LayerStills.environment["VISUALIZER_MINGLE_STILLS"] else { return }
        let folder = URL(fileURLWithPath: out, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let manifest = try CorpusManifest.load()
        let track = try #require(manifest.tracks.first { $0.id.hasPrefix("06") })
        let loaded = try CorpusRenderTests.load(track, hash: try FeatureCache.sourceHash())
        let map = loaded.cache.map
        let beat = try #require(map.deep?.bars?.grid.beatSeconds ?? map.beats?.beatSeconds)
        let length = 32 * beat
        var rows: [[DropStills.Still]] = []
        var lines: [String] = []
        var measures: [String] = []
        for (from, to) in Self.pairs {
            // Mingled, plain, plain again for the GPU's own run-to-run difference, and mingled
            // with the sides nearly frozen (a side change of 1,000 bars).
            var halves: [[Float]] = []
            for (mingle, sideBars) in [(true, nil), (false, nil), (false, nil), (true, 1000.0)] {
                let (row, line, half) = try Self.stills(
                    loaded, from: from, to: to, over: length, mingle: mingle, sideBars: sideBars)
                halves.append(half)
                if halves.count != 3 {
                    rows.append(row)
                    lines.append(line)
                }
            }
            measures.append(
                String(
                    format: "%@ to %@ at 50%%: mingled against plain %.5f, plain against plain "
                        + "%.5f, frozen sides against plain %.5f; particles whose own forces "
                        + "differ from the blend's by over 20%%: %.0f%%",
                    from.rawValue, to.rawValue, Self.apart(halves[0], halves[1]),
                    Self.apart(halves[1], halves[2]), Self.apart(halves[3], halves[1]),
                    100 * Self.ownShare(from, to, edge: Float(Tune.mingleEdge.defaultValue))))
        }
        try StillImage.writePNG(
            try DropStills().sheet(
                rows,
                title: "06: a change over 8 bars at 25, 50, 75%: mingled, plain, sides frozen"),
            to: folder.appendingPathComponent("sheet.png", isDirectory: false))
        let readme = """
            # Mingle stills (ADR 0281)

            Corpus track 06 (caspa-louder; its map: hardness 0.33, calm 0.01), in its drop
            section (55 to 166 s). The first look is set at \(Int(Self.settle)) s; at \
            \(Int(Self.start)) s the look changes to the second over 8 bars \
            (\(String(format: "%.1f", length)) s), the camera held to an orbit. Each row is one
            change at 25, 50 and 75% of its length, 2 million particles at 1920x1080. "mingled"
            is the mingle at the panel's defaults (side change 2 bars, loosening 0.4 at the
            middle, switch time 0.12); "plain" is the same change without it: the forces blend
            and the shapes wipe. "changes" counts the director's other changes of look since
            the change began; 0 means nothing else changed the picture. From the first look's
            start to the change, the director's look is held young, so nothing else starts.
            "frozen" is the mingle with a side change of 1,000 bars, so each particle keeps its
            side through the change.

            The mean absolute difference of the full frames' linear RGB at 50%, and from the
            look shapes alone (`LookMingle`, the loosening left out), the share of particles at
            50% whose pace, spin, flow, attraction, formation pull or shape weight is more than
            20% off the blend's:

            \(measures.map { "- \($0)" }.joined(separator: "\n"))

            The rows:

            \(lines.map { "- \($0)" }.joined(separator: "\n"))
            """
        try readme.write(
            to: folder.appendingPathComponent("README.md", isDirectory: false), atomically: true,
            encoding: .utf8)
    }

    /// The mean absolute difference of two frames' RGB.
    static func apart(_ a: [Float], _ b: [Float]) -> Double {
        var sum = 0.0
        var count = 0
        for index in stride(from: 0, to: min(a.count, b.count), by: 4) {
            for channel in 0..<3 { sum += Double(abs(a[index + channel] - b[index + channel])) }
            count += 3
        }
        return sum / Double(max(count, 1))
    }

    /// The share of the flock whose own forces at 50% of a mingle from `from` to `to` are more
    /// than 20% off the blend's in any one, its sides as the shader's `mingleSide` gives them.
    static func ownShare(_ from: Formation, _ to: Formation, edge: Float) -> Double {
        func shape(_ formation: Formation) -> LookShape {
            var look = Look.start
            look.formation = formation
            return .of(look)
        }
        let mingle = LookMingle.between(
            shape(from), shape(to), share: 0.5, loud: 0, turns: 0,
            values: LookMingle.Values(bars: 8, sideBars: 2, loosest: 0, edge: edge))
        let count = 10_000
        var off = 0
        for index in 0..<count {
            let phase = (Float(index) + 0.5) / Float(count)
            let wave = 1 - abs(2 * phase - 1)
            let x = min(max((0.5 * (1 + 2 * edge) - wave) / (2 * edge), 0), 1)
            let side = x * x * (3 - 2 * x)
            let forces = mingle.from.forces * (1 - side) + mingle.to.forces * side
            let form = mingle.from.form * (1 - side) + mingle.to.form * side
            let shapes = mingle.from.shapes * (1 - side) + mingle.to.shapes * side
            let values = [
                forces[0], forces[1], forces[2], forces[3], form[0], form[1], form[2], form[3],
                shapes,
            ]
            if values.contains(where: { abs($0 - 1) > 0.2 }) { off += 1 }
        }
        return Double(off) / Double(count)
    }

    /// The row of stills of `loaded` changing from `from` to `to` over `seconds`, `mingle`d or
    /// not, a side change of `sideBars` where given, its line for the README, and its frame
    /// at 50%.
    static func stills(
        _ loaded: CorpusRun.Loaded, from: Formation, to: Formation, over seconds: Double,
        mingle: Bool, sideBars: Double?
    ) throws -> ([DropStills.Still], String, [Float]) {
        let fps = CorpusFull.framesPerSecond
        let render = try CorpusRender(
            particles: CorpusFull.particles, track: loaded.identity, seed: loaded.seed,
            map: loaded.cache.map)
        render.renderer.tuning[.cameraMove] = Double(CameraMove.allCases.firstIndex(of: .orbit)!)
        if let sideBars { render.renderer.tuning[.mingleChurn] = sideBars }
        let (settleFrame, startFrame) = (Int(Self.settle * fps), Int(Self.start * fps))
        let at = Dictionary(
            uniqueKeysWithValues: Self.shares.map {
                (startFrame + Int(($0 * seconds * fps).rounded()), $0)
            })
        let name =
            "\(from.rawValue) to \(to.rawValue) "
            + (mingle ? sideBars == nil ? "mingled" : "frozen" : "plain")
        var half: [Float] = []
        var changed = 0
        var made: [DropStills.Still] = []
        var notes: [String] = []
        _ = try render.run(
            features: CorpusRender.heard(loaded.cache, framesPerSecond: fps),
            framesPerSecond: fps, last: at.keys.max()! + 1, draws: { at[$0] != nil },
            holds: { at[$0] != nil },
            onHeld: { frame, _ in
                let pixels = try render.pixels()
                if at[frame] == 0.5 { half = pixels }
                let image = try StillImage.image(
                    pixels, width: CorpusRender.width, height: CorpusRender.height)
                let director = render.renderer.director
                let state = director.mingleState
                let label = "\(name) \(Int(at[frame]! * 100))%"
                let note =
                    "\(Int(at[frame]! * 100))%: now \(director.looks.look.formation.rawValue), "
                    + "changes \(director.looks.changes - changed)"
                    + (state.map {
                        String(format: ", mingle %.1f of %.1f s", $0.elapsed, $0.length)
                    }
                        ?? "")
                notes.append(note)
                made.append(
                    DropStills.Still(
                        label: label,
                        image: try StillImage.scaled(image, longEdge: DropStills.edge)))
            },
            onStep: { frame, _ in
                let renderer = render.renderer
                if frame == settleFrame {
                    renderer.director.changeLook(
                        .hand, over: 2, base: renderer.tuning, among: [from])
                } else if frame > settleFrame && frame < startFrame {
                    // The first look holds until the change: no phrase's change, burst or
                    // comet starts while a look is this young.
                    renderer.director.sinceLook = 0
                } else if frame == startFrame {
                    renderer.director.changeLook(
                        .hand, over: Float(seconds), base: renderer.tuning, among: [to],
                        mingle: mingle)
                    changed = renderer.director.looks.changes
                }
            })
        let line =
            "\(name): \(notes.joined(separator: "; "))"
        return (made, line, half)
    }
}

/// Stills of the director's mingles (ADR 0281, slice 2) on a calm, a neutral and a hard corpus
/// track beside the plain change, opt-in: `VISUALIZER_MINGLE_DIRECTED=<folder> ./scripts/test
/// --filter MingleStills`. On each, look `from` from `settle`, then at `start` a change to `to`
/// over the length the director's values give there, mingled or plain, the camera held to an
/// orbit. A still at 25, 50 and 75% of the change, each named with its time and the director's
/// values at that moment, at 2 million particles. One labelled sheet, `sheet.png`, the full
/// frames, and `README.md`, in the folder.
extension MingleStills {
    struct Track {
        var id: String
        var character: String
        var settle: Double
        var start: Double
        /// The most seconds a change may take here: the render stops at three quarters of it.
        var most: Double
    }

    static let directed = [
        Track(id: "03", character: "calm", settle: 150, start: 160, most: 120),
        Track(id: "06", character: "neutral", settle: 80, start: 90, most: 30),
        Track(id: "23", character: "hard", settle: 110, start: 120, most: 15),
    ]
    /// The first look's formation, and the second's: the first of each the director may
    /// pick, which never repeats the look's formation or the one before it.
    static let directedPair: (from: [Formation], to: [Formation]) = (
        [.torusKnot, .helix], [.sphere, .galaxy]
    )

    @Test func renderTheDirectedMingles() throws {
        guard let out = LayerStills.environment["VISUALIZER_MINGLE_DIRECTED"] else { return }
        let folder = URL(fileURLWithPath: out, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let manifest = try CorpusManifest.load()
        let hash = try FeatureCache.sourceHash()
        var rows: [[DropStills.Still]] = []
        var lines: [String] = []
        for track in Self.directed {
            let entry = try #require(manifest.tracks.first { $0.id.hasPrefix(track.id) })
            let loaded = try CorpusRenderTests.load(entry, hash: hash)
            let character = loaded.cache.map.character
            lines.append(
                String(
                    format: "%@ (%@; its map: calm %.2f, hardness %.2f), from %.0f s, change at "
                        + "%.0f s:", entry.id, track.character, character.calm,
                    character.hardness, track.settle, track.start))
            var length: Double?
            for mingle in [true, false] {
                let (row, notes, seconds) = try Self.directedStills(
                    loaded, track: track, over: length, mingle: mingle, folder: folder)
                length = seconds
                rows.append(row)
                lines.append(contentsOf: notes.map { "  - \($0)" })
            }
        }
        try StillImage.writePNG(
            try DropStills().sheet(
                rows,
                title: "a shape to a shape at 25, 50, 75% of the director's mingle, then plain"),
            to: folder.appendingPathComponent("sheet.png", isDirectory: false))
        let readme = """
            # The director's mingles (ADR 0281, slice 2)

            On each track the look is set to a torus knot (a helix where the director had just
            shown one) at the first time, held there, and at the second changes to a sphere (or
            a galaxy) over the length the director's values give at that
            moment, the camera held to an orbit. Each pair of rows is one track: the mingle,
            then the plain change over the same seconds (the forces blend and the shapes
            wipe). A still at 25, 50 and 75% of the change, 2 million particles at 1920x1080;
            the full frames are beside this file. Each still names its time and the director's
            values then: the length the mingle took when it started, in bars and seconds; the
            side change in bars (a particle changes side twice in it); the loosening at the
            middle; the switch time, a share of a side's cycle. On the sheet: `b` bars, `s`
            side change, `l` loosening, `e` switch time. "changes" counts the director's
            other changes of look since the change began.

            \(lines.joined(separator: "\n"))
            """
        try readme.write(
            to: folder.appendingPathComponent("README.md", isDirectory: false), atomically: true,
            encoding: .utf8)
    }

    /// The row of stills of `loaded` on `track` changing from one shape to another,
    /// `mingle`d or not, over `over` seconds or the director's length at the change, their
    /// notes for the README, and the change's seconds. Each full frame is written to `folder`.
    static func directedStills(
        _ loaded: CorpusRun.Loaded, track: Track, over: Double?, mingle: Bool, folder: URL
    ) throws -> ([DropStills.Still], [String], Double) {
        let fps = CorpusFull.framesPerSecond
        let render = try CorpusRender(
            particles: CorpusFull.particles, track: loaded.identity, seed: loaded.seed,
            map: loaded.cache.map)
        render.renderer.tuning[.cameraMove] = Double(CameraMove.allCases.firstIndex(of: .orbit)!)
        let (settleFrame, startFrame) = (Int(track.settle * fps), Int(track.start * fps))
        // The director's length is known at the change: step to it, then place the stills.
        var seconds = over ?? 0
        var bars: Float = 0
        var at: [Int: Double] = [:]
        let name = "\(track.id) " + (mingle ? "mingle" : "plain")
        var first = Formation.ribbons
        var changed = 0
        var made: [DropStills.Still] = []
        var notes: [String] = []
        let last = startFrame + Int((0.75 * track.most * fps).rounded()) + 1
        _ = try render.run(
            features: CorpusRender.heard(loaded.cache, framesPerSecond: fps),
            framesPerSecond: fps, last: last, draws: { at[$0] != nil },
            holds: { at[$0] != nil },
            onHeld: { frame, time in
                let share = at[frame]!
                let pixels = try render.pixels()
                let image = try StillImage.image(
                    pixels, width: CorpusRender.width, height: CorpusRender.height)
                let percent = Int(share * 100)
                try StillImage.writePNG(
                    image,
                    to: folder.appendingPathComponent(
                        "\(track.id)-\(mingle ? "mingle" : "plain")-\(percent).png",
                        isDirectory: false))
                let director = render.renderer.director
                let values = director.mingleValues(render.renderer.tuning)
                let label = String(
                    format: "%@ %d%% %.1fs %.1fb/%.1fs s%.2f l%.2f e%.2f", name, percent, time,
                    bars, seconds, values.sideBars, values.loosest, values.edge)
                let state = director.mingleState
                notes.append(
                    String(
                        format: "%@ %d%%, %.1f s: length %.1f bars, %.1f s; side change %.2f "
                            + "bars; loosening %.2f; switch time %.3f; %@ to %@, changes %d%@",
                        name, percent, time, bars, seconds, values.sideBars, values.loosest,
                        values.edge, first.rawValue, director.looks.look.formation.rawValue,
                        director.looks.changes - changed,
                        state.map {
                            String(format: ", mingle %.1f of %.1f s", $0.elapsed, $0.length)
                        }
                            ?? ""))
                made.append(
                    DropStills.Still(
                        label: label,
                        image: try StillImage.scaled(image, longEdge: DropStills.edge)))
            },
            onStep: { frame, _ in
                let renderer = render.renderer
                if frame == settleFrame {
                    renderer.director.changeLook(
                        .hand, over: 2, base: renderer.tuning, among: Self.directedPair.from)
                } else if frame > settleFrame && frame < startFrame {
                    // The first look holds until the change: no phrase's change, burst or
                    // comet starts while a look is this young.
                    renderer.director.sinceLook = 0
                } else if frame == startFrame {
                    let director = renderer.director
                    first = director.looks.look.formation
                    bars = director.mingleValues(renderer.tuning).bars
                    if over == nil {
                        seconds = Double(bars * 4 * director.clock.beatSeconds)
                    }
                    guard seconds <= track.most else {
                        throw CorpusError.badRender("a change of \(seconds) s, past \(track.most)")
                    }
                    renderer.director.changeLook(
                        .hand, over: Float(seconds), base: renderer.tuning,
                        among: Self.directedPair.to, mingle: mingle)
                    changed = renderer.director.looks.changes
                    for share in Self.shares {
                        at[startFrame + Int((share * seconds * fps).rounded())] = share
                    }
                }
            })
        return (made, notes, seconds)
    }
}
