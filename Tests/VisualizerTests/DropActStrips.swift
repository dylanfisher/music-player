import CoreGraphics
import Foundation
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// A drop's acts on the look that is there (ADR 0543) as stills, opt-in:
/// `VISUALIZER_DROPACT=<folder> ./scripts/test --filter '^VisualizerTests\.DropActStrips/'`.
/// Generated hard music with the director on and a formation held, an act fired after 10 s, two
/// bodies, 2M particles: a sheet from a beat before it to 3 s after, a frame each 117 ms, seen
/// from a medium camera that stands, `<body>-<act>.png`, and one from the director's own with a
/// view of the camera's, `<body>-<act>-<view>.png`. `VISUALIZER_DROPACT_BODIES` holds other
/// formations. `_COST` times a step with and without an act instead. Measures only.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_DROPACT"] != nil),
    .serialized, .largeStack)
struct DropActStrips {
    static let environment = ProcessInfo.processInfo.environment
    static let fps = 60.0
    static let (width, height) = (1280, 720)
    static let fires = 600
    static let bodies = (environment["VISUALIZER_DROPACT_BODIES"] ?? "sphere,ribbons")
        .split(separator: ",").map(String.init)
    /// How gentle the track is that the act comes on, 0 to 1 (`VISUALIZER_DROPACT_GENTLE`).
    static let gentle = environment["VISUALIZER_DROPACT_GENTLE"].flatMap(Float.init) ?? 0
    static let shown: [(DropActs.Act, DropActs.View?)] = [
        (.pull, nil), (.stretch, nil), (.push, nil), (.turn, nil), (.pull, .plunge),
        (.stretch, .pullBack), (.push, .swing), (.turn, .rise),
    ]

    /// An act and view as a drop of size 1 draws them, by the first draw that gives both.
    static func started(_ act: DropActs.Act, _ view: DropActs.View) throws -> DropActs {
        let map = FoundMap.map
        let drop = try #require(
            SongPlan(map: map, families: [], phraseBeats: 16).events.first { $0.isDrop })
        for seed in 1...4000 as ClosedRange<UInt32> {
            var (acts, random) = (DropActs(), SeededRandom(seed: seed))
            _ = acts.start(
                drop, DropActs.Moment(size: 1, spread: 0.5, calm: 0, gentle: gentle, beat: 0.43),
                at: 0,
                seed: seed, random: &random)
            if acts.act == act, acts.view == view { return acts }
        }
        throw VisualizerError(description: "no draw gives \(act) with \(view)")
    }

    @Test(.enabled(if: environment["VISUALIZER_DROPACT_COST"] == nil), arguments: bodies, 0..<8)
    func drawAnAct(_ body: String, _ index: Int) throws {
        let (act, view) = Self.shown[index]
        let out = URL(fileURLWithPath: try #require(Self.environment["VISUALIZER_DROPACT"]))
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        var tuning = TuningValues()
        for held in [Tune.macroEvents, .fieldTakeovers, .cannon, .ikebana, .directorComet] {
            tuning[held] = 0
        }
        tuning[.formation] = Double(
            try #require(Formation.allCases.firstIndex { $0.rawValue == body }))
        let render = try CorpusRender(
            particles: 2_000_000,
            track: VisualizedTrack(title: "Hard", artist: "Test", genre: "Techno"),
            seed: 7, map: nil, width: Self.width, height: Self.height, tuning: tuning)
        let made = render.renderer
        if view == nil { made.pinnedPose = ChainStrips.pose(at: 3, from: .zero) }
        var acts: DropActs?
        var bursts = false
        made.directing = { direction in
            acts?.step(&direction, dt: Float(1 / Self.fps))
            // The drop's burst, of the size a largest one has.
            if bursts {
                (direction.burst, direction.burstShock) = (
                    1.6, act != .pull && Self.gentle < DropActs.unshocked
                )
            }
            bursts = false
        }
        var stills: [(CGImage, String)] = []
        func isHeld(_ frame: Int) -> Bool {
            let since = frame - Self.fires
            return since >= -28 && since <= 182 && (since + 28) % 7 == 0
        }
        _ = try render.run(
            features: (0..<1000).map { DirectorTests.hard(Double($0) / Self.fps) },
            framesPerSecond: Self.fps, last: Self.fires + 183, draws: isHeld, holds: isHeld,
            onHeld: { frame, _ in
                let image = try StillImage.image(
                    try render.pixels(), width: Self.width, height: Self.height)
                let label = String(
                    format: "%@ %@ %+d ms %.2f", body, "\(act)", (frame - Self.fires) * 1000 / 60,
                    acts?.frame.amount ?? 0)
                stills.append((image, label))
            },
            onStep: { frame, _ in
                guard frame == Self.fires - 1 else { return }
                (acts, bursts) = (try Self.started(act, view ?? .none), true)
            })
        let name = view.map { "\(body)-\(act)-\($0)" } ?? "\(body)-\(act)"
        try DetonationStrips.write(stills, to: out.appendingPathComponent("\(name).png"))
    }

    /// What an act costs at 2M: the GPU's time for a step while one runs, and with none.
    @Test(.enabled(if: environment["VISUALIZER_DROPACT_COST"] != nil))
    func theCostOfAnAct() async throws {
        try await FlockPipelines.accentsBuilt()
        let made = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: 2_000_000)
        made.follow(track: VisualizedTrack(title: "Hard", artist: nil, genre: "Techno"), seed: 7)
        for held in [Tune.macroEvents, .directorComet, .cannon] { made.tuning[held] = 0 }
        var act = DropActs.Frame()
        (act.amount, act.before) = (1, 1)
        var times: [Bool: [Double]] = [:]
        for frame in 0..<1500 {
            // A second in each two, short enough that the act's own shape stays in both.
            let runs = frame / 60 % 2 == 1
            act.act = DropActs.Act(rawValue: frame / 120 % 4)!
            made.directing = { [act] in if runs { $0.dropAct = act } }
            let commands = try #require(made.makeCommandBuffer())
            made.encodeStep(
                features: DirectorTests.hard(Double(frame) / Self.fps), dt: Float(1 / Self.fps),
                on: commands)
            commands.commit()
            await commands.completed()
            guard frame >= 240 else { continue }
            times[runs, default: []].append((commands.gpuEndTime - commands.gpuStartTime) * 1000)
        }
        for (runs, all) in times {
            let sorted = all.sorted()
            print(
                "drop act cost, an act \(runs): \(all.count) steps, mean "
                    + "\(all.reduce(0, +) / Double(all.count)) ms, median "
                    + "\(sorted[all.count / 2]), p95 \(sorted[all.count * 95 / 100]), worst "
                    + "\(sorted[all.count - 1])")
        }
        #expect(times.count == 2)
    }
}

/// A map with one drop, for a drop to draw an act from.
private enum FoundMap {
    static let map: SongMap = {
        let frames = (0..<SongMap.frameCount(durationSeconds: 60)).map { index in
            let x: Float = (300..<325).contains(index) ? 0.1 : 0.95
            return SongMap.Frame(intensity: x, level: x, low: x, onsetRate: 8 * x)
        }
        return SongMap(
            durationSeconds: 60, frames: frames,
            beats: BeatGrid(firstSeconds: 0, beatSeconds: 0.5, count: 120, confidence: 0.8),
            sections: [
                SongSection(
                    startSeconds: 0, endSeconds: 60, kind: .main, intensity: 0.8, rise: 0,
                    dropRank: nil, arrivalRank: nil)
            ],
            character: SongCharacter(calm: 0.1, hardness: 0.6, drops: 0, pace: 0.7))
    }()
}
