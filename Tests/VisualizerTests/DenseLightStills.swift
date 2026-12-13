import Foundation
import ImageIO
import Metal
import TestSupport
import Testing

@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// Stills of Dense Light (ADR 0285), opt-in:
/// `VISUALIZER_DENSE_STILLS=<folder> ./scripts/test --filter DenseLightStills`, and
/// `VISUALIZER_DENSE_MOMENTS` to draw some of the moments (comma-separated names) and
/// `VISUALIZER_DENSE_CEILING` to set White Ceiling (1 holds the exposure at 1). Each moment
/// as `OrganicStills` draws it, at 2 million particles and 1920 by 1080, with Dense Light at 0
/// and at its default: the frame at headroom 1, the second tone at 3.2 on it and at 8 on the
/// next. Each picture is divided by the flock's cap at its headroom, so the cap is white. Writes
/// each full size, `stats.tsv` with the share of the frame within 5% of the cap and the light
/// ceiling's exposure (`LightCeiling.Frame.picture`) at the frame, and
/// `sheet.png` of every moment the folder holds, a row each.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_DENSE_STILLS"] != nil),
    .serialized, .largeStack)
struct DenseLightStills {
    struct Moment {
        var name: String
        var formation: Formation
        var music: String
        var seed: UInt32
        var seconds: Double
    }

    static let moments = [
        Moment(name: "jet-calm-20s", formation: .fountain, music: "calm", seed: 13, seconds: 20),
        Moment(name: "jet-hard-12s", formation: .fountain, music: "hard", seed: 7, seconds: 12),
        Moment(name: "ribbons-hard-12s", formation: .ribbons, music: "hard", seed: 7, seconds: 12),
        Moment(name: "helix-hard-12s", formation: .helix, music: "hard", seed: 7, seconds: 12),
        Moment(name: "sphere-hard-12s", formation: .sphere, music: "hard", seed: 7, seconds: 12),
    ]
    static let headrooms: [Float] = [1, 3.2, 8]

    static func cap(_ headroom: Float) -> Float {
        let knee = FlockRenderer.knee(headroom: headroom, share: Float(Tune.knee.defaultValue))
        return min(headroom, knee + FlockRenderer.highlightRoom)
    }

    static func name(_ moment: String, dense: Double, headroom: Float) -> String {
        "\(moment)-dense\(dense == 0 ? "0" : "on")-h\(headroom)"
    }

    @Test func writeTheStills() async throws {
        try await FlockPipelines.accentsBuilt()
        let folder = URL(
            fileURLWithPath: try #require(
                ProcessInfo.processInfo.environment["VISUALIZER_DENSE_STILLS"]))
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let wanted = OrganicStills.list("VISUALIZER_DENSE_MOMENTS")
        var stats: [String] = []
        for moment in Self.moments where wanted?.contains(moment.name) ?? true {
            for dense in [0, Tune.denseLight.defaultValue] {
                stats += try Self.shoot(moment, dense: dense, into: folder)
            }
        }
        let statsURL = folder.appendingPathComponent("stats.tsv")
        let old =
            (try? String(contentsOf: statsURL, encoding: .utf8)) ?? "still\tnear cap\texposure\n"
        try (old + stats.map { $0 + "\n" }.joined()).write(
            to: statsURL, atomically: true, encoding: .utf8)
        var rows: [[DropStills.Still]] = []
        for moment in Self.moments {
            var row: [DropStills.Still] = []
            for headroom in Self.headrooms {
                for dense in [0, Tune.denseLight.defaultValue] {
                    let name = Self.name(moment.name, dense: dense, headroom: headroom)
                    let url = folder.appendingPathComponent(name + ".png")
                    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                        let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
                    else { continue }
                    row.append(
                        DropStills.Still(
                            label: name,
                            image: try StillImage.scaled(image, longEdge: DropStills.edge)))
                }
            }
            if !row.isEmpty { rows.append(row) }
        }
        try StillImage.writePNG(
            try DropStills().sheet(
                rows,
                title: "Dense Light 0 against on, at headroom 1, 3.2 and 8; each divided by the "
                    + "flock's cap"),
            to: folder.appendingPathComponent("sheet.png", isDirectory: false))
    }

    /// The moment drawn with Dense Light at `dense`, its pictures written into `folder`, and a
    /// line of `stats.tsv` for each.
    static func shoot(_ moment: Moment, dense: Double, into folder: URL) throws -> [String] {
        let index = Int((moment.seconds * OrganicStills.fps).rounded())
        var second: MTLTexture?
        var lines: [String] = []
        var exposure: Float = 1
        func write(_ pixels: [Float], headroom: Float) throws {
            let cap = Self.cap(headroom)
            var shown = pixels
            var near = 0
            for at in stride(from: 0, to: pixels.count, by: 4) {
                if max(pixels[at], pixels[at + 1], pixels[at + 2]) >= 0.95 * cap { near += 1 }
                for channel in 0..<3 { shown[at + channel] = pixels[at + channel] / cap }
            }
            let name = Self.name(moment.name, dense: dense, headroom: headroom)
            try StillImage.writePNG(
                try StillImage.image(
                    shown, width: OrganicStills.width, height: OrganicStills.height),
                to: folder.appendingPathComponent(name + ".png"))
            lines.append(
                name + "\t" + String(format: "%.3f%%", 100 * Float(near) / Float(pixels.count / 4))
                    + "\t" + String(format: "%.3f", exposure))
        }
        try OrganicStills.render(
            moment.formation, music: moment.music, seed: moment.seed,
            until: Double(index + 1) / OrganicStills.fps, frames: [],
            configure: {
                $0.tuning[.denseLight] = dense
                if let ceiling = ProcessInfo.processInfo.environment["VISUALIZER_DENSE_CEILING"] {
                    $0.tuning[.whiteCeiling] = Double(ceiling)!
                }
            },
            frame: { _, _ in },
            drawn: { drawn, renderer, target in
                if second == nil {
                    second = try renderer.makeTarget(
                        width: OrganicStills.width, height: OrganicStills.height)
                }
                let hdr = try #require(second)
                switch drawn {
                case index - 1:
                    renderer.secondTone = (hdr, Self.headrooms[1])
                case index:
                    exposure = renderer.ceilingFrame.picture
                    try write(try renderer.pixels(of: target), headroom: Self.headrooms[0])
                    try write(try renderer.pixels(of: hdr), headroom: Self.headrooms[1])
                    renderer.secondTone = (hdr, Self.headrooms[2])
                case index + 1:
                    try write(try renderer.pixels(of: hdr), headroom: Self.headrooms[2])
                    renderer.secondTone = nil
                default:
                    break
                }
            })
        return lines
    }
}
