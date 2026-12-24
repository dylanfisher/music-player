import CoreGraphics
import Foundation
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// Each track's own colors (ADR 0567) as stills, opt-in:
/// `VISUALIZER_SCHEMES=<folder> ./scripts/test --filter '^VisualizerTests\.ColorSchemeStrips/'`.
/// Eight seeds, each with a genre and a palette, on a dense body and one of strands, 500k
/// particles, Color Schemes at 0 above 1: `<body>.png`, and the shares of the colored light by
/// twelfths of the hue wheel printed. `drawAChange` follows one track across a change of section.
/// Measures only.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_SCHEMES"] != nil),
    .serialized, .largeStack)
struct ColorSchemeStrips {
    static let environment = ProcessInfo.processInfo.environment
    static let bodies = (environment["VISUALIZER_SCHEMES_BODIES"] ?? "sphere,ribbons")
        .split(separator: ",").map(String.init)
    static let fps = 60.0
    static let (width, height) = (960, 540)
    /// The seed, the genre and the palette of each track.
    static let tracks: [(seed: UInt32, genre: String, palette: Palette)] = [
        (1, "Techno", .shadows), (4, "Ambient", .hues), (7, "Drum & Bass", .complement),
        (11, "House", .heading), (16, "Jazz", .triad), (22, "Industrial", .ember),
        (27, "Classical", .duotone), (39, "Trance", .tracer),
    ]

    private static func folder() throws -> URL {
        let out = URL(fileURLWithPath: try #require(environment["VISUALIZER_SCHEMES"]))
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        return out
    }

    private static func render(
        _ track: (seed: UInt32, genre: String, palette: Palette), _ body: String, _ lever: Double,
        map: SongMap? = nil
    ) throws -> CorpusRender {
        var tuning = TuningValues()
        tuning[.colorSchemes] = lever
        // `VISUALIZER_SCHEMES_DRAW` holds one, as 0.93 every hue.
        tuning[.schemeDraw] = environment["VISUALIZER_SCHEMES_DRAW"].flatMap(Double.init) ?? 0
        tuning[.palette] = Double(Palette.allCases.firstIndex(of: track.palette)!)
        tuning[.formation] = Double(
            try #require(Formation.allCases.firstIndex { $0.rawValue == body }))
        let render = try CorpusRender(
            particles: 500_000,
            track: VisualizedTrack(title: "Schemes", artist: "Test", genre: track.genre),
            seed: track.seed, map: map, width: width, height: height, tuning: tuning)
        render.renderer.pinnedPose = ChainStrips.pose(at: 1.7, from: .zero)
        return render
    }

    /// Adds the light `pixels` hold of each twelfth of the wheel, red's the first, by how colored
    /// it is.
    private static func count(_ pixels: [Float], into shares: inout [Double]) {
        for index in stride(from: 0, to: pixels.count, by: 16) {
            let color = SIMD3(pixels[index], pixels[index + 1], pixels[index + 2])
            let coded = [color.x, color.y, color.z].map { pow(min(max($0, 0), 1), 1 / 2.2) }
            let gap = coded.max()! - coded.min()!
            guard gap > 0.1 else { continue }
            shares[Int((ColorScheme.wheelHue(color) * 12).rounded()) % 12] += Double(gap)
        }
    }

    @Test(arguments: bodies) func drawTheTracks(_ body: String) throws {
        let out = try Self.folder()
        var stills: [(CGImage, String)] = []
        for half in 0..<2 {
            for lever in [0.0, 1] {
                for track in Self.tracks[(4 * half)..<(4 * half + 4)] {
                    var shares = [Double](repeating: 0, count: 12)
                    let render = try Self.render(track, body, lever)
                    let isCalm = ["Ambient", "Classical", "Jazz"].contains(track.genre)
                    let last = 560
                    _ = try render.run(
                        features: (0...last).map {
                            isCalm
                                ? DirectorTests.ambient(Double($0) / Self.fps)
                                : DirectorTests.hard(Double($0) / Self.fps)
                        },
                        framesPerSecond: Self.fps, last: last + 1, draws: { $0 > last - 20 },
                        holds: { $0 == last },
                        onHeld: { _, _ in
                            let pixels = try render.pixels()
                            Self.count(pixels, into: &shares)
                            let scheme = render.renderer.direction?.scheme?.description ?? "old"
                            stills.append(
                                (
                                    try StillImage.image(
                                        pixels, width: Self.width, height: Self.height),
                                    "\(track.seed) \(track.genre) \(track.palette.rawValue) \(scheme)"
                                ))
                        },
                        onStep: { _, _ in })
                    let total = max(shares.reduce(0, +), 1)
                    print(
                        "hues \(body) \(lever) \(track.seed) \(Int(total)):",
                        shares.map { String(format: "%.0f", 100 * $0 / total) }.joined(
                            separator: " "))
                }
            }
        }
        try Self.write(stills, columns: 4, to: out.appendingPathComponent("\(body).png"))
    }

    /// One track across a change of section, its look the director's own, a still a second.
    @Test func drawAChange() throws {
        let out = try Self.folder()
        let map = SongMap(
            durationSeconds: 60,
            frames: (0..<SongMap.frameCount(durationSeconds: 60)).map { index in
                let loud = Double(index) / SongMap.framesPerSecond >= 12
                return SongMap.Frame(
                    intensity: loud ? 0.9 : 0.3, level: loud ? 0.95 : 0.5, low: loud ? 0.8 : 0.3,
                    onsetRate: loud ? 8 : 3)
            },
            beats: nil,
            sections: [
                SongSection(
                    startSeconds: 0, endSeconds: 12, kind: .intro, intensity: 0.3, rise: 0,
                    dropRank: nil, arrivalRank: nil),
                SongSection(
                    startSeconds: 12, endSeconds: 60, kind: .main, intensity: 0.9, rise: 0.6,
                    dropRank: nil, arrivalRank: nil),
            ],
            character: SongCharacter(calm: 0.1, hardness: 0.6, drops: 0.4, pace: 0.6))
        let track = (seed: UInt32(16), genre: "House", palette: Palette.director)
        let render = try Self.render(track, "director", 1, map: map)
        let held = Set((8..<18).map { $0 * 60 })
        var stills: [(CGImage, String)] = []
        _ = try render.run(
            features: (0...1080).map { DirectorTests.hard(Double($0) / Self.fps) },
            framesPerSecond: Self.fps, last: 1081, draws: { $0 > 460 },
            holds: { held.contains($0) },
            onHeld: { frame, _ in
                let look = render.renderer.director.looks.look
                stills.append(
                    (
                        try StillImage.image(
                            render.pixels(), width: Self.width, height: Self.height),
                        "\(frame / 60) s \(look.formation.rawValue) \(look.palette.rawValue) "
                            + (render.renderer.director.leadVoice.lead(of: .hue)?.label ?? "none")
                            + String(
                                format: " %.0f°", (render.renderer.direction?.baseHue ?? 0) * 360)
                    ))
            },
            onStep: { _, _ in })
        try Self.write(stills, columns: 5, to: out.appendingPathComponent("change.png"))
    }

    private static func write(_ stills: [(CGImage, String)], columns: Int, to url: URL) throws {
        let (wide, high) = (480, 270)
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
