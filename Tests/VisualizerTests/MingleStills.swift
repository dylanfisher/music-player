import CoreGraphics
import Foundation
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
@Suite struct MingleStills {
    static let pairs: [(from: Formation, to: Formation)] = [
        (.torus, .vortex), (.torusKnot, .sphere),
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
        for (from, to) in Self.pairs {
            for mingle in [true, false] {
                let (row, line) = try Self.stills(
                    loaded, from: from, to: to, over: length, mingle: mingle)
                rows.append(row)
                lines.append(line)
            }
        }
        try StillImage.writePNG(
            try DropStills().sheet(
                rows, title: "06: a change over 8 bars at 25, 50, 75%, mingled, then plain"),
            to: folder.appendingPathComponent("sheet.png", isDirectory: false))
        let readme = """
            # Mingle stills, round 1 (ADR 0281)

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

            \(lines.map { "- \($0)" }.joined(separator: "\n"))
            """
        try readme.write(
            to: folder.appendingPathComponent("README.md", isDirectory: false), atomically: true,
            encoding: .utf8)
    }

    /// The row of stills of `loaded` changing from `from` to `to` over `seconds`, `mingle`d or
    /// not, and its line for the README.
    static func stills(
        _ loaded: CorpusRun.Loaded, from: Formation, to: Formation, over seconds: Double,
        mingle: Bool
    ) throws -> ([DropStills.Still], String) {
        let fps = CorpusFull.framesPerSecond
        let render = try CorpusRender(
            particles: CorpusFull.particles, track: loaded.identity, seed: loaded.seed,
            map: loaded.cache.map)
        render.renderer.tuning[.cameraMove] = Double(CameraMove.allCases.firstIndex(of: .orbit)!)
        let (settleFrame, startFrame) = (Int(Self.settle * fps), Int(Self.start * fps))
        let at = Dictionary(
            uniqueKeysWithValues: Self.shares.map {
                (startFrame + Int(($0 * seconds * fps).rounded()), $0)
            })
        let name = "\(from.rawValue) to \(to.rawValue) \(mingle ? "mingled" : "plain")"
        var changed = 0
        var made: [DropStills.Still] = []
        var notes: [String] = []
        _ = try render.run(
            features: CorpusRender.heard(loaded.cache, framesPerSecond: fps),
            framesPerSecond: fps, last: at.keys.max()! + 1, draws: { at[$0] != nil },
            holds: { at[$0] != nil },
            onHeld: { frame, _ in
                let image = try StillImage.image(
                    render.pixels(), width: CorpusRender.width, height: CorpusRender.height)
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
        return (made, line)
    }
}
