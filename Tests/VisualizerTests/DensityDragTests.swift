import CoreGraphics
import Foundation
import Metal
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// Density Drag (ADR 0477): the lever reaches the steer kernel's speeds. At 0 the kernel's
/// picture is the one before, held by `BoundOutlineHash` against the tip.
@Suite(.serialized, .largeStack)
struct DensityDragTests {
    /// The mean speed of the sparsest quarter of the particles, by the density each read in its
    /// last step, over the mean speed of the densest quarter, averaged over the run's last
    /// two seconds on the generated hard music, the director off so the lever is the panel's.
    static func spread(lever: Double) throws -> Double {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 16384)
        made.tuning[.director] = 0
        made.tuning[.densityDrag] = lever
        var shaping = AudioShaping()
        var ratios: [Double] = []
        for frame in 0..<360 {
            let features = shaping.features(
                live: DirectorTests.hard(Double(frame) / 60), mode: .live,
                smoothingSeconds: made.tuning[.audioSmoothing], dt: 1.0 / 60)
            let commands = try #require(made.makeCommandBuffer())
            made.encodeStep(features: features, dt: 1.0 / 60, on: commands)
            commands.commit()
            commands.waitUntilCompleted()
            guard frame >= 240, frame % 10 == 9 else { continue }
            let byDensity = try made.readVelocities().sorted { $0.w < $1.w }
            let quarter = byDensity.count / 4
            func meanSpeed(_ slice: ArraySlice<SIMD4<Float>>) -> Double {
                slice.reduce(0) { $0 + Double(simd_length(SIMD3($1.x, $1.y, $1.z))) }
                    / Double(slice.count)
            }
            ratios.append(
                meanSpeed(byDensity.prefix(quarter)) / meanSpeed(byDensity.suffix(quarter)))
        }
        return ratios.reduce(0, +) / Double(ratios.count)
    }

    /// At 1 a sparse particle runs much faster against a dense one than at 0. Measured: 1.09
    /// at 0 and 2.28 at 1 on an M5 Max.
    @Test func theLeverSpreadsSpeedsByDensity() throws {
        let (off, on) = (try Self.spread(lever: 0), try Self.spread(lever: 1))
        print("density drag: sparse over dense speed \(off) at 0, \(on) at 1")
        #expect(on > 1.5 * off)
    }
}

/// Density Drag as stills, opt-in: `VISUALIZER_DRAG_STILLS=<folder> ./scripts/test --filter
/// DensityDragStills`. The generated hard music for 20 s at 200k particles, the director on,
/// drawn at 960 by 540 every 4 s from 8 s, with Density Drag at 0 and at 1, in `drag-0.png` and
/// `drag-1.png` (one row of frames each). Measures only.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_DRAG_STILLS"] != nil),
    .serialized, .largeStack)
struct DensityDragStills {
    static let fps = 60.0
    static let held: Set<Int> = [480, 720, 960, 1199]

    @Test(arguments: [0.0, 1.0]) func drawTheDrag(_ lever: Double) throws {
        let folder = try #require(ProcessInfo.processInfo.environment["VISUALIZER_DRAG_STILLS"])
        let out = URL(fileURLWithPath: folder)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        var tuning = TuningValues()
        tuning[.director] = 1
        tuning[.densityDrag] = lever
        let (width, height) = (960, 540)
        let render = try CorpusRender(
            particles: 200_000,
            track: VisualizedTrack(title: "Hard", artist: "Test", genre: "Techno"), seed: 7,
            map: nil, width: width, height: height, tuning: tuning)
        let features = (0..<1200).map { DirectorTests.hard(Double($0) / Self.fps) }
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
            to: out.appendingPathComponent("drag-\(Int(lever)).png"))
    }
}
