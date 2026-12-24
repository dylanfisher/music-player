import CoreGraphics
import Foundation
import Metal
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// The bound's outline (`BoundOutline`), opt-in: `VISUALIZER_BOUND_HASH=1 ./scripts/test --filter
/// BoundOutlineHash`. Prints a hash of every particle's position and light, every 50 frames over
/// 600, of 16k particles with the director on, on calm and on hard music, so a build with Bound
/// Outline at 0 can be held against one without it, bit for bit, on this Mac's GPU. Measures
/// only.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_BOUND_HASH"] != nil),
    .serialized, .largeStack)
struct BoundOutlineHash {
    @Test(arguments: ["calm", "hard"]) func hashThePositions(_ name: String) throws {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 16384)
        made.tuning[.director] = 1
        made.tuning[.boundOutline] = 0
        made.tuning[.escapeStrands] = 0
        made.tuning[.largerWorld] = 0
        made.tuning[.edgePatches] = 0
        made.tuning[.riftPunch] = 0
        var shaping = AudioShaping()
        var line = "bound hash \(name):"
        for frame in 0..<600 {
            let seconds = Double(frame) / 60
            let live = name == "calm" ? DirectorTests.ambient(seconds) : DirectorTests.hard(seconds)
            let features = shaping.features(
                live: live, mode: .live, smoothingSeconds: made.tuning[.audioSmoothing],
                dt: 1.0 / 60)
            let commands = try #require(made.makeCommandBuffer())
            made.encodeStep(features: features, dt: 1.0 / 60, on: commands)
            commands.commit()
            commands.waitUntilCompleted()
            if frame % 50 == 49 {
                line += String(
                    format: " %016llx/%016llx", PopulationsHash.hash(try made.readPositions()),
                    PopulationsHash.hash(try made.readLights()))
            }
        }
        print(line)
    }
}

/// The bound's outline as stills, opt-in: `VISUALIZER_BOUND_STILLS=<folder> ./scripts/test
/// --filter BoundOutlineStills`. The generated calm signal for 30 s at 200k particles, the
/// director on, drawn at 960 by 540 every 5 s from 10 s, with Bound Outline at 0 and at 1, in
/// `outline-0.png` and `outline-1.png` (one row of frames each). Measures only.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_BOUND_STILLS"] != nil),
    .serialized, .largeStack)
struct BoundOutlineStills {
    static let fps = 60.0
    static let held: Set<Int> = [600, 900, 1200, 1500, 1799]

    @Test(arguments: [0.0, 1.0]) func drawTheBound(_ lever: Double) throws {
        let folder = try #require(ProcessInfo.processInfo.environment["VISUALIZER_BOUND_STILLS"])
        let out = URL(fileURLWithPath: folder)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        var tuning = TuningValues()
        tuning[.director] = 1
        tuning[.boundOutline] = lever
        let (width, height) = (960, 540)
        let render = try CorpusRender(
            particles: 200_000,
            track: VisualizedTrack(title: "Calm", artist: "Test", genre: "Ambient"), seed: 7,
            map: nil, width: width, height: height, tuning: tuning)
        let features = (0..<1800).map { DirectorTests.ambient(Double($0) / Self.fps) }
        var frames: [CGImage] = []
        _ = try render.run(
            features: features, framesPerSecond: Self.fps, draws: { Self.held.contains($0) },
            holds: { Self.held.contains($0) },
            onHeld: { _, _ in
                frames.append(
                    try StillImage.image(try render.pixels(), width: width, height: height))
            })
        let context = try StillImage.context(width: width * frames.count, height: height)
        for (index, frame) in frames.enumerated() {
            context.draw(frame, in: CGRect(x: index * width, y: 0, width: width, height: height))
        }
        try StillImage.writePNG(
            try #require(context.makeImage()),
            to: out.appendingPathComponent("outline-\(Int(lever)).png"))
    }
}
