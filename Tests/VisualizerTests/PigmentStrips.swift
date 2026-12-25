import CoreGraphics
import Foundation
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// The pigments the particles hand on (plan entry 4ab B) as strips, opt-in:
/// `VISUALIZER_PIGMENT=<folder> ./scripts/test --filter '^VisualizerTests\.PigmentStrips/'`.
/// A strip a body and a run, from the same camera at the same moments. `_FORMS` holds the bodies,
/// `_RUNS` the lever's values, `_AT` the stills' seconds, `_SEEDS`, `_COUNT`, `_MAP` a
/// song's map in place of generated hard music and `_FROM` its first second,
/// `_PALETTE` a palette, `_DRAW` a scheme and `_CAMERA=1` the director's camera.
/// `_COST=1` times a step with and without them instead. Measures only.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_PIGMENT"] != nil),
    .serialized, .largeStack)
struct PigmentStrips {
    static let environment = ProcessInfo.processInfo.environment
    static func value(_ name: String) -> String? { environment["VISUALIZER_PIGMENT_\(name)"] }
    static func list(_ name: String, _ standard: String) -> [String] {
        (value(name) ?? standard).split(separator: ";").map(String.init)
    }
    static let fps = 60.0
    static let forms = list("FORMS", "ribbons;sphere")
    static let runs = list("RUNS", "0;1")
    static let at = list("AT", "10;25;40;55;70").compactMap { Double($0) }
    static let seeds = list("SEEDS", "7").compactMap { UInt32($0) }
    static let count = value("COUNT").flatMap(Int.init) ?? 1_000_000
    static let distance = value("DISTANCE").flatMap(Float.init) ?? 2.6
    static let (width, height) = (960, 540)

    /// What the pigments cost at 2M: the GPU's time for a step with them and without, a second of
    /// each in turn.
    @Test(.enabled(if: value("COST") != nil)) func theCost() async throws {
        try await FlockPipelines.accentsBuilt()
        let made = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: 2_000_000)
        made.follow(track: VisualizedTrack(title: "Hard", artist: nil, genre: "Techno"), seed: 7)
        var times: [Bool: [Double]] = [:]
        for frame in 0..<3000 {
            let runs = frame / 60 % 2 == 1
            made.directing = { $0.pigments.amount = runs ? 1 : 0 }
            let commands = try #require(made.makeCommandBuffer())
            made.encodeStep(
                features: DirectorTests.hard(Double(frame) / Self.fps), dt: Float(1 / Self.fps),
                on: commands)
            commands.commit()
            await commands.completed()
            guard frame >= 240, frame % 60 >= 3 else { continue }
            times[runs, default: []].append((commands.gpuEndTime - commands.gpuStartTime) * 1000)
        }
        for (runs, all) in times {
            let sorted = all.sorted()
            print(
                "pigment cost \(runs): \(all.count) steps, mean "
                    + "\(all.reduce(0, +) / Double(all.count)) ms, median "
                    + "\(sorted[all.count / 2]), p95 \(sorted[all.count * 95 / 100]), worst "
                    + "\(sorted[all.count - 1])")
        }
        #expect(times.count == 2)
    }

    @Test(.enabled(if: value("COST") == nil), arguments: forms, seeds) func draw(
        _ form: String, _ seed: UInt32
    ) async throws {
        try await FlockPipelines.accentsBuilt()
        let out = URL(fileURLWithPath: try #require(Self.environment["VISUALIZER_PIGMENT"]))
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let map = try Self.value("MAP").map {
            try PropertyListDecoder().decode(
                SongMap.self, from: Data(contentsOf: URL(fileURLWithPath: $0)))
        }
        let from = Self.value("FROM").flatMap(Double.init) ?? 0
        var rows: [[(CGImage, String)]] = []
        for run in Self.runs {
            var tuning = TuningValues()
            tuning[.inheritedColor] = try #require(Double(run))
            if form != "director" {
                for held in [Tune.macroEvents, .fieldTakeovers] { tuning[held] = 0 }
                tuning[.formation] = Double(
                    try #require(Formation.allCases.firstIndex { $0.rawValue == form }))
            }
            if let palette = Self.value("PALETTE") {
                tuning[.palette] = Double(
                    try #require(Palette.allCases.firstIndex { $0.rawValue == palette }))
            }
            if let draw = Self.value("DRAW").flatMap(Double.init) { tuning[.schemeDraw] = draw }
            let render = try CorpusRender(
                particles: Self.count,
                track: VisualizedTrack(title: "Strip", artist: "Test", genre: "Techno"),
                seed: seed, map: map, width: Self.width, height: Self.height, tuning: tuning)
            let made = render.renderer
            if Self.value("CAMERA") == nil {
                made.pinnedPose = ChainStrips.pose(at: Self.distance, from: .zero)
            }
            // Every part hands color on, so none is drawn without.
            if form != "director" {
                let amount = Float(run) ?? 0
                made.directing = { $0.pigments.amount = amount }
            }
            let held = Set(Self.at.map { Int(($0 * Self.fps).rounded()) })
            let last = (held.max() ?? 0) + 1
            var row: [(CGImage, String)] = []
            _ = try render.run(
                features: (0...last).map {
                    let seconds = from + Double($0) / Self.fps
                    return map.map { LocalTimeStrips.music($0, seconds) }
                        ?? DirectorTests.hard(seconds)
                },
                framesPerSecond: Self.fps, last: last,
                position: { from + Double($0) / Self.fps },
                draws: { frame in held.contains { frame <= $0 && frame > $0 - 20 } },
                holds: { held.contains($0) },
                onHeld: { frame, _ in
                    let look = made.director.looks.look
                    row.append(
                        (
                            try StillImage.image(
                                render.pixels(), width: Self.width, height: Self.height),
                            "\(run) \(from + Double(frame) / Self.fps) \(look.formation.rawValue) "
                                + "\(look.palette.rawValue) "
                                + (made.direction?.scheme?.description ?? "none")
                                + String(format: " %.1f", made.direction?.schemeShare ?? 0)
                        ))
                })
            rows.append(row)
        }
        let (wide, high) = (640, 360)
        let columns = Self.at.count
        let context = try StillImage.context(
            width: wide * columns, height: (high + 18) * rows.count)
        for (index, row) in rows.enumerated() {
            for (column, still) in row.enumerated() {
                let (x, y) = (column * wide, (rows.count - 1 - index) * (high + 18))
                context.draw(still.0, in: CGRect(x: x, y: y, width: wide, height: high))
                StillImage.label(still.1, in: context, x: CGFloat(x + 4), y: CGFloat(y + high + 4))
            }
        }
        try StillImage.writePNG(
            try #require(context.makeImage()),
            to: out.appendingPathComponent("\(form)-\(seed).png"))
    }
}
