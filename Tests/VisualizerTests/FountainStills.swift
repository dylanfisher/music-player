import Foundation
import Testing

@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// Stills of the fountain's jets (ADR 0283), opt-in:
/// `VISUALIZER_FOUNTAIN_STILLS=<folder> ./scripts/test --filter FountainStills`. The director on
/// with the fountain held from the first frame, as `OrganicStills` draws it, seed 7, 2 million
/// particles at 1920 by 1080, with the Fountain Jet lever at 0 and at 1: over calm music 4, 12
/// and 20 s in, and 3 s after the look changes to ribbons at 20 s; over hard music 12 s in and
/// 0.2 s after the kick at 12.17 s. Writes each frame full size, `sheet.png`, the lever at 0
/// above the lever at 1, and `clip-hard.mov`, the first 9 s over hard music at the lever's 1.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_FOUNTAIN_STILLS"] != nil),
    .serialized)
struct FountainStills {
    /// The calm frames, in seconds, and when the look changes away.
    static let calm: [Double] = [4, 12, 20, 23]
    static let leaves = 20.0
    /// The hard frames: 12 s in, and 0.2 s after the 28th kick at 138 beats a minute
    /// (`DirectorTests.hard`).
    static let hard: [Double] = [12, 28 * 60 / 138 + 0.2]
    static let clipSeconds = 9.0

    static func index(_ seconds: Double) -> Int { Int((seconds * OrganicStills.fps).rounded()) }

    @Test func writeTheStills() throws {
        let folder = URL(
            fileURLWithPath: try #require(
                ProcessInfo.processInfo.environment["VISUALIZER_FOUNTAIN_STILLS"]))
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var rows: [[DropStills.Still]] = []
        for lever in [0.0, 1.0] {
            var row: [DropStills.Still] = []
            for (music, times) in [("calm", Self.calm), ("hard", Self.hard)] {
                let names = Dictionary(
                    uniqueKeysWithValues: times.enumerated().map { offset, seconds in
                        let moment =
                            music == "calm" && offset == 3
                            ? "leaving-3s"
                            : music == "hard" && offset == 1
                                ? "hit-0.2s" : "\(Int(seconds))s"
                        return (Self.index(seconds), "\(music)-\(moment)-lever\(Int(lever))")
                    })
                let clip =
                    music == "hard" && lever == 1
                    ? try ClipWriter(
                        url: folder.appendingPathComponent("clip-hard.mov", isDirectory: false),
                        format: .sdr, width: OrganicStills.width, height: OrganicStills.height,
                        framesPerSecond: 30, device: FlockRenderer.systemDevice(), audio: nil)
                    : nil
                try OrganicStills.render(
                    .fountain, music: music, until: times.max()!, frames: Set(names.keys),
                    configure: { $0.tuning[.fountainJet] = lever },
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
            }
            rows.append(row)
        }
        try StillImage.writePNG(
            try DropStills().sheet(
                rows,
                title: "Fountain jet: lever 0 (top) against lever 1 (bottom); calm 4, 12, 20 s, "
                    + "3 s after leaving; hard 12 s, 0.2 s after a kick"),
            to: folder.appendingPathComponent("sheet.png", isDirectory: false))
    }
}
