import CoreGraphics
import Foundation
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// Round 4's look and camera notes (item 23) as before-and-after strips, opt-in:
/// `VISUALIZER_ROUND4=<folder>
/// VISUALIZER_ROUND4_PASSAGES=<id>@<from>@<to>@<every>@<tune>@<value>;...
/// ./scripts/test --filter RoundFourStrips`. Each passage is its corpus track from its own
/// seed and map at 500k particles, 960 by 540 and 60 frames a second, run twice from the
/// track's start: once with `tune` (a `Tune` case's name) at 0, once at `value`, the rest at
/// their defaults. A frame each `every` seconds from `from` to `to`, to
/// `<tune>-<id>/off.png` and `on.png`, each labelled with its second.
/// `VISUALIZER_ROUND4_HOLD=<tune>=<value>,...` sets those panel values in both runs, such as
/// `formation=6` to hold the lattice.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_ROUND4"] != nil),
    .serialized, .largeStack)
struct RoundFourStrips {
    static let environment = ProcessInfo.processInfo.environment
    static let fps = 60.0
    static let columns = 6
    static let holds = (environment["VISUALIZER_ROUND4_HOLD"] ?? "").split(separator: ",")

    @Test func drawTheStrips() throws {
        let out = URL(fileURLWithPath: try #require(Self.environment["VISUALIZER_ROUND4"]))
        let manifest = try CorpusManifest.load()
        let hash = try FeatureCache.sourceHash()
        let passages = (Self.environment["VISUALIZER_ROUND4_PASSAGES"] ?? "").split(separator: ";")
        for passage in passages {
            let parts = passage.split(separator: "@").map(String.init)
            try #require(parts.count == 6, "\(passage)")
            let (id, from, to, every) = (
                parts[0], try #require(Double(parts[1])), try #require(Double(parts[2])),
                try #require(Double(parts[3]))
            )
            let tune = try #require(Tune.allCases.first { "\($0)" == parts[4] }, "\(parts[4])")
            let value = try #require(Double(parts[5]))
            let loaded = try CorpusRenderTests.load(try manifest.tracks([id])[0], hash: hash)
            let features = CorpusRender.heard(loaded.cache, framesPerSecond: Self.fps)
            let step = Int(every * Self.fps)
            let held = Set(
                stride(from: Int(from * Self.fps), through: Int(to * Self.fps), by: step))
            let folder = out.appendingPathComponent("\(parts[4])-\(id)", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            for (name, lever) in [("off", 0.0), ("on", value)] {
                var tuning = TuningValues()
                for held in Self.holds {
                    let pair = held.split(separator: "=").map(String.init)
                    let name = try #require(
                        Tune.allCases.first { "\($0)" == pair.first }, "\(held)")
                    tuning[name] = try #require(Double(pair[1]))
                }
                tuning[tune] = lever
                let render = try CorpusRender(
                    particles: 500_000, track: loaded.identity, seed: loaded.seed,
                    map: loaded.cache.map, width: 960, height: 540, tuning: tuning)
                var thumbs: [(frame: Int, image: CGImage)] = []
                _ = try render.run(
                    features: features, framesPerSecond: Self.fps, last: held.max()! + 1,
                    draws: { held.contains($0) }, holds: { held.contains($0) },
                    onHeld: { frame, _ in
                        let image = try StillImage.image(
                            try render.pixels(), width: 960, height: 540)
                        thumbs.append((frame, try StillImage.scaled(image, longEdge: 320)))
                    })
                try StillImage.writePNG(
                    try Self.sheet(thumbs), to: folder.appendingPathComponent("\(name).png"))
            }
        }
    }

    /// `thumbs` in rows of `columns`, each labelled with its second in the track.
    static func sheet(_ thumbs: [(frame: Int, image: CGImage)]) throws -> CGImage {
        let (w, h) = (thumbs[0].image.width, thumbs[0].image.height + 18)
        let rows = (thumbs.count + columns - 1) / columns
        let context = try StillImage.context(width: w * columns, height: h * rows)
        context.setFillColor(gray: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: w * columns, height: h * rows))
        for (index, thumb) in thumbs.enumerated() {
            let (column, row) = (index % columns, index / columns)
            let y = (rows - 1 - row) * h
            context.draw(
                thumb.image, in: CGRect(x: column * w, y: y, width: w, height: thumb.image.height))
            StillImage.label(
                String(format: "%.0f s", Double(thumb.frame) / fps), in: context,
                x: CGFloat(column * w + 4), y: CGFloat(y + thumb.image.height + 4))
        }
        return try #require(context.makeImage())
    }
}
