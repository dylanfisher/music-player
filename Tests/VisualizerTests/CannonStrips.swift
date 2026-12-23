import CoreGraphics
import Foundation
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// The cannon (ADR 0511) as stills, opt-in: `VISUALIZER_CANNON_STRIPS=<folder> ./scripts/test
/// --filter '^VisualizerTests\.CannonStrips'`. The generated hard music with the director on and
/// the look held to the rings, two seeds, each showing a cannon: a row of stills of the plain
/// rings, the barrel forming, the stream, four frames round a kick's slug and the plume later, in
/// `cannon-body-<seed>.png`, and with the swimmers through it in `cannon-swimmers-<seed>.png`.
/// `VISUALIZER_CANNON_LEVER=0` draws the same frames as plain rings. Measures only.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_CANNON_STRIPS"] != nil),
    .serialized, .largeStack)
struct CannonStrips {
    static let environment = ProcessInfo.processInfo.environment
    static let fps = 60.0
    static let (width, height) = (960, 540)
    static let begins = 10 * 60
    /// A slug of the hard music's kicks starts at this frame after the cannon does, about.
    static let slug = 900
    static let held: [Int: String] = [
        begins - 1: "rings", begins + 120: "forming", begins + 420: "stream",
        begins + slug: "slug 1", begins + slug + 9: "slug 2", begins + slug + 18: "slug 3",
        begins + slug + 27: "slug 4", begins + 1500: "plume",
    ]

    @Test(arguments: [false, true]) func drawTheCannon(swimmers: Bool) throws {
        let out = URL(fileURLWithPath: try #require(Self.environment["VISUALIZER_CANNON_STRIPS"]))
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let particles = Self.environment["VISUALIZER_CANNON_PARTICLES"].flatMap(Int.init) ?? 400_000
        let lever = Self.environment["VISUALIZER_CANNON_LEVER"].flatMap(Double.init) ?? 1
        let name = swimmers ? "cannon-swimmers" : "cannon-body"
        for seed: UInt32 in [7, 21] {
            var tuning = TuningValues()
            tuning[.cannon] = 0
            // Nothing that holds the whole flock, which would let the cannon go.
            tuning[.macroEvents] = 0
            tuning[.fieldTakeovers] = 0
            tuning[.formation] = Double(Formation.allCases.firstIndex(of: .rings)!)
            let render = try CorpusRender(
                particles: particles,
                track: VisualizedTrack(title: "Hard", artist: "Test", genre: "Techno"),
                seed: seed, map: nil, width: Self.width, height: Self.height, tuning: tuning)
            let features = (0..<3600).map { DirectorTests.hard(Double($0) / Self.fps) }
            var stills: [(CGImage, String)] = []
            _ = try render.run(
                features: features, framesPerSecond: Self.fps, last: Self.begins + 1501,
                draws: { Self.held[$0] != nil }, holds: { Self.held[$0] != nil },
                onHeld: { frame, _ in
                    let cannon = render.renderer.direction?.cannon ?? .init()
                    let slugs = cannon.slugs.map { String(format: "%.1f", $0.along) }
                    print("cannon \(seed) \(Self.held[frame]!): \(cannon.draw)")
                    stills.append(
                        (
                            try StillImage.image(
                                try render.pixels(), width: Self.width, height: Self.height),
                            String(
                                format: "seed %d %@, amount %.2f, voice %.2f, slugs %@, swim %.2f",
                                seed, Self.held[frame]!, cannon.amount, cannon.voice,
                                slugs.joined(separator: " "),
                                render.renderer.direction?.swimmers.share ?? 0)
                        ))
                },
                onStep: { frame, _ in
                    guard frame == Self.begins else { return }
                    render.renderer.director.cannon.always = true
                    render.renderer.director.cannon.pinnedSwimmers = swimmers
                    render.renderer.tuning[.cannon] = lever
                })
            try Self.write(stills, to: out.appendingPathComponent("\(name)-\(seed).png"))
        }
    }

    /// The stills in rows of two, each with its label over it.
    static func write(_ stills: [(CGImage, String)], to url: URL) throws {
        let line = height + 20
        let rows = (stills.count + 1) / 2
        let context = try StillImage.context(width: width * 2, height: line * rows)
        context.setFillColor(gray: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width * 2, height: line * rows))
        for (index, still) in stills.enumerated() {
            let (x, y) = (index % 2 * width, (rows - 1 - index / 2) * line)
            context.draw(still.0, in: CGRect(x: x, y: y, width: width, height: height))
            StillImage.label(still.1, in: context, x: CGFloat(x + 4), y: CGFloat(y + height + 5))
        }
        try StillImage.writePNG(try #require(context.makeImage()), to: url)
    }
}
