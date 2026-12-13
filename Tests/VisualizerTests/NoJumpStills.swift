import Foundation
import ImageIO
import TestSupport
import Testing

@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// Strips of the moments a shape's weight used to jump in a frame (rule 4), opt-in:
/// `VISUALIZER_NOJUMP_STILLS=<folder> VISUALIZER_NOJUMP_LABEL=before|after ./scripts/test
/// --filter NoJumpStills`, run once on the code before a fix and once after. The director on
/// over hard music with the formation fixed from the panel, as `OrganicStills` draws it, at
/// 200,000 particles and 1920 by 1080, seed 7. Each run writes its frames full size and as
/// thumbnails under its label, and a sheet of every label's row it finds in the folder.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_NOJUMP_STILLS"] != nil),
    .serialized, .largeStack)
struct NoJumpStills {
    static let environment = ProcessInfo.processInfo.environment
    static let particles = 200_000
    static let labels = ["before", "after"]

    /// The shapes in a frame's uniforms and their weights.
    static func weights(_ step: FlockUniforms) -> [ShapeKind: Float] {
        var weights: [ShapeKind: Float] = [:]
        for (kind, weight) in [
            (step.shapeKinds.x, step.shapeWeights.x), (step.shapeKinds.z, step.shapeWeights.y),
        ] {
            if let kind = ShapeKind(rawValue: Int(kind)), kind != .none, weight > 0 {
                weights[kind, default: 0] += weight
            }
        }
        return weights
    }

    /// The weights as shares of `full`, a whole shape's.
    static func describe(_ weights: [ShapeKind: Float], full: Float) -> String {
        weights.sorted { $0.key.rawValue < $1.key.rawValue }
            .map { String(format: "%@ %.2f", "\($0.key)", $0.value / full) }
            .joined(separator: ", ")
    }

    /// Draws hard music at seed 7 for `frames` frames with `formation` fixed, calling `each`
    /// after each frame with its index, its uniforms and the renderer, whose pixels it may
    /// read, and which it may hand another formation.
    static func render(
        _ formation: Formation, frames: Int,
        each: (Int, FlockUniforms, FlockRenderer, () throws -> [Float]) throws -> Void
    ) throws {
        let renderer = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: particles)
        renderer.tuning[.formation] = Double(Formation.allCases.firstIndex(of: formation)!)
        renderer.follow(track: OrganicStills.track("hard"), seed: 7)
        let source = OrganicStills.source("hard")
        let target = try renderer.makeTarget(
            width: OrganicStills.width, height: OrganicStills.height)
        var shaping = AudioShaping()
        for index in 0..<frames {
            try autoreleasepool {
                let features = shaping.features(
                    live: source(Double(index) / OrganicStills.fps), mode: .live,
                    smoothingSeconds: 0, dt: 1 / OrganicStills.fps)
                let commands = try #require(renderer.makeCommandBuffer())
                renderer.encodeFrame(
                    into: target, features: features, dt: Float(1 / OrganicStills.fps),
                    headroom: 1, on: commands)
                commands.commit()
                commands.waitUntilCompleted()
                let step = try #require(renderer.lastStep)
                try each(index, step, renderer) { try renderer.pixels(of: target) }
            }
        }
    }

    static func fix(_ renderer: FlockRenderer, _ formation: Formation) {
        renderer.tuning[.formation] = Double(Formation.allCases.firstIndex(of: formation)!)
    }

    /// Writes `stills` full size and as thumbnails under `name` and this run's label, then the
    /// sheet of every label's row found in `folder`.
    static func write(
        _ stills: [(label: String, pixels: [Float])], name: String, title: String
    ) throws {
        let folder = URL(
            fileURLWithPath: try #require(environment["VISUALIZER_NOJUMP_STILLS"]))
        let run = try #require(environment["VISUALIZER_NOJUMP_LABEL"])
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var captions: [String] = []
        for (index, still) in stills.enumerated() {
            let file = String(format: "%@-%@-%02d", name, run, index)
            try FlockClipTests.writePNG(
                still.pixels, to: folder.appendingPathComponent(file + ".png"))
            let image = try StillImage.image(
                still.pixels, width: OrganicStills.width, height: OrganicStills.height)
            try StillImage.writePNG(
                try StillImage.scaled(image, longEdge: DropStills.edge),
                to: folder.appendingPathComponent(file + "-thumb.png"))
            captions.append(still.label)
        }
        try captions.joined(separator: "\n").write(
            to: folder.appendingPathComponent("\(name)-\(run).txt"), atomically: true,
            encoding: .utf8)
        var rows: [[DropStills.Still]] = []
        for label in labels {
            let text = folder.appendingPathComponent("\(name)-\(label).txt")
            guard let lines = try? String(contentsOf: text, encoding: .utf8) else { continue }
            rows.append(
                try lines.split(separator: "\n").enumerated().map { index, caption in
                    let url = folder.appendingPathComponent(
                        String(format: "%@-%@-%02d-thumb.png", name, label, index))
                    let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
                    return DropStills.Still(
                        label: "\(label): \(caption)",
                        image: try #require(CGImageSourceCreateImageAtIndex(source, 0, nil)))
                })
        }
        try StillImage.writePNG(
            try DropStills().sheet(rows, title: title),
            to: folder.appendingPathComponent("\(name)-sheet.png", isDirectory: false))
    }

    /// A helix eases to a torus knot from the panel at 6 s, and half a bar later to a
    /// galaxy: six frames from three before the frame the weaker old shape left the two
    /// slots (found on the code that drops it, or `VISUALIZER_NOJUMP_FRAME`).
    @Test func aThirdShapeLeavingTheBlend() throws {
        let (knotAt, galaxyAt) = (360, 360 + 52)
        var given = Self.environment["VISUALIZER_NOJUMP_FRAME"].flatMap(Int.init)
        var kept: [(index: Int, label: String, pixels: [Float])] = []
        var last: [ShapeKind: Float] = [:]
        var full: Float = 1
        try Self.render(.helix, frames: galaxyAt + 400) { index, step, renderer, pixels in
            if index == knotAt - 1 {
                full = Self.weights(step)[.helix] ?? 1
                Self.fix(renderer, .torusKnot)
            }
            if index == galaxyAt - 1 { Self.fix(renderer, .galaxy) }
            let now = Self.weights(step)
            guard index >= galaxyAt else { return }
            if given == nil, last.contains(where: { now[$0.key] == nil && $0.value > 0.05 }) {
                given = index
                print(
                    "NoJumpStills: a shape left at frame \(index), \(Self.describe(last, full: full))"
                )
            }
            last = now
            if let at = given, index > at + 2 || index < at - 3 { return }
            kept.append((index, "\(index) \(Self.describe(now, full: full))", try pixels()))
            if given == nil { kept = Array(kept.suffix(3)) }
        }
        let at = try #require(given, "no shape left the blend")
        let stills = kept.filter { $0.index >= at - 3 && $0.index <= at + 2 }
        try Self.write(
            stills.map { ($0.label, $0.pixels) }, name: "third-shape",
            title: "Helix to torus knot, then galaxy half a bar on: frames \(at - 3) to \(at + 2)")
    }

    /// Ribbons for 6 s, then rain from the panel (the fountain's variant 0, as
    /// `MusicLegibilityTests.rainStreaksDown` shows it): eight consecutive frames from three
    /// before the frame its weight passes 0.5, where every held particle below the bottom used
    /// to re-enter at the top at once (`shapeWrap`).
    @Test func rainsReEntryAcrossItsFadeIn() throws {
        let switchAt = 360
        let fountain = Float(ShapeKind.fountain.rawValue)
        var crossed: Int?
        var kept: [(label: String, pixels: [Float])] = []
        try Self.render(.ribbons, frames: switchAt + 180) { index, step, renderer, pixels in
            if index == switchAt - 1 {
                Self.fix(renderer, .fountain)
                renderer.steerUniforms = { u in
                    if u.shapeKinds.x == fountain { u.shapeKinds.y = 0 }
                    if u.shapeKinds.z == fountain { u.shapeKinds.w = 0 }
                }
            }
            guard index >= switchAt else { return }
            if crossed == nil, step.shapeLook.w >= 0.5 { crossed = index }
            if let at = crossed, index > at + 4 { return }
            kept.append((String(format: "%d weight %.2f", index, step.shapeLook.w), try pixels()))
            if crossed == nil { kept = Array(kept.suffix(3)) }
        }
        let at = try #require(crossed, "rain's weight never passed 0.5")
        print("NoJumpStills: rain's weight passed 0.5 at frame \(at)")
        try Self.write(
            kept, name: "rain-reentry",
            title: "Ribbons to rain at 6 s: frames \(at - 3) to \(at + 4), weight passing 0.5")
    }

    /// A torus knot's first retie after 4 s, interrupted by a change to a galaxy from the
    /// panel: the galaxy waits for the retie to finish, then rises (`ShapeDrive.riseRate`).
    /// Sixteen frames 0.1 s apart from the galaxy's first frame with weight.
    @Test func aShapeArrivingAfterARetie() throws {
        let knot = Float(ShapeKind.torusKnot.rawValue)
        var (switched, first): (Int?, Int?) = (nil, nil)
        var full: Float = 1
        var stills: [(label: String, pixels: [Float])] = []
        try Self.render(.torusKnot, frames: 1800) { index, step, renderer, pixels in
            let now = Self.weights(step)
            if switched == nil, index > 240, step.shapeKinds.x == knot, step.shapeKinds.z == knot {
                (switched, full) = (index, step.shapeWeights.x + step.shapeWeights.y)
                Self.fix(renderer, .galaxy)
            }
            if switched != nil, first == nil, now[.galaxy] != nil { first = index }
            guard let first, (index - first) % 6 == 0, index - first <= 90 else { return }
            let seconds = Double(index - first) / OrganicStills.fps
            stills.append(
                (String(format: "%.1f s %@", seconds, Self.describe(now, full: full)), try pixels())
            )
        }
        let at = try #require(first, "no retie was interrupted")
        print("NoJumpStills: retie interrupted at frame \(switched!), galaxy from frame \(at)")
        try Self.write(
            stills, name: "arriving",
            title: "Torus knot retie interrupted by a galaxy: from frame \(at), every 0.1 s")
    }
}
