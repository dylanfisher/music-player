import CoreGraphics
import Foundation
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// What hits leave in the flock (ADR 0551) as stills, opt-in:
/// `VISUALIZER_MEMORY=<folder> ./scripts/test --filter '^VisualizerTests\.ShapeMemoryStrips/'`.
/// 2M particles, the director on and a formation held, from a camera that stands. `drawTheMarks`
/// gives each kind of mark by hand and lets it heal, a row a kind, `marks-<body>.png`. `drawASong`
/// follows the map at `VISUALIZER_MEMORY_MAP` with made-up sound from its readings, a still 1.5 s
/// before each of its first drops, `<body>-<lever>.png`. `VISUALIZER_MEMORY_BODIES` holds others.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_MEMORY"] != nil),
    .serialized, .largeStack)
struct ShapeMemoryStrips {
    static let environment = ProcessInfo.processInfo.environment
    static let bodies = (environment["VISUALIZER_MEMORY_BODIES"] ?? "sphere,torus")
        .split(separator: ",").map(String.init)
    static let fps = 60.0

    private static func render(_ body: String, map: SongMap, _ lever: Double) throws
        -> (CorpusRender, URL)
    {
        let out = URL(fileURLWithPath: try #require(environment["VISUALIZER_MEMORY"]))
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        var tuning = TuningValues()
        tuning[.shapeMemory] = lever
        tuning[.fieldTakeovers] = 0
        tuning[.formation] = Double(
            try #require(Formation.allCases.firstIndex { $0.rawValue == body }))
        let render = try CorpusRender(
            particles: 2_000_000,
            track: VisualizedTrack(title: "Swells", artist: "Test", genre: "Techno"),
            seed: 7, map: map, width: MomentumStrips.width, height: MomentumStrips.height,
            tuning: tuning)
        render.renderer.pinnedPose = ChainStrips.pose(at: 2.3, from: .zero)
        return (render, out)
    }

    private static func sound(_ map: SongMap, frames: Int) -> [LiveFeatures] {
        (0..<frames).map { index in
            let at = Double(index) / fps
            let (now, next) = (map.frame(at: at), map.frame(at: at + SongMap.frameSeconds))
            let share = Float((at / SongMap.frameSeconds).truncatingRemainder(dividingBy: 1))
            let low = now.low + (next.low - now.low) * share
            let level = now.level + (next.level - now.level) * share
            var bands = SIMD16<Float>(repeating: 0.8 * level)
            for band in 0..<5 { bands[band] = low }
            return LiveFeatures(bands: bands, level: level, onsets: .zero, isTapped: true)
        }
    }

    private static func image(_ render: CorpusRender) throws -> CGImage {
        try StillImage.image(
            try render.pixels(), width: MomentumStrips.width, height: MomentumStrips.height)
    }

    @Test(arguments: bodies) func drawTheMarks(_ body: String) throws {
        let (render, out) = try Self.render(body, map: MomentumStrips.map, 0)
        let made = render.renderer
        // Each kind for 16 s, from the calm between two swells.
        let kinds = [ShapeMemoryFrame.Kind.dent, .tear, .piece]
        let starts = [15.0, 42.2, 69.4]
        let ages = [-0.1, 1, 3, 6, 9]
        let held = Dictionary(
            uniqueKeysWithValues: starts.flatMap { start in
                ages.map { (Int((start + $0) * Self.fps), $0) }
            })
        let last = held.keys.max()!
        var stills: [(CGImage, String)] = []
        _ = try render.run(
            features: Self.sound(MomentumStrips.map, frames: last + 1),
            framesPerSecond: Self.fps, last: last + 1, draws: { held[$0] != nil },
            holds: { held[$0] != nil },
            onHeld: { frame, _ in
                let mark = made.direction?.shapeMemory.marks[0]
                stills.append(
                    (
                        try Self.image(render),
                        String(
                            format: "%@ %.1f s deep %.2f", "\(mark?.kind ?? .dent)", held[frame]!,
                            mark?.depth ?? 0)
                    ))
            },
            onStep: { frame, _ in
                let at = Double(frame) / Self.fps
                var memory = ShapeMemoryFrame()
                for (index, kind) in kinds.enumerated() where at >= starts[index] {
                    let age = Float(at - starts[index])
                    guard age < 12 else { continue }
                    memory.marks[0].kind = kind
                    memory.marks[0].seed = Float(40 + index)
                    memory.marks[0].place = SIMD3(0.6, 0.25, 0.15) * (kind == .tear ? 0.5 : 1)
                    memory.marks[0].way =
                        kind == .tear ? SIMD3(-0.35, 0.93, 0.1) : SIMD3(0.9, 0.38, 0.2)
                    memory.marks[0].radius = [0.42, 0.8, 0.28][index]
                    memory.marks[0].depth = min(age / 0.3, 1) * exp(-age / 7)
                    memory.marks[0].before = memory.marks[0].depth
                    memory.marks[0].out = 0.5 * (1 - exp(-age / 2))
                }
                made.directing = { [memory] in $0.shapeMemory = memory }
            })
        try DetonationStrips.write(stills, to: out.appendingPathComponent("marks-\(body).png"))
    }

    @Test(.enabled(if: environment["VISUALIZER_MEMORY_MAP"] != nil), arguments: bodies, ["0", "1"])
    func drawASong(_ body: String, _ lever: String) throws {
        let map = try PropertyListDecoder().decode(
            SongMap.self,
            from: Data(
                contentsOf: URL(
                    fileURLWithPath: try #require(Self.environment["VISUALIZER_MEMORY_MAP"]))))
        let (render, out) = try Self.render(body, map: map, try #require(Double(lever)))
        let made = render.renderer
        let plan = SongPlan(map: map, families: [], phraseBeats: 16)
        let drops = plan.events.filter { $0.isDrop && $0.seconds > 8 }.prefix(20)
        let held = Set(drops.map { Int(($0.seconds - 1.5) * Self.fps) })
        let last = try #require(held.max())
        var stills: [(CGImage, String)] = []
        _ = try render.run(
            features: Self.sound(map, frames: last + 1), framesPerSecond: Self.fps,
            last: last + 1, draws: { held.contains($0) }, holds: { held.contains($0) },
            onHeld: { frame, _ in
                stills.append(
                    (
                        try Self.image(render),
                        String(format: "%.1f s ", Double(frame) / Self.fps)
                            + "\(made.direction?.shapeMemory ?? ShapeMemoryFrame())"
                    ))
            })
        for line in made.director.log.lines where line.contains("the shape:") {
            print("memory \(body) \(lever): \(line)")
        }
        try DetonationStrips.write(stills, to: out.appendingPathComponent("\(body)-\(lever).png"))
    }
}
