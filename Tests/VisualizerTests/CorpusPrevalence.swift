import Foundation
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// The ball's prevalence over a corpus track (ADR 0276's body amendment): the track's whole
/// length stepped at a low frame rate with a small flock, a frame drawn small every
/// `secondsApart` and read for the ball figure, beside the formation then shown and the
/// mechanism the renderer's state names as the ball's source. A developer's tool, run through
/// `./scripts/visualizer-corpus prevalence`, not a test. Results in `<id>/prevalence/`.
/// `VISUALIZER_PREVALENCE_EDGE_BAND` holds Edge Band at a value, 0 for the bound's hard wall.
enum CorpusPrevalence {
    static let particles = 131_072
    static let framesPerSecond = 30.0
    static let secondsApart = 1.0
    /// The frame drawn is the size the descriptors read, so no reduction is needed.
    static let width = PictureDescriptors.width
    static let height = PictureDescriptors.height
    /// The camera counts as framing the flock's reach whole from this share of the floor's
    /// distance.
    static let floorShare: Float = 0.95
    /// At most this many of a track's balls are kept as images, evenly through its balls.
    static let imagesKept = 12
    /// The grid's guard, and the share of it past which a particle counts as on it (ADR 0346).
    static let guardRadius = FlockSpeedShaders.gridEdge * FlockSpace.gridHalfWidth
    static let guardShell: Float = 0.95

    /// The share of `renderer`'s flock on or just inside the grid's guard (ADR 0346).
    static func guardShare(_ renderer: FlockRenderer) throws -> Float {
        let points = try renderer.readPositions()
        let near = points.filter {
            simd_length(SIMD3($0.x, $0.y, $0.z)) > guardShell * guardRadius
        }.count
        return Float(near) / Float(max(points.count, 1))
    }

    /// What made a frame's form, from the renderer's state as it drew it.
    static func source(_ direction: Direction) -> String {
        let shape = direction.look.shape
        let shapes = shape.shapes
        if direction.macro.weight > 0.3 { return "macro-event (\(direction.macro.kind))" }
        if shape.takeover > 0.5 { return "takeover" }
        let field = shapes.organicFieldWeight
        let strongest = shapes.first.weight >= shapes.second.weight ? shapes.first : shapes.second
        if field >= 0.5, direction.shapeOrganic.a.x > 0 {
            return strongest.kind == .sphere
                ? "sphere field form" : "field form (\(strongest.kind))"
        }
        if strongest.weight >= 0.5 { return "shape of places (\(strongest.kind))" }
        if shape.cells >= 0.5 { return "cells look" }
        if shape.sheets + shape.lattice + shape.rings + shape.columns + shape.mirror >= 0.5 {
            return "older formation"
        }
        return "free flock"
    }

    /// The run of `loaded`, its samples and kept balls written under `folder`.
    static func run(_ loaded: CorpusRun.Loaded, folder: URL) throws -> (BallTally, Double) {
        let started = Date()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let render = try CorpusRender(
            particles: particles, track: loaded.identity, seed: loaded.seed, map: loaded.cache.map,
            width: width, height: height)
        // Edge Band held for a before and after of the bound's band (ADR 0346).
        if let band = ProcessInfo.processInfo.environment["VISUALIZER_PREVALENCE_EDGE_BAND"]
            .flatMap(Double.init)
        {
            render.renderer.tuning[.edgeBand] = band
        }
        let every = Int(secondsApart * framesPerSecond)
        let heard = CorpusRender.heard(loaded.cache, framesPerSecond: framesPerSecond)
        typealias State = (
            formation: String, source: String, floored: Bool, calm: Bool, fog: Double?,
            softness: Float, outside: Float, tier: String, guardShare: Float, band: Float
        )
        var states: [Int: State] = [:]
        var tally = BallTally()
        var images: [(Double, String, [Float])] = []
        _ = try render.run(
            features: heard, framesPerSecond: framesPerSecond, draws: { $0 % every == 0 },
            imageEvery: 1,
            onGrid: { grid in
                guard let state = states.removeValue(forKey: grid.frame), let image = grid.image
                else { return }
                let ball = Ball.of(pixels: image, width: width, height: height)
                tally.add(
                    BallTally.Sample(
                        seconds: grid.seconds, formation: state.formation, source: state.source,
                        floored: state.floored, ball: ball,
                        fog: Fog.of(pixels: image, width: width, height: height),
                        calm: state.calm, countFog: state.fog, boundSoftness: state.softness,
                        outside: state.outside, tier: state.tier, guardShare: state.guardShare,
                        band: state.band))
                if ball?.isBall == true { images.append((grid.seconds, state.source, image)) }
            },
            onStep: { frame, _ in
                guard frame % every == 0, let direction = render.renderer.direction else { return }
                let renderer = render.renderer
                var floored = false
                if let reach = renderer.cameraFloor.reach, let step = renderer.lastStep {
                    let least = CameraFloor.least(reach: reach, fieldOfView: direction.fieldOfView)
                    floored = step.viewProjection.columns.3.w >= floorShare * least
                }
                let trace = renderer.director.trace(direction)
                let tier = CameraTier(hardness: trace.traits.hardness, calm: trace.traits.calm)
                states[frame] = (
                    trace.formation.rawValue, source(direction),
                    floored, direction.ambience.calm >= 0.5, renderer.measuredFog.map(Double.init),
                    renderer.lastStep?.body.x ?? 0,
                    CameraFloor.outside(direction.look.shape, organic: direction.shapeOrganic),
                    "\(tier)", try guardShare(renderer), renderer.lastStep?.body.w ?? 0
                )
            })
        try tally.text().write(
            to: folder.appendingPathComponent("samples.tsv", isDirectory: false), atomically: true,
            encoding: .utf8)
        let stride = max(images.count / imagesKept, 1)
        for (index, kept) in images.enumerated() where index % stride == 0 {
            let name = String(
                format: "ball-%05.0fs-%@.png", kept.0,
                kept.1.replacingOccurrences(of: " ", with: "-"))
            try StillImage.writePNG(
                StillImage.image(kept.2, width: width, height: height),
                to: folder.appendingPathComponent(name, isDirectory: false))
        }
        return (tally, Date().timeIntervalSince(started))
    }
}
