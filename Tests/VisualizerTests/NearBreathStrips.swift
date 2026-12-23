import CoreGraphics
import Foundation
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// Near Breath (ADR 0517) as stills, opt-in: `VISUALIZER_NEAR_BREATH=<folder> ./scripts/test
/// --filter '^VisualizerTests\.NearBreathStrips'`. Generated calm music, the director on and the
/// formation held to three the camera comes close to, two seeds. Each `<name>-<seed>.png` has the
/// lever at 0 on the left and at 1 on the right, and a row for the particles together, apart and
/// together again in one breath from a close camera. Measures only.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_NEAR_BREATH"] != nil),
    .serialized, .largeStack)
struct NearBreathStrips {
    static let fps = 60.0

    @Test(arguments: [Formation.cells, .vortex, .torus]) func drawABreath(
        formation: Formation
    ) throws {
        let folder = ProcessInfo.processInfo.environment["VISUALIZER_NEAR_BREATH"]
        let out = URL(fileURLWithPath: try #require(folder))
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        for seed: UInt32 in [7, 21] {
            let breathing = try Self.stills(formation, seed: seed, lever: 1, at: nil)
            let still = try Self.stills(formation, seed: seed, lever: 0, at: breathing.frames)
            try CannonStrips.write(
                zip(still.images, breathing.images).flatMap { [$0, $1] },
                to: out.appendingPathComponent("\(formation.rawValue)-\(seed).png"))
        }
    }

    /// Three stills from the first breath after 30 s that is whole enough, or at `frames`.
    static func stills(
        _ formation: Formation, seed: UInt32, lever: Double, at frames: [Int]?
    ) throws -> (images: [(CGImage, String)], frames: [Int]) {
        var tuning = TuningValues()
        tuning[.nearBreath] = lever
        // Nothing that holds the whole flock.
        tuning[.macroEvents] = 0
        tuning[.fieldTakeovers] = 0
        tuning[.formation] = Double(Formation.allCases.firstIndex(of: formation)!)
        let render = try CorpusRender(
            particles: 400_000, track: OrganicStills.track("calm"), seed: seed, map: nil,
            width: CannonStrips.width, height: CannonStrips.height, tuning: tuning)
        let half = Int(NearBreath.freeSeconds / 2 * Float(fps))
        var first = frames?.first
        func isHeld(_ frame: Int) -> Bool {
            guard let first else { return false }
            return [first, first + half, first + 2 * half].contains(frame)
        }
        var images: [(CGImage, String)] = []
        var held: [Int] = []
        _ = try render.run(
            features: (0..<Int(100 * fps)).map { DirectorTests.ambient(Double($0) / fps) },
            framesPerSecond: fps, draws: isHeld, holds: isHeld,
            onHeld: { frame, _ in
                let made = render.renderer
                let direction = try #require(made.direction)
                held.append(frame)
                images.append(
                    (
                        try StillImage.image(
                            try render.pixels(), width: CannonStrips.width,
                            height: CannonStrips.height),
                        String(
                            format: "seed %d, %.1f s, lever %.0f: swell %.2f, distance %.2f,"
                                + " settle %.2f, loose %.2f, lit %.2f",
                            seed, Double(frame) / fps, lever, made.director.nearBreath.swell,
                            CameraFraming.distance(of: direction, base: made.tuning),
                            direction.ambience.settle, direction.shapeOrganic.a.z,
                            made.litShare ?? 0)
                    ))
            },
            onStep: { frame, _ in
                let breath = render.renderer.director.nearBreath
                if frame % 300 == 0, lever > 0 {
                    print(
                        "near breath \(formation.rawValue) \(seed) \(frame / 60) s \(breath.share)")
                }
                // The next breath's start, once it shows.
                if first == nil, frame > Int(30 * fps), breath.share > 0.6, breath.phase > 0.99 {
                    first = frame + 5
                }
            })
        return (images, held)
    }
}
