import Foundation
import Testing

@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// Stills of a form and its field as one body (ADR 0282), opt-in:
/// `VISUALIZER_ONEBODY_STILLS=<folder> ./scripts/test --filter OneBodyStills`. The director on
/// with the formation fixed, as `OrganicStills` draws it, at 2 million particles and 1920 by
/// 1080, 12 s in: the helix and the wave terrain over calm music and over hard, and the sphere
/// over hard, each with the Form and Field lever at 0 and at 1, same seed and time. Writes each
/// frame full size and `sheet.png`, the lever at 0 above the lever at 1.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_ONEBODY_STILLS"] != nil),
    .serialized)
struct OneBodyStills {
    static let shown: [(Formation, String)] = [
        (.helix, "calm"), (.helix, "hard"), (.waveTerrain, "calm"), (.waveTerrain, "hard"),
        (.sphere, "hard"),
    ]
    static let seconds = 12.0

    @Test func writeTheStills() throws {
        let folder = URL(
            fileURLWithPath: try #require(
                ProcessInfo.processInfo.environment["VISUALIZER_ONEBODY_STILLS"]))
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let frame = Int((Self.seconds * OrganicStills.fps).rounded())
        var rows: [[DropStills.Still]] = []
        for lever in [0.0, 1.0] {
            var row: [DropStills.Still] = []
            for (formation, music) in Self.shown {
                try OrganicStills.render(
                    formation, music: music, until: Self.seconds, frames: [frame],
                    configure: { $0.tuning[.formAndField] = lever },
                    frame: { _, pixels in
                        let name = "\(formation.rawValue)-\(music)-lever\(Int(lever))"
                        try FlockClipTests.writePNG(
                            pixels, to: folder.appendingPathComponent(name + ".png"))
                        let image = try StillImage.image(
                            pixels, width: OrganicStills.width, height: OrganicStills.height)
                        row.append(
                            DropStills.Still(
                                label: name,
                                image: try StillImage.scaled(image, longEdge: DropStills.edge)))
                    })
            }
            rows.append(row)
        }
        try StillImage.writePNG(
            try DropStills().sheet(
                rows, title: "Form and field: lever 0 (top) against lever 1 (bottom), 12 s"),
            to: folder.appendingPathComponent("sheet.png", isDirectory: false))
    }
}
