import CoreGraphics
import Foundation
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// The slam (ADR 0562) as stills, opt-in: `VISUALIZER_SLAM=<folder>
/// ./scripts/test --filter '^VisualizerTests\.SlamStrips/'`. Generated hard music with the director on
/// and a formation held, one fired by hand after 10 s, 2M particles, seen by a camera that stands:
/// `slam-<body>-<seed>.png`, and the same frames without it, `...-none.png`, which `_NONE=0` leaves
/// out. `_BODIES` and `_SEEDS` name others, `_EVERY` spaces the frames and `_LAST` ends them, and
/// `_DISTANCE` moves the camera. `_COST=1` times a step at 2M with and without one instead. Measures
/// only.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_SLAM"] != nil),
    .serialized, .largeStack)
struct SlamStrips {
    static let environment = ProcessInfo.processInfo.environment
    static func value(_ name: String) -> String? { environment["VISUALIZER_SLAM_\(name)"] }
    static func list(_ name: String, _ usual: String) -> [String] {
        (value(name) ?? usual).split(separator: ",").map(String.init)
    }
    static let fps = 60.0
    static let (width, height) = (1280, 720)
    static let fires = 600

    @Test(
        .enabled(if: value("COST") == nil),
        arguments: list("BODIES", "sphere,ribbons"))
    func drawASlam(_ body: String) throws {
        let out = URL(fileURLWithPath: try #require(Self.environment["VISUALIZER_SLAM"]))
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let every = Self.value("EVERY").flatMap(Int.init) ?? 9
        let last = Self.value("LAST").flatMap(Int.init) ?? 216
        for seed in Self.list("SEEDS", "7").compactMap({ UInt32($0) }) {
            for fires in Self.value("NONE") == "0" ? [true] : [true, false] {
                var tuning = TuningValues()
                for held in [Tune.macroEvents, .fieldTakeovers, .cannon, .ikebana, .directorComet] {
                    tuning[held] = 0
                }
                tuning[.formation] = Double(
                    try #require(Formation.allCases.firstIndex { $0.rawValue == body }))
                let render = try CorpusRender(
                    particles: 2_000_000,
                    track: VisualizedTrack(title: "Hard", artist: "Test", genre: "Techno"),
                    seed: seed, map: nil, width: Self.width, height: Self.height, tuning: tuning)
                let made = render.renderer
                made.pinnedPose = ChainStrips.pose(
                    at: Self.value("DISTANCE").flatMap(Float.init) ?? 3, from: .zero)
                var stills: [(CGImage, String)] = []
                func isHeld(_ frame: Int) -> Bool {
                    let since = frame - Self.fires
                    return since >= -1 && since <= last && (since + 1) % every == 0
                }
                _ = try render.run(
                    features: (0...(Self.fires + last)).map {
                        DirectorTests.hard(Double($0) / Self.fps)
                    },
                    framesPerSecond: Self.fps, last: Self.fires + last + 1, draws: isHeld,
                    holds: isHeld,
                    onHeld: { frame, _ in
                        let image = try StillImage.image(
                            try render.pixels(), width: Self.width, height: Self.height)
                        let label = String(
                            format: "slam %@ %d %+d ms %.2f", body, seed,
                            (frame - Self.fires) * 1000 / 60, made.director.impacts.amount)
                        stills.append((image, label))
                    },
                    onStep: { frame, _ in
                        guard fires, frame == Self.fires - 1 else { return }
                        made.fire(.slam)
                    })
                try DetonationStrips.write(
                    stills,
                    to: out.appendingPathComponent(
                        "slam-\(body)-\(seed)\(fires ? "" : "-none").png"))
            }
        }
    }

    /// What one costs at 2M: the GPU's time for a step under the director while it has the flock, and
    /// with none, half a second each in turn over one flock.
    @Test(.enabled(if: value("COST") != nil)) func theCost() async throws {
        try await FlockPipelines.accentsBuilt()
        let made = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: 2_000_000)
        for held in [Tune.macroEvents, .fieldTakeovers, .cannon, .directorComet] {
            made.tuning[held] = 0
        }
        made.follow(track: VisualizedTrack(title: "Hard", artist: nil, genre: "Techno"), seed: 7)
        var random = SeededRandom(seed: 3)
        var slam = Slam()
        slam.start(1, random: &random)
        for _ in 0..<10 { slam.step(lever: 1, dt: 1 / 60) }
        let kinds = ["none", "slam"]
        nonisolated(unsafe) var kind = 0
        made.directing = { [slam] in
            $0.slam = kind == 1 ? slam.frame : .init()
        }
        var times = [[Double]](repeating: [], count: kinds.count)
        for frame in 0..<3000 {
            kind = frame / 30 % kinds.count
            let commands = try #require(made.makeCommandBuffer())
            made.encodeStep(
                features: DirectorTests.hard(Double(frame) / Self.fps), dt: Float(1 / Self.fps),
                on: commands)
            commands.commit()
            await commands.completed()
            guard frame >= 300, frame % 30 >= 5 else { continue }
            times[kind].append((commands.gpuEndTime - commands.gpuStartTime) * 1000)
        }
        SceneStrips.tell(kinds, times)
    }
}
