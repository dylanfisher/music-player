import Foundation
import Metal
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// Stills of the shapes for a person to judge the organic treatment by (ADR 0276): the director
/// on with the formation fixed, at 2 million particles and 1920 by 1080, over hard techno and
/// over ambient music, two frames 4 s apart so the motion shows; three showings of the helix,
/// the helix from among its strands, sheets from inside crisp and loose, and a takeover. It
/// runs only when `VISUALIZER_ORGANIC_STILLS` names the folder to write into;
/// `VISUALIZER_ORGANIC_SHAPES` narrows the stills (a shape's raw value, `helix-among`,
/// `sheets-inside-crisp`, `sheets-inside-loose`, `takeover`; comma-separated) and
/// `VISUALIZER_ORGANIC_MUSIC` the music. `VISUALIZER_ORGANIC_CLIP` also writes the helix over
/// hard music, a frame every 1/30 s for 4 s.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_ORGANIC_STILLS"] != nil),
    .serialized, .largeStack)
struct OrganicStills {
    static let environment = ProcessInfo.processInfo.environment
    static let width = 1920
    static let height = 1080
    static let fps = 60.0
    /// The frames written, in seconds.
    static let written: [Double] = [12, 16]

    static func list(_ key: String) -> Set<String>? {
        environment[key].map { Set($0.split(separator: ",").map(String.init)) }
    }

    /// The music, and the track the director hears it as.
    static let musics = ["hard", "calm"]

    static func track(_ music: String) -> VisualizedTrack {
        music == "hard"
            ? VisualizedTrack(title: "Hard", artist: "Test", genre: "Techno")
            : VisualizedTrack(title: "Calm", artist: "Test", genre: "Ambient")
    }

    static func source(_ music: String) -> (Double) -> LiveFeatures {
        if music == "hard" {
            return { DirectorTests.hard($0) }
        }
        return { DirectorTests.ambient($0) }
    }

    /// Draws `formation` over `music` at 2 million particles, handing `frame` each of
    /// `frames`' index and pixels, and `drawn` every frame's index, the renderer and the
    /// target once it is drawn.
    static func render(
        _ formation: Formation, music: String, seed: UInt32 = 7, until seconds: Double,
        frames: Set<Int>, configure: (FlockRenderer) -> Void = { _ in },
        frame: (Int, [Float]) throws -> Void, capture: (FlockUniforms) -> Void = { _ in },
        drawn: (Int, FlockRenderer, MTLTexture) throws -> Void = { _, _, _ in }
    ) throws {
        let renderer = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: 2_000_000)
        renderer.tuning[.formation] = Double(Formation.allCases.firstIndex(of: formation)!)
        renderer.follow(track: track(music), seed: seed)
        configure(renderer)
        let source = Self.source(music)
        let target = try renderer.makeTarget(width: width, height: height)
        var shaping = AudioShaping()
        for index in 0...Int(seconds * fps) {
            try autoreleasepool {
                let features = shaping.features(
                    live: source(Double(index) / fps), mode: .live, smoothingSeconds: 0,
                    dt: 1 / fps)
                let commands = try #require(renderer.makeCommandBuffer())
                renderer.encodeFrame(
                    into: target, features: features, dt: Float(1 / fps), headroom: 1,
                    on: commands)
                commands.commit()
                commands.waitUntilCompleted()
                if frames.contains(index) {
                    if let step = renderer.lastStep { capture(step) }
                    try frame(index, try renderer.pixels(of: target))
                }
                try drawn(index, renderer, target)
            }
        }
    }

    @Test func writeTheStills() throws {
        let folder = URL(
            fileURLWithPath: try #require(Self.environment["VISUALIZER_ORGANIC_STILLS"]))
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let shapes = Self.list("VISUALIZER_ORGANIC_SHAPES")
        let musics = Self.list("VISUALIZER_ORGANIC_MUSIC")
        func wanted(_ name: String) -> Bool { shapes?.contains(name) ?? true }
        func write(_ name: String) -> (Int, [Float]) throws -> Void {
            { _, pixels in
                try FlockClipTests.writePNG(pixels, to: folder.appendingPathComponent(name))
            }
        }
        let frames = Set(Self.written.map { Int(($0 * Self.fps).rounded()) })
        let first = Set([Int(Self.written[0] * Self.fps)])
        for formation in FlockShapeTests.shapes where wanted(formation.rawValue) {
            for music in Self.musics where musics?.contains(music) ?? true {
                try Self.render(
                    formation, music: music, until: Self.written.max()!, frames: frames,
                    frame: { index, pixels in
                        let name = String(
                            format: "%@-%@-%02.0fs.png", formation.rawValue, music,
                            Double(index) / Self.fps)
                        try FlockClipTests.writePNG(
                            pixels, to: folder.appendingPathComponent(name))
                    })
            }
        }
        // Three showings of the helix, each its own seed's draw, its prominence held low,
        // middle and high.
        for (seed, prominence) in [(UInt32(11), Float(0.15)), (12, 0.5), (13, 1)]
        where wanted("helix") {
            try Self.render(
                .helix, music: "hard", seed: seed, until: Self.written[0], frames: first,
                configure: { $0.steerUniforms = { $0.organicA.x = prominence } },
                frame: write(String(format: "helix-showing-%d-p%.2f.png", seed, prominence)))
        }
        // The helix from among its strands, looking along it.
        for music in Self.musics where wanted("helix-among") {
            try Self.render(
                .helix, music: music, until: Self.written[0], frames: first,
                configure: { $0.restingShapes.organic.heldView = .among },
                frame: write("helix-among-" + music + ".png"))
        }
        // Sheets seen from inside, held at the crisp end of a field's ranges and at the loose
        // end, and a takeover, which the treatment leaves alone.
        let fields: [(String, Formation, ((inout FlockUniforms) -> Void)?)] = [
            (
                "sheets-inside-crisp", .sheets,
                {
                    $0.organicA.z = 0
                    $0.organicA.w = 0
                    $0.organicB.x = 0
                    $0.organicB.z = 0
                    $0.organicC.x = 1
                }
            ),
            (
                "sheets-inside-loose", .sheets,
                {
                    $0.organicA.z = 0.12
                    $0.organicA.w = 0.3
                    $0.organicB.x = 0.6
                    $0.organicB.z = 0.2
                    $0.organicC.x = 0.7
                }
            ),
            ("takeover", .takeover, nil),
            // Cells (ADR 0259) beside a faint, a middling and a strong form: they should
            // still shed off its ragged edge at the first two.
            (
                "cells-p0.25", .helix,
                {
                    $0.organicA.x = 0.25
                    $0.cells = SIMD4(1, 0.5, 1, 1.4)
                }
            ),
            (
                "cells-p0.55", .helix,
                {
                    $0.organicA.x = 0.55
                    $0.cells = SIMD4(1, 0.5, 1, 1.4)
                }
            ),
            (
                "cells-p0.90", .helix,
                {
                    $0.organicA.x = 0.9
                    $0.cells = SIMD4(1, 0.5, 1, 1.4)
                }
            ),
        ]
        for (name, formation, set) in fields where wanted(name) {
            try Self.render(
                formation, music: "calm", until: Self.written[0], frames: first,
                configure: {
                    if formation == .sheets {
                        $0.tuning[.cameraMove] = Double(
                            CameraMove.allCases.firstIndex(of: .inside)!)
                    }
                    $0.steerUniforms = set
                }, frame: write(name + ".png"))
        }
        // Each field form on hard music from outside at the oblique view's radii, from inside
        // and, a helix, from among its strands; and on calm music its journey through one
        // showing, a frame every 5 s, named by the second and the camera's distance in the
        // form's radii. `framing-clip` also writes a galaxy's calm journey, 10 frames a second
        // from 10 s to 60 s.
        func radii(_ step: FlockUniforms) -> Float {
            step.viewProjection.columns.3.w / max(step.shapeWeights.z, 1e-3)
        }
        for formation in [Formation.helix, .galaxy, .sphere, .torus] where wanted("framing") {
            let views: [ShapeOrganic.View] =
                formation == .helix ? [.oblique, .inside, .among] : [.oblique, .inside]
            for view in views where musics?.contains("hard") ?? true {
                try Self.render(
                    formation, music: "hard", until: Self.written[0], frames: first,
                    configure: { $0.restingShapes.organic.heldView = view },
                    frame: write("framing-\(formation)-hard-\(view).png"))
            }
            guard musics?.contains("calm") ?? true else { continue }
            let strip = Set(stride(from: 5, through: 95, by: 5).map { Int(Double($0) * Self.fps) })
            var shown: Float = 0
            try Self.render(
                formation, music: "calm", until: 95, frames: strip,
                frame: { index, pixels in
                    let name = String(
                        format: "framing-%@-calm-%03.0fs-r%.2f.png", formation.rawValue,
                        Double(index) / Self.fps, shown)
                    try FlockClipTests.writePNG(pixels, to: folder.appendingPathComponent(name))
                }, capture: { shown = radii($0) })
        }
        if wanted("framing-clip") {
            let clip = folder.appendingPathComponent("clip-galaxy-calm", isDirectory: true)
            try FileManager.default.createDirectory(at: clip, withIntermediateDirectories: true)
            let frames = Set(stride(from: 10 * Int(Self.fps), through: 60 * Int(Self.fps), by: 6))
            try Self.render(
                .galaxy, music: "calm", until: 60, frames: frames,
                frame: { index, pixels in
                    let name = String(format: "frame-%03d.png", (index - 10 * Int(Self.fps)) / 6)
                    try FlockClipTests.writePNG(pixels, to: clip.appendingPathComponent(name))
                })
        }
        // The helix with the director off, from each view, so the camera is the view's.
        for view in ShapeOrganic.View.allCases where wanted("helix-rest") {
            let (renderer, target) = try ShapeLegibilityTests.shown(
                .helix, particles: 2_000_000, width: Self.width, height: Self.height,
                organic: true, configure: { $0.restingShapes.organic.heldView = view })
            try FlockClipTests.writePNG(
                try renderer.pixels(of: target),
                to: folder.appendingPathComponent("helix-rest-\(view).png"))
        }
        guard Self.environment["VISUALIZER_ORGANIC_CLIP"] != nil else { return }
        let clip = folder.appendingPathComponent("clip-helix-hard", isDirectory: true)
        try FileManager.default.createDirectory(at: clip, withIntermediateDirectories: true)
        let start = Int(Self.written[0] * Self.fps)
        try Self.render(
            .helix, music: "hard", until: Self.written[0] + 4,
            frames: Set(stride(from: start, through: start + 4 * Int(Self.fps), by: 2)),
            frame: { index, pixels in
                let name = String(format: "frame-%03d.png", (index - start) / 2)
                try FlockClipTests.writePNG(pixels, to: clip.appendingPathComponent(name))
            })
    }
}
