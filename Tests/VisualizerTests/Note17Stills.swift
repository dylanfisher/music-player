import CoreGraphics
import Foundation
import ImageIO
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// Stills of a formation pinned on corpus tracks, for the shape slices of the owner's
/// seventeenth note (ADR 0287), opt-in:
/// `VISUALIZER_NOTE17_STILLS=<folder> ./scripts/test --filter Note17Stills`. The director on
/// with the formation fixed from the first frame, as `FountainStills` draws it, but hearing a
/// corpus track's cached features and map, with the track's own seed. Each shot writes its
/// frames full size at 1920 by 1080. `VISUALIZER_NOTE17_SHOTS` narrows the shots (their names,
/// comma-separated), `VISUALIZER_NOTE17_PARTICLES` sets the count (2 million by default) and
/// `VISUALIZER_NOTE17_VIEW` holds every showing's view (`ShapeOrganic.View`'s case name), but
/// a shot's own. The terrain-bend shots pin the terrain's bend (ADR 0289) at 0, a third, two
/// thirds and nearly all of its range, from outside, and the last from inside. With
/// `VISUALIZER_NOTE17_BEFORE` naming an earlier run's folder, `sheet.png` puts each of its
/// frames beside this run's.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_NOTE17_STILLS"] != nil),
    .serialized, .largeStack)
struct Note17Stills {
    static let environment = ProcessInfo.processInfo.environment
    static let fps = 60.0
    /// A calm track and a hard one from the note's lists.
    static let calm = "02-vapourspace-breathe"
    static let hard = "06-caspa-louder"

    /// A formation on a track and the seconds its frames are taken at.
    struct Shot {
        var name: String
        var formation: Formation
        var track: String
        var seconds: [Double]
        /// A terrain's bend every showing takes (ADR 0289) and a view it holds, if any.
        var pin: TerrainBend.Draw?
        var view: ShapeOrganic.View?
    }

    /// The flat plate pinned bent through `bend`, nothing else drawn.
    static func bent(_ bend: Float) -> TerrainBend.Draw {
        var pin = TerrainBend.Draw.flat
        pin.bend = bend
        return pin
    }

    static let shots =
        [
            Shot(name: "jet-calm", formation: .fountain, track: calm, seconds: [12, 40]),
            Shot(name: "jet-hard", formation: .fountain, track: hard, seconds: [12, 30]),
            Shot(name: "terrain-calm", formation: .waveTerrain, track: calm, seconds: [12, 40]),
            Shot(name: "terrain-hard", formation: .waveTerrain, track: hard, seconds: [12, 30]),
            Shot(name: "helix-hard", formation: .helix, track: hard, seconds: [12, 30]),
            // The terrain's pulls beside cymatics and on the landscape (ADR 0293).
            Shot(name: "cymatics-calm", formation: .cymatics, track: calm, seconds: [12, 40]),
            Shot(name: "landscape-calm", formation: .landscape, track: calm, seconds: [12, 40]),
            Shot(name: "landscape-hard", formation: .landscape, track: hard, seconds: [12, 30]),
            // Half a second apart, so the jet's flow can be followed (ADR 0290).
            Shot(name: "jet-hard-run", formation: .fountain, track: hard, seconds: [20, 20.5, 21]),
        ]
        + [Float(0), 0.57, 1.13, 1.65].map { share in
            // The bend's range at one moment, seen from outside (ADR 0289).
            Shot(
                name: String(format: "terrain-bend%03.0f", 100 * share), formation: .waveTerrain,
                track: calm, seconds: [12], pin: bent(share * .pi), view: .oblique)
        } + [
            Shot(
                name: "terrain-tube-inside", formation: .waveTerrain, track: calm, seconds: [12],
                pin: bent(1.65 * .pi), view: .inside)
        ]

    /// A shot's file at `seconds`, with the tenth where it isn't whole.
    static func file(_ shot: Shot, _ seconds: Double) -> String {
        seconds == seconds.rounded()
            ? String(format: "%@-%02.0fs.png", shot.name, seconds)
            : String(format: "%@-%04.1fs.png", shot.name, seconds)
    }

    @Test func writeTheStills() throws {
        let folder = URL(
            fileURLWithPath: try #require(Self.environment["VISUALIZER_NOTE17_STILLS"]),
            isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let wanted = Self.environment["VISUALIZER_NOTE17_SHOTS"].map {
            Set($0.split(separator: ",").map(String.init))
        }
        let particles =
            Self.environment["VISUALIZER_NOTE17_PARTICLES"].flatMap(Int.init)
            ?? 2_000_000
        let view = try Self.environment["VISUALIZER_NOTE17_VIEW"].map { name in
            try #require(
                ShapeOrganic.View.allCases.first { "\($0)" == name }, "no view \(name)")
        }
        let manifest = try CorpusManifest.load()
        let hash = try FeatureCache.sourceHash()
        for shot in Self.shots where wanted?.contains(shot.name) ?? true {
            let track = try #require(try manifest.tracks([shot.track]).first)
            let loaded = try CorpusRenderTests.load(track, hash: hash)
            let render = try CorpusRender(
                particles: particles, track: loaded.identity, seed: loaded.seed,
                map: loaded.cache.map)
            render.renderer.tuning[.formation] = Double(
                Formation.allCases.firstIndex(of: shot.formation)!)
            if let view = shot.view ?? view {
                render.renderer.restingShapes.organic.heldView = view
            }
            render.renderer.restingShapes.organic.terrain.pinned = shot.pin
            let frames = Dictionary(
                uniqueKeysWithValues: shot.seconds.map { (Int(($0 * Self.fps).rounded()), $0) })
            _ = try render.run(
                features: CorpusRender.heard(loaded.cache, framesPerSecond: Self.fps),
                framesPerSecond: Self.fps, last: frames.keys.max()!,
                draws: { frames[$0] != nil }, holds: { frames[$0] != nil },
                onHeld: { frame, _ in
                    let seconds = try #require(frames[frame])
                    try FlockClipTests.writePNG(
                        try render.pixels(),
                        to: folder.appendingPathComponent(Self.file(shot, seconds)))
                })
            print("NOTE17 \(shot.name) seed \(loaded.seed) particles \(particles)")
        }
        try writeSheet(in: folder)
    }

    /// `sheet.png`: a row a shot, each frame of the earlier run beside this run's.
    func writeSheet(in folder: URL) throws {
        let before = Self.environment["VISUALIZER_NOTE17_BEFORE"].map {
            URL(fileURLWithPath: $0, isDirectory: true)
        }
        var rows: [[DropStills.Still]] = []
        // The pinned bends share a row.
        var pinnedRow: Int?
        for shot in Self.shots {
            var row: [DropStills.Still] = []
            for seconds in shot.seconds {
                let name = Self.file(shot, seconds)
                let label = String(format: "%@ %g s", shot.name, seconds)
                if let before, let image = try Self.read(before.appendingPathComponent(name)) {
                    row.append(DropStills.Still(label: "before " + label, image: image))
                }
                if let image = try Self.read(folder.appendingPathComponent(name)) {
                    row.append(DropStills.Still(label: "after " + label, image: image))
                }
            }
            if row.isEmpty { continue }
            if shot.pin != nil, let index = pinnedRow {
                rows[index] += row
            } else {
                if shot.pin != nil { pinnedRow = rows.count }
                rows.append(row)
            }
        }
        guard !rows.isEmpty else { return }
        try StillImage.writePNG(
            try DropStills().sheet(
                rows,
                title: "Note 17: jet and wave terrain on \(Self.calm) and \(Self.hard)"
                    + ", the helix on \(Self.hard); the terrain's bends pinned"),
            to: folder.appendingPathComponent("sheet.png", isDirectory: false))
    }

    /// The PNG at `url`, scaled for a sheet, or nil if there is none.
    static func read(_ url: URL) throws -> CGImage? {
        guard FileManager.default.fileExists(atPath: url.path),
            let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { return nil }
        return try StillImage.scaled(image, longEdge: DropStills.edge)
    }
}
