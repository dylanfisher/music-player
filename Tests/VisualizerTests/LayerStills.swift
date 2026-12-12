import CoreGraphics
import Foundation
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// Stills of the director's answers to the sound layers (ADR 0279), opt-in:
/// `VISUALIZER_LAYER_STILLS=<folder> ./scripts/test --filter LayerStills`. Each track's layers
/// are Music Understanding's, as macOS 27 maps them, from the readings the corpus tool stored
/// under `VISUALIZER_LAYER_RESULTS` (default the corpus's results); each moment at 2 million
/// particles, played from the track's start, in two rows, the answers shown and not
/// (`LayerAnswers.shown`). One labelled sheet, `sheet.png`, in the folder.
@Suite struct LayerStills {
    static let environment = ProcessInfo.processInfo.environment

    /// A still's time: seconds into the track, or after the first event of `kind` within 8 s
    /// of `near`, in beats.
    enum Time {
        case at(Double)
        case after(LayerEvents.Kind, near: Double, beats: Double)
        /// After the drop the deep map read nearest `near`, in beats.
        case drop(near: Double, beats: Double)
    }

    /// The moments the brief named, by track id prefix.
    static let moments: [(id: String, stills: [(String, Time)])] = [
        // Higher State of Consciousness: the drums out at 4:19 for 72 s.
        (
            "17",
            [
                ("before", .at(255)), ("drums out", .at(270)), ("drums out", .at(300)),
                ("back +0.5b", .after(.drumsBack, near: 331.7, beats: 0.5)),
                ("back +2b", .after(.drumsBack, near: 331.7, beats: 2)),
            ]
        ),
        // Gangsta's Paradise: the voice enters at 0:12.5.
        ("09", [("before voice", .at(6)), ("voice", .at(16)), ("voice", .at(30))]),
        // Archangel: the bass out at 1:36.1 for 16 s, the drums on.
        (
            "22",
            [
                ("before", .after(.bassOut, near: 96.1, beats: -8)),
                ("bass out", .after(.bassOut, near: 96.1, beats: 16)),
                ("bass back +1 bar", .after(.bassBack, near: 112.1, beats: 4)),
            ]
        ),
        // Louder: the drums out at 0:44.7, back at the drop at 0:54.9.
        (
            "06",
            [
                ("drums out", .at(50)), ("drop +0.5b", .drop(near: 54.9, beats: 0.5)),
                ("drop +2b", .drop(near: 54.9, beats: 2)),
            ]
        ),
    ]

    @Test func renderTheLayersAnswers() throws {
        guard let out = Self.environment["VISUALIZER_LAYER_STILLS"] else { return }
        let folder = URL(fileURLWithPath: out, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let results = Self.environment["VISUALIZER_LAYER_RESULTS"].map {
            URL(fileURLWithPath: $0, isDirectory: true)
        }
        let manifest = try CorpusManifest.load()
        let hash = try FeatureCache.sourceHash()
        var rows: [[DropStills.Still]] = []
        for (id, stills) in Self.moments {
            let track = try #require(manifest.tracks.first { $0.id.hasPrefix(id) })
            let loaded = try CorpusRenderTests.load(track, hash: hash)
            let stored = try #require(
                try UnderstandingRun.storedMusic(
                    of: track.id, results: results ?? CorpusPaths.results),
                "no Music Understanding reading of \(track.id)")
            var map = loaded.cache.map
            map.layers = SoundLayers(
                instruments: stored.reading.instruments, durationSeconds: map.durationSeconds)
            for shown in [true, false] {
                rows.append(try Self.stills(of: id, loaded, map: map, stills, shown: shown))
            }
        }
        try StillImage.writePNG(
            try DropStills().sheet(
                rows, title: "the layers' answers: each moment with them, then without"),
            to: folder.appendingPathComponent("sheet.png", isDirectory: false))
    }

    /// The stills of `loaded` with `map` at `stills`, the answers `shown`.
    static func stills(
        of id: String, _ loaded: CorpusRun.Loaded, map: SongMap, _ stills: [(String, Time)],
        shown: Bool
    ) throws -> [DropStills.Still] {
        let fps = CorpusFull.framesPerSecond
        let render = try CorpusRender(
            particles: CorpusFull.particles, track: loaded.identity, seed: loaded.seed, map: map)
        let beat = map.deep?.bars?.grid.beatSeconds ?? map.beats?.beatSeconds ?? 0.5
        let events = LayerEvents(map: map).events
        func seconds(_ time: Time) throws -> Double {
            switch time {
            case .at(let seconds): return seconds
            case .after(let kind, let near, let beats):
                let event = try #require(
                    events.first { $0.kind == kind && abs($0.seconds - near) < 8 },
                    "no \(kind.rawValue) near \(near) s on \(id)")
                return event.seconds + beats * beat
            case .drop(let near, let beats):
                let reading = try #require(
                    map.deep?.drops.first { abs($0.seconds - near) < 4 * beat },
                    "no drop read near \(near) s on \(id)")
                return reading.seconds + beats * beat
            }
        }
        let at = Dictionary(
            try stills.map { (Int((try seconds($0.1) * fps).rounded()), $0.0) },
            uniquingKeysWith: { a, _ in a })
        var made: [DropStills.Still] = []
        _ = try render.run(
            features: CorpusRender.heard(loaded.cache, framesPerSecond: fps),
            framesPerSecond: fps, last: at.keys.max()! + 1, draws: { at[$0] != nil },
            holds: { at[$0] != nil },
            onHeld: { frame, seconds in
                let image = try StillImage.image(
                    render.pixels(), width: CorpusRender.width, height: CorpusRender.height)
                // The share a takeover, macro-event, field, drop's move or lead-in holds,
                // which fades the answers (`Director.stepLayers`).
                let director = render.renderer.director
                let layers = director.layers
                let held =
                    render.renderer.direction.map {
                        max(
                            $0.look.shape.takeover, $0.macro.weight, $0.field.weight,
                            director.dropMoves.closing, director.leadIn.build.value,
                            director.leadIn.stop.value)
                    } ?? 0
                let label =
                    "\(id) \(ContactSheet.clock(seconds)) \(at[frame]!)\(shown ? "" : " (none)")"
                    + String(
                        format: " d%.2f k%.2f b%.2f v%.2f held %.2f", layers.drums.value,
                        layers.back.value, layers.bass.value, layers.voice.value, held)
                made.append(
                    DropStills.Still(
                        label: label,
                        image: try StillImage.scaled(image, longEdge: DropStills.edge)))
            },
            onStep: { _, _ in
                // The renderer makes its director again on its first directed frame.
                render.renderer.director.layers.shown = shown
            })
        return made
    }
}
