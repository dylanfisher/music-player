import CoreGraphics
import Foundation
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// A body dividing (ADR 0509) as stills, opt-in: `VISUALIZER_SPLIT_STRIPS=<folder> ./scripts/test
/// --filter '^VisualizerTests\.CellSplitStrips'`. The generated calm signal with the director on
/// and the look held to the cells and to the sphere, two seeds each, a split drawn at the first
/// change of look past 12 s: a row of stills before it, at a quarter, half and three quarters of
/// it, as it ends, and once it has gathered or let go, in `split-<look>.png`, with the count of
/// dense bodies on each (`CellSplitBodies`). `VISUALIZER_SPLIT_LEVER=0` draws the same frames
/// with no split. Measures only.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_SPLIT_STRIPS"] != nil),
    .serialized, .largeStack)
struct CellSplitStrips {
    static let environment = ProcessInfo.processInfo.environment
    static let fps = 60.0
    static let (width, height) = (800, 450)
    static let begins = 12 * 60

    @Test(arguments: [Formation.cells, .sphere]) func drawTheSplit(_ formation: Formation) throws {
        let out = URL(fileURLWithPath: try #require(Self.environment["VISUALIZER_SPLIT_STRIPS"]))
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let particles = Self.environment["VISUALIZER_SPLIT_PARTICLES"].flatMap(Int.init) ?? 400_000
        let lever = Self.environment["VISUALIZER_SPLIT_LEVER"].flatMap(Double.init) ?? 1
        var rows: [[(CGImage, String)]] = []
        for seed: UInt32 in [7, 21] {
            var tuning = TuningValues()
            tuning[.cellSplit] = lever
            tuning[.formation] = Double(Formation.allCases.firstIndex(of: formation)!)
            tuning[.cameraMove] = Double(CameraMove.allCases.firstIndex(of: .orbit)!)
            let render = try CorpusRender(
                particles: particles,
                track: VisualizedTrack(title: "Calm", artist: "Test", genre: "Ambient"),
                seed: seed, map: nil, width: Self.width, height: Self.height, tuning: tuning)
            let features = (0..<7200).map { DirectorTests.ambient(Double($0) / Self.fps) }
            var held: [Int: String] = [Self.begins - 1: "before"]
            var row: [(CGImage, String)] = []
            _ = try render.run(
                features: features, framesPerSecond: Self.fps, last: 6600,
                draws: { held[$0] != nil }, holds: { held[$0] != nil },
                onHeld: { frame, _ in
                    let renderer = render.renderer
                    let bodies = CellSplitBodies.count(
                        try renderer.readPositions(), reach: renderer.lastStep?.reach.x ?? 1)
                    let split = renderer.direction?.cellSplit
                    let opens = (split?.cuts ?? []).map { String(format: "%.1f", $0.open) }
                    row.append(
                        (
                            try StillImage.image(
                                try render.pixels(), width: Self.width, height: Self.height),
                            "\(formation.rawValue) \(seed) \(held[frame]!) \(Int(Double(frame) / Self.fps))s, "
                                + "bodies \(bodies), cuts \(opens.joined(separator: " ")), swim "
                                + String(format: "%.2f", renderer.direction?.swimmers.share ?? 0)
                        ))
                },
                onStep: { frame, _ in
                    let renderer = render.renderer
                    guard frame == Self.begins else { return }
                    renderer.director.cellSplit = CellSplit()
                    renderer.director.cellSplit.always = true
                    // The stills are placed by the draw this step makes, the seed's alone.
                    let moment = CellSplit.Moment(
                        changes: renderer.director.looks.changes, seed: seed, body: 1, free: 1,
                        suit: 1, pace: renderer.director.shown.pace,
                        beat: renderer.director.clock.beatSeconds, axis: SIMD3(0, 0, 1), lever: 1)
                    guard let made = CellSplit.drawn(moment, always: true) else { return }
                    func at(_ seconds: Float) -> Int { frame + Int(Double(seconds) * Self.fps) }
                    for (share, name) in [
                        (Float(0.25), "quarter"), (0.5, "half"), (0.75, "three quarters"),
                        (1.05, "split"),
                    ] { held[at(share * made.seconds)] = name }
                    held[at(made.seconds + made.hold + 0.95 * made.back)] =
                        made.gathers ? "gathered" : "let go"
                    print(
                        "split \(formation.rawValue) \(seed): \(made.seconds) s, hold \(made.hold), "
                            + "back \(made.back), gathers \(made.gathers), cuts \(made.cuts.count)")
                })
            rows.append(row)
        }
        try Self.write(
            rows, to: out.appendingPathComponent("split-\(formation.rawValue).png"))
    }

    static func write(_ rows: [[(CGImage, String)]], to url: URL) throws {
        let columns = rows.map(\.count).max() ?? 1
        let line = height + 20
        let context = try StillImage.context(width: width * columns, height: line * rows.count)
        context.setFillColor(gray: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width * columns, height: line * rows.count))
        for (index, row) in rows.enumerated() {
            let y = (rows.count - 1 - index) * line
            for (column, still) in row.enumerated() {
                context.draw(
                    still.0, in: CGRect(x: column * width, y: y, width: width, height: height))
                StillImage.label(
                    still.1, in: context, x: CGFloat(column * width + 4), y: CGFloat(y + height + 5)
                )
            }
        }
        try StillImage.writePNG(try #require(context.makeImage()), to: url)
    }
}

/// What a split costs, opt-in: `VISUALIZER_SPLIT_COST=1 ./scripts/test --filter
/// '^VisualizerTests\.CellSplitCost'`. At 2 million particles in the cells look, half way
/// through a split and before any swimmer is out, blocks of 30 frames with the split and
/// without it in turn: the GPU time of the steer's encoder and of the held field. Measures only.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_SPLIT_COST"] != nil),
    .serialized, .largeStack)
struct CellSplitCost {
    @Test func timeAFrameWithASplitAndWithout() throws {
        let made = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: 2_000_000)
        made.tuning[.formation] = Double(Formation.allCases.firstIndex(of: .cells)!)
        made.tuning[.swimmers] = 0
        made.follow(track: VisualizedTrack(title: "Calm", artist: nil, genre: "Ambient"), seed: 7)
        var frame = 0
        func step(_ count: Int) throws {
            for _ in 0..<count {
                let commands = try #require(made.makeCommandBuffer())
                made.encodeStep(
                    features: DirectorTests.ambient(Double(frame) / 60), dt: 1 / 60, on: commands)
                commands.commit()
                commands.waitUntilCompleted()
                frame += 1
            }
        }
        try step(480)
        made.director.cellSplit = CellSplit()
        made.director.cellSplit.always = true
        try step(840)
        #expect(made.splitsBody)
        var times: [Bool: [String: [Double]]] = [true: [:], false: [:]]
        for block in 0..<12 {
            let on = block % 4 == 0 || block % 4 == 3
            let split = made.director.cellSplit
            made.tuning[.cellSplit] = on ? 1 : 0
            made.passTimes = PassTimes()
            try step(30)
            for (pass, seconds) in made.passTimes?.drain() ?? [:] {
                times[on]![pass, default: []] += seconds.dropFirst(5)
            }
            made.passTimes = nil
            made.tuning[.cellSplit] = 1
            if !on { made.director.cellSplit = split }
        }
        for (on, passes) in times {
            for pass in ["steer", "self held"] {
                let sorted = (passes[pass] ?? [0]).sorted().map { $0 * 1000 }
                print(
                    String(
                        format: "split %@, %@: mean %.2f ms, p95 %.2f, worst %.2f",
                        on ? "on" : "off", pass, sorted.reduce(0, +) / Double(sorted.count),
                        sorted[Int(Double(sorted.count - 1) * 0.95)], sorted.last!))
            }
        }
    }
}
