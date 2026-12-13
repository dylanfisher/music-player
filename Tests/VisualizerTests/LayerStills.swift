import CoreGraphics
import Foundation
import TestSupport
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
@Suite(.largeStack) struct LayerStills {
    static let environment = ProcessInfo.processInfo.environment

    /// A still's time: seconds into the track, or after the first event of `kind` within 8 s
    /// of `near`, in beats.
    enum Time {
        case at(Double)
        case after(LayerEvents.Kind, near: Double, beats: Double)
        /// After the drop the deep map read nearest `near`, in beats.
        case drop(near: Double, beats: Double)
        /// After the map's beat nearest `near`, in beats: a kick, or half a beat on, between two.
        case beat(near: Double, beats: Double)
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
        // The same track's pulse: on a kick and between two, before the dropout and in it.
        (
            "17",
            [
                ("before, on a kick", .beat(near: 250, beats: 0)),
                ("before, between", .beat(near: 250, beats: 0.5)),
                ("out, on a kick", .beat(near: 290, beats: 0)),
                ("out, between", .beat(near: 290, beats: 0.5)),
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
            case .beat(let near, let beats):
                let grid = try #require(map.deep?.bars?.grid ?? map.beats, "no beats on \(id)")
                let index = ((near - grid.firstSeconds) / grid.beatSeconds).rounded()
                return grid.seconds(ofBeat: Int(index)) + beats * grid.beatSeconds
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

    /// Which of the director's values change the picture (ADR 0279), opt-in:
    /// `VISUALIZER_LAYER_SWEEP=<folder> ./scripts/test --filter LayerStills`. At two moments
    /// nothing holds the flock, the plain frame, then each variant pushing one value to an
    /// extreme over the 3 s before it (`LayerAnswers.sweep`). One sheet, `sheet.png`.
    @Test func renderTheSweep() throws {
        guard let out = Self.environment["VISUALIZER_LAYER_SWEEP"] else { return }
        let folder = URL(fileURLWithPath: out, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let results =
            Self.environment["VISUALIZER_LAYER_RESULTS"].map {
                URL(fileURLWithPath: $0, isDirectory: true)
            } ?? CorpusPaths.results
        let manifest = try CorpusManifest.load()
        let hash = try FeatureCache.sourceHash()
        var rows: [[DropStills.Still]] = []
        for (id, at) in [("17", 300.0), ("09", 30.0)] {
            let track = try #require(manifest.tracks.first { $0.id.hasPrefix(id) })
            let loaded = try CorpusRenderTests.load(track, hash: hash)
            let stored = try #require(
                try UnderstandingRun.storedMusic(of: track.id, results: results))
            var map = loaded.cache.map
            map.layers = SoundLayers(
                instruments: stored.reading.instruments, durationSeconds: map.durationSeconds)
            var row: [DropStills.Still] = []
            for (name, push) in Self.variants {
                row.append(try Self.swept(id, loaded, map: map, at: at, name: name, push: push))
                if row.count == 8 {
                    rows.append(row)
                    row = []
                }
            }
            if !row.isEmpty { rows.append(row) }
        }
        try StillImage.writePNG(
            try DropStills().sheet(rows, title: "one value pushed to an extreme for 3 s"),
            to: folder.appendingPathComponent("sheet.png", isDirectory: false))
    }

    typealias Push = @Sendable (inout Direction) -> Void

    static let variants: [(String, Push?)] = [
        ("plain", nil),
        (
            "pulse off",
            { d in
                (d.kick, d.shock, d.shockScale, d.pumpMost) = (0, 0, 0, 0)
                d.lowOnset = 0
            }
        ),
        ("noise x0.1", { $0.swarmJitter *= 0.1 }),
        ("noise x3", { $0.swarmJitter = min($0.swarmJitter * 3, 2) }),
        ("alignment x10", { $0.swarm.alignment *= 10 }),
        ("spread +0.6", { $0.spread = min($0.spread + 0.6, 1) }),
        ("spread -0.5", { $0.spread = max($0.spread - 0.5, 0) }),
        (
            "form hold 0",
            { d in
                d.look.shape.shapes.first.weight = 0
                d.look.shape.shapes.second.weight = 0
                d.shapeOrganic.a.x = 0
            }
        ),
        (
            "form hold max",
            { d in
                d.look.shape.shapes.first.weight = 1
                d.shapeOrganic.a.x = 1
                d.shapeOrganic.a.y = 1
            }
        ),
        ("edge hard", { d in (d.body.softness, d.body.hardness) = (0, 1) }),
        ("edge soft", { d in (d.body.softness, d.body.hardness) = (1, 0) }),
        ("parts apart", { $0.body.apart = 1 }),
        (
            "streaks x4",
            {
                $0.streakFrames = min(
                    $0.streakFrames * 4, Float(Tune.streakFrames.range.upperBound))
            }
        ),
        ("saturation x0.4", { $0.saturation *= 0.4 }),
        ("flow x3", { $0.flowStrength = min($0.flowStrength * 3, 3) }),
        ("orb pull x4", { $0.orbAttraction = min($0.orbAttraction * 4, 5) }),
    ]

    /// One still of `loaded` at `at` seconds, `push` on every step from 3 s before it.
    static func swept(
        _ id: String, _ loaded: CorpusRun.Loaded, map: SongMap, at: Double, name: String,
        push: Push?
    ) throws -> DropStills.Still {
        let fps = CorpusFull.framesPerSecond
        let render = try CorpusRender(
            particles: CorpusFull.particles, track: loaded.identity, seed: loaded.seed, map: map)
        let frame = Int((at * fps).rounded())
        let from = frame - Int(3 * fps)
        var made: DropStills.Still?
        _ = try render.run(
            features: CorpusRender.heard(loaded.cache, framesPerSecond: fps),
            framesPerSecond: fps, last: frame + 1, draws: { $0 == frame },
            holds: { $0 == frame },
            onHeld: { _, seconds in
                let image = try StillImage.image(
                    render.pixels(), width: CorpusRender.width, height: CorpusRender.height)
                made = DropStills.Still(
                    label: "\(id) \(ContactSheet.clock(seconds)) \(name)",
                    image: try StillImage.scaled(image, longEdge: DropStills.edge))
            },
            onStep: { step, _ in
                render.renderer.director.layers.sweep = step >= from ? push : nil
            })
        return try #require(made)
    }
}
