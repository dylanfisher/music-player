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
/// thirds and nearly all of its range, from outside, and the last from inside.
/// `VISUALIZER_NOTE17_STRUCTURES` (comma-separated, 0 to 1, or `drawn`) renders each shot once
/// at each structure held for every showing of a lattice or columns (ADR 0291), and
/// `sheet-<track>.png` puts those shots' frames together for each track. With
/// `VISUALIZER_NOTE17_BEFORE` naming earlier runs' folders (comma-separated), `sheet.png` puts
/// each of their frames, labelled by folder, beside this run's. `stats.tsv` gets a line a frame: its fog figure, its white, luma
/// white, lit and washed-out shares as `FrameGrid` counts them, and the light ceiling's
/// exposure.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_NOTE17_STILLS"] != nil),
    .serialized, .largeStack)
struct Note17Stills {
    static let environment = ProcessInfo.processInfo.environment
    static let fps = 60.0
    /// A calm track and a hard one from the note's lists.
    static let calm = "02-vapourspace-breathe"
    static let hard = "06-caspa-louder"
    /// The director hears 02 as not calm; 03 is calm (ADR 0291).
    static let ambient = "03-tma3-incandescent"
    /// A second hard track, for the older formations' light.
    static let harder = "25-kaito-release-your-body"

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
        ] + structured + older + proportioned

    /// The shapes drawn by their proportions (ADR 0302 to 0304) on each track.
    static let proportioned = [
        ("knot", Formation.torusKnot), ("attractor", .attractor), ("mobius", .mobius),
    ].flatMap { name, formation in
        [("calm", calm), ("hard", hard)].map { label, track in
            Shot(
                name: "\(name)-\(label)", formation: formation, track: track, seconds: [12, 30])
        }
    }

    /// The lattice and the columns on each track (ADR 0291).
    static let structured = [Formation.lattice, .columns].flatMap { formation in
        [("calm", calm, [12.0, 40]), ("hard", hard, [12, 30]), ("ambient", ambient, [12, 40])]
            .map { label, track, seconds in
                Shot(
                    name: "\(formation.rawValue)-\(label)", formation: formation, track: track,
                    seconds: seconds)
            }
    }

    /// The four older formations on two hard tracks, for their light on hard music: each
    /// frame's fog figure and white shares go to `stats.tsv`.
    static let older = [Formation.lattice, .sheets, .rings, .columns].flatMap { formation in
        [("06", hard, [12.0, 30]), ("25", harder, [40.0])].map { label, track, seconds in
            Shot(
                name: "\(formation.rawValue)-\(label)", formation: formation, track: track,
                seconds: seconds)
        }
    }

    /// The structures `VISUALIZER_NOTE17_STRUCTURES` holds, nil for the drawn one; the drawn
    /// one alone without it.
    static let structures: [Float?] =
        environment["VISUALIZER_NOTE17_STRUCTURES"].map {
            $0.split(separator: ",").map { Float(String($0)) }
        } ?? [nil]

    static func tag(_ structure: Float?) -> String {
        structure.map { String(format: "-structure%.2f", $0) } ?? ""
    }

    /// A shot's file at `seconds`, with the tenth where it isn't whole.
    static func file(_ shot: Shot, _ seconds: Double, structure: Float? = nil) -> String {
        let name = shot.name + tag(structure)
        return seconds == seconds.rounded()
            ? String(format: "%@-%02.0fs.png", name, seconds)
            : String(format: "%@-%04.1fs.png", name, seconds)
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
        for shot in Self.shots where wanted?.contains(shot.name) ?? true {
            for structure in Self.structures {
                try write(shot, structure: structure, view: view, particles: particles, in: folder)
            }
        }
        try writeSheet(in: folder)
        for track in [Self.calm, Self.ambient, Self.hard] {
            try writeStructureSheet(track, in: folder)
        }
    }

    /// The frames of `shot` at a held `structure`, or the drawn one for nil.
    func write(
        _ shot: Shot, structure: Float?, view: ShapeOrganic.View?, particles: Int, in folder: URL
    ) throws {
        let manifest = try CorpusManifest.load()
        let hash = try FeatureCache.sourceHash()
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
        render.renderer.formEased.heldStructure = structure
        let frames = Dictionary(
            uniqueKeysWithValues: shot.seconds.map { (Int(($0 * Self.fps).rounded()), $0) })
        _ = try render.run(
            features: CorpusRender.heard(loaded.cache, framesPerSecond: Self.fps),
            framesPerSecond: Self.fps, last: frames.keys.max()!,
            draws: { frames[$0] != nil }, holds: { frames[$0] != nil },
            onHeld: { frame, _ in
                let seconds = try #require(frames[frame])
                let pixels = try render.pixels()
                let name = Self.file(shot, seconds, structure: structure)
                try FlockClipTests.writePNG(pixels, to: folder.appendingPathComponent(name))
                let shares = try MusicLegibilityTests.shares(of: render.target, render.renderer)
                let line = String(
                    format: "%@\t%.3f\t%.4f\t%.4f\t%.4f\t%.4f\t%.3f\n", name,
                    Fog.of(pixels: pixels, width: 1920, height: 1080), shares.white,
                    shares.lumaWhite, shares.lit, shares.pastel,
                    render.renderer.ceilingFrame.picture)
                try Self.append(line, to: folder.appendingPathComponent("stats.tsv"))
            })
        print(
            "NOTE17 \(shot.name)\(Self.tag(structure)) seed \(loaded.seed)"
                + " particles \(particles) drawn structure"
                + " \(render.renderer.director.looks.geometry.measures.structure)")
    }

    /// `sheet-<track>.png`: a row for each of the lattice's and the columns' shots on `track`
    /// at each structure.
    func writeStructureSheet(_ track: String, in folder: URL) throws {
        var rows: [[DropStills.Still]] = []
        for shot in Self.structured where shot.track == track {
            for structure in Self.structures {
                var row: [DropStills.Still] = []
                for seconds in shot.seconds {
                    let name = Self.file(shot, seconds, structure: structure)
                    let label = String(
                        format: "%@%@ %g s", shot.name, Self.tag(structure), seconds)
                    if let image = try Self.read(folder.appendingPathComponent(name)) {
                        row.append(DropStills.Still(label: label, image: image))
                    }
                }
                if !row.isEmpty { rows.append(row) }
            }
        }
        guard !rows.isEmpty else { return }
        try StillImage.writePNG(
            try DropStills().sheet(rows, title: "Note 17: the lattice and the columns on \(track)"),
            to: folder.appendingPathComponent("sheet-\(track).png", isDirectory: false))
    }

    /// `sheet.png`: a row a shot, each frame of the earlier run beside this run's.
    func writeSheet(in folder: URL) throws {
        let befores = (Self.environment["VISUALIZER_NOTE17_BEFORE"] ?? "")
            .split(separator: ",").map { URL(fileURLWithPath: String($0), isDirectory: true) }
        var rows: [[DropStills.Still]] = []
        // The pinned bends share a row.
        var pinnedRow: Int?
        for shot in Self.shots where !Self.structured.contains(where: { $0.name == shot.name }) {
            var row: [DropStills.Still] = []
            for seconds in shot.seconds {
                let name = Self.file(shot, seconds)
                let label = String(format: "%@ %g s", shot.name, seconds)
                for before in befores {
                    if let image = try Self.read(before.appendingPathComponent(name)) {
                        row.append(
                            DropStills.Still(
                                label: before.lastPathComponent + " " + label, image: image))
                    }
                }
                if let image = try Self.read(folder.appendingPathComponent(name)) {
                    row.append(
                        DropStills.Still(
                            label: folder.lastPathComponent + " " + label, image: image))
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

    /// `line` added to the end of `url`, which starts with a header if it is new.
    static func append(_ line: String, to url: URL) throws {
        if !FileManager.default.fileExists(atPath: url.path) {
            try "frame\tfog\twhite\tluma white\tlit\tpastel\texposure\n".write(
                to: url, atomically: true, encoding: .utf8)
        }
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(line.utf8))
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
