import Foundation
import Testing

@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// Stills of the fountain's jets (ADR 0283), opt-in:
/// `VISUALIZER_FOUNTAIN_STILLS=<folder> ./scripts/test --filter FountainStills`. The director on
/// with the fountain held from the first frame, as `OrganicStills` draws it, 2 million particles
/// at 1920 by 1080, the Fountain Jet lever at 1. Seed 7 over calm music 4, 12 and 20 s in and
/// 3 s after the look changes to ribbons at 20 s, and over hard music 12 s in and 0.2 and 0.5 s
/// after the kick at 12.17 s; then three showings' draws (`FountainJets`), each from the first
/// seed that draws it, over hard music at 12 s and calm at 20 s. Writes each frame full size,
/// `sheet.png`, and `clip-hard.mov`, the first 9 s of seed 7 over hard music.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_FOUNTAIN_STILLS"] != nil),
    .serialized)
struct FountainStills {
    /// The calm frames, in seconds, and when the look changes away.
    static let calm: [Double] = [4, 12, 20, 23]
    static let leaves = 20.0
    /// The hard frames: 12 s in, and 0.2 and 0.5 s after the 28th kick at 138 beats a minute
    /// (`DirectorTests.hard`).
    static let kick = 28 * 60 / 138.0
    static let hard: [Double] = [12, kick + 0.2, kick + 0.5]
    static let clipSeconds = 9.0

    /// The draws shown, named, each with the test that picks a seed's first draw for it.
    static let styles: [(String, @Sendable (FountainJets.Draw) -> Bool)] = [
        ("extreme", { $0.power >= 1.25 && $0.collimation >= 0.8 && abs($0.balance) == 1 }),
        ("weak-wide", { $0.power <= 0.5 && $0.collimation <= 0.2 }),
        ("lopsided", { abs($0.balance) <= 0.4 && $0.power >= 0.9 }),
    ]

    static func index(_ seconds: Double) -> Int { Int((seconds * OrganicStills.fps).rounded()) }

    /// The first seed whose first showing draws a `style`.
    static func seed(_ style: (FountainJets.Draw) -> Bool) throws -> UInt32 {
        try #require(
            (UInt32(1)...20_000).first { seed in
                var jets = FountainJets(seed: seed)
                jets.draw()
                return style(jets.drawn)
            })
    }

    @Test func writeTheStills() throws {
        let folder = URL(
            fileURLWithPath: try #require(
                ProcessInfo.processInfo.environment["VISUALIZER_FOUNTAIN_STILLS"]))
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var rows: [[DropStills.Still]] = []
        func shoot(
            _ music: String, seed: UInt32, _ named: [(Double, String)], clip: ClipWriter? = nil
        ) throws -> [DropStills.Still] {
            var row: [DropStills.Still] = []
            let names = Dictionary(uniqueKeysWithValues: named.map { (Self.index($0.0), $0.1) })
            try OrganicStills.render(
                .fountain, music: music, seed: seed, until: named.map(\.0).max()!,
                frames: Set(names.keys),
                configure: { $0.tuning[.fountainJet] = 1 },
                frame: { index, pixels in
                    let name = try #require(names[index])
                    try FlockClipTests.writePNG(
                        pixels, to: folder.appendingPathComponent(name + ".png"))
                    let image = try StillImage.image(
                        pixels, width: OrganicStills.width, height: OrganicStills.height)
                    row.append(
                        DropStills.Still(
                            label: name,
                            image: try StillImage.scaled(image, longEdge: DropStills.edge)))
                },
                drawn: { index, renderer, target in
                    if music == "calm", index == Self.index(Self.leaves) {
                        renderer.tuning[.formation] = Double(
                            Formation.allCases.firstIndex(of: .ribbons)!)
                    }
                    guard let clip, index % 2 == 0, index <= Self.index(Self.clipSeconds)
                    else { return }
                    let commands = try #require(renderer.makeCommandBuffer())
                    let encoded = try clip.encode(target, index: index / 2, on: commands)
                    commands.commit()
                    commands.waitUntilCompleted()
                    try clip.append(encoded)
                    if index == Self.index(Self.clipSeconds) { try clip.finish() }
                })
            return row
        }
        rows.append(
            try shoot(
                "calm", seed: 7,
                [(4, "calm-4s"), (12, "calm-12s"), (20, "calm-20s"), (23, "calm-leaving-3s")]))
        let clip = try ClipWriter(
            url: folder.appendingPathComponent("clip-hard.mov", isDirectory: false),
            format: .sdr, width: OrganicStills.width, height: OrganicStills.height,
            framesPerSecond: 30, device: FlockRenderer.systemDevice(), audio: nil)
        rows.append(
            try shoot(
                "hard", seed: 7,
                [
                    (Self.hard[0], "hard-12s"), (Self.hard[1], "hard-hit-0.2s"),
                    (Self.hard[2], "hard-hit-0.5s"),
                ], clip: clip))
        var styled: [DropStills.Still] = []
        for (name, style) in Self.styles {
            let seed = try Self.seed(style)
            var jets = FountainJets(seed: seed)
            jets.draw()
            print("FOUNTAIN STYLE \(name) seed \(seed) \(jets.drawn)")
            styled += try shoot("hard", seed: seed, [(12, "\(name)-seed\(seed)-hard-12s")])
            styled += try shoot("calm", seed: seed, [(20, "\(name)-seed\(seed)-calm-20s")])
        }
        rows.append(styled)
        try StillImage.writePNG(
            try DropStills().sheet(
                rows,
                title: "Fountain jet, lever 1: seed 7 calm 4, 12, 20 s, leaving; hard 12 s, "
                    + "0.2 and 0.5 s after a kick; three draws, hard 12 s and calm 20 s"),
            to: folder.appendingPathComponent("sheet.png", isDirectory: false))
    }
}
