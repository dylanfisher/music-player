import CoreGraphics
import Foundation
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// A chain of detonations (ADR 0540) as stills, opt-in: `VISUALIZER_DETONATION=<folder>
/// ./scripts/test --filter '^VisualizerTests\.DetonationStrips/'`. Generated hard music with the
/// director on and a formation held, a chain fired by hand after 10 s, two bodies and two seeds,
/// 2M particles: a sheet of frames through it seen from a medium camera and one from a close
/// one on the last pocket, `<body>-<seed>-<camera>.png`, and each frame alone beside it.
/// `VISUALIZER_DETONATION_EVERY` spaces the frames, `_BODIES` holds other formations and
/// `_LEVER` sets Chain Detonation. Measures only.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_DETONATION"] != nil),
    .serialized, .largeStack)
struct DetonationStrips {
    static let environment = ProcessInfo.processInfo.environment
    static let fps = 60.0
    static let (width, height) = (1280, 720)
    static let fires = 600
    static let bodies = (environment["VISUALIZER_DETONATION_BODIES"] ?? "sphere,ribbons")
        .split(separator: ",").map(String.init)
    static let every = environment["VISUALIZER_DETONATION_EVERY"].flatMap(Int.init) ?? 5
    static let last = environment["VISUALIZER_DETONATION_LAST"].flatMap(Int.init) ?? 200
    static let lever = environment["VISUALIZER_DETONATION_LEVER"].flatMap(Double.init) ?? 1

    @Test(arguments: bodies, [7, 21] as [UInt32]) func drawAChain(_ body: String, seed: UInt32)
        throws
    {
        let out = URL(fileURLWithPath: try #require(Self.environment["VISUALIZER_DETONATION"]))
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        var tuning = TuningValues()
        for held in [Tune.macroEvents, .fieldTakeovers, .cannon, .ikebana, .directorComet] {
            tuning[held] = 0
        }
        tuning[.chainDetonation] = Self.lever
        tuning[.formation] = Double(
            try #require(Formation.allCases.firstIndex { $0.rawValue == body }))
        let render = try CorpusRender(
            particles: 2_000_000,
            track: VisualizedTrack(title: "Hard", artist: "Test", genre: "Techno"),
            seed: seed, map: nil, width: Self.width, height: Self.height, tuning: tuning)
        let made = render.renderer
        let medium = ChainStrips.pose(at: 3, from: .zero)
        made.pinnedPose = medium
        var sheets: [String: [(CGImage, String)]] = [:]
        func isHeld(_ frame: Int) -> Bool {
            let since = frame - Self.fires
            return since >= 0 && since <= Self.last && since % Self.every == 0
        }
        func keep(_ camera: String, _ frame: Int) throws {
            let image = try StillImage.image(
                try render.pixels(), width: Self.width, height: Self.height)
            let state = made.detonation.pockets.map {
                String(
                    format: "%@%.0f/%.0f", $0.isLast ? "L" : "", 100 * $0.force.gather,
                    100 * $0.force.blast)
            }.joined(separator: " ")
            let label = "\(body) \(seed) +\((frame - Self.fires) * 1000 / 60) ms \(state)"
            try StillImage.writePNG(
                image, to: out.appendingPathComponent("\(body)-\(seed)-\(camera)-\(frame).png"))
            sheets[camera, default: []].append((image, label))
        }
        _ = try render.run(
            features: (0..<1000).map { DirectorTests.hard(Double($0) / Self.fps) },
            framesPerSecond: Self.fps, last: Self.fires + Self.last + 1, draws: isHeld,
            holds: isHeld,
            onHeld: { frame, _ in
                try keep("medium", frame)
                let places = made.detonation.pockets.compactMap {
                    made.swarmGrid.pockets.middle($0.place)
                }
                print("\(body) \(seed) \(frame): \(places) reach \(made.lastStep?.reach.x ?? 0)")
                made.pinnedPose = ChainStrips.pose(at: 1.3, from: places.last ?? .zero)
                let commands = try #require(made.makeCommandBuffer())
                made.encodeFrame(
                    into: render.target, features: .untapped, dt: 0, headroom: 1, on: commands)
                commands.commit()
                commands.waitUntilCompleted()
                try keep("close", frame)
                made.pinnedPose = medium
            },
            onStep: { frame, _ in
                if frame == Self.fires - 1 { made.fire(.detonation) }
            })
        for (camera, stills) in sheets {
            try Self.write(stills, to: out.appendingPathComponent("\(body)-\(seed)-\(camera).png"))
        }
    }

    /// What a chain costs at 2M: the GPU's time for a step while one runs, and before it, whole
    /// at 60 Hz. The two are of one flock, so the forces of the look are in both.
    @Test(.enabled(if: environment["VISUALIZER_DETONATION_COST"] != nil))
    func theCostOfAChain() async throws {
        try await FlockPipelines.accentsBuilt()
        let made = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: 2_000_000)
        made.follow(track: VisualizedTrack(title: "Hard", artist: nil, genre: "Techno"), seed: 7)
        for held in [Tune.macroEvents, .directorComet, .cannon] { made.tuning[held] = 0 }
        var times: [Bool: [Double]] = [:]
        for frame in 0..<1500 {
            if frame % 420 == 300 { made.fire(.detonation) }
            let commands = try #require(made.makeCommandBuffer())
            made.encodeStep(
                features: DirectorTests.hard(Double(frame) / Self.fps), dt: Float(1 / Self.fps),
                on: commands)
            commands.commit()
            await commands.completed()
            guard frame >= 200 else { continue }
            let runs = made.passesAfterSteer(try #require(made.lastStep)).contains(.detonation)
            times[runs, default: []].append((commands.gpuEndTime - commands.gpuStartTime) * 1000)
        }
        for (runs, all) in times {
            let sorted = all.sorted()
            print(
                "detonation cost, a chain \(runs): \(all.count) steps, mean "
                    + "\(all.reduce(0, +) / Double(all.count)) ms, median "
                    + "\(sorted[all.count / 2]), p95 \(sorted[all.count * 95 / 100]), worst "
                    + "\(sorted[all.count - 1])")
        }
        #expect(times.count == 2)
    }

    /// The stills, small, in rows of five, each with its label over it.
    static func write(_ stills: [(CGImage, String)], to url: URL) throws {
        let (columns, wide, high) = (5, 480, 270)
        let rows = (stills.count + columns - 1) / columns
        let context = try StillImage.context(width: wide * columns, height: (high + 18) * rows)
        for (index, still) in stills.enumerated() {
            let (x, y) = (index % columns * wide, (rows - 1 - index / columns) * (high + 18))
            context.draw(still.0, in: CGRect(x: x, y: y, width: wide, height: high))
            StillImage.label(still.1, in: context, x: CGFloat(x + 4), y: CGFloat(y + high + 4))
        }
        try StillImage.writePNG(try #require(context.makeImage()), to: url)
    }
}
