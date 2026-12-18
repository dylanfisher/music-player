import CoreGraphics
import Foundation
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// The stereo image shown (ADR 0444) in motion, as blind pairs, opt-in:
/// `VISUALIZER_STEREO_SHOW=<folder> VISUALIZER_STEREO_SHOW_PASSAGES=<id>@<second>@<kind>;...
/// ./scripts/test --filter StereoShowStrips`. Each passage is its corpus track from its own
/// seed and map, drawn twice at 2M particles, 960 by 540 and 60 frames a second, from the
/// track's start: once with the three levers of ADR 0444 at 0, once with `kind`'s at 1 and the
/// others at 0 (`light`, `tone`, `hits`, or `all` for all three). A strip of every fourth
/// frame over the 2 s from the second, the whole frame, so a side that moves shows over time.
/// In the folder, `pair-N/A-strip.png` and `B-strip.png`, the sides by a random draw,
/// `pair-N/what.txt` (the track, the second and the kind, not the sides), `key.txt` (the
/// sides, appended), and `measures.txt` (appended): the lit edge p99 (ADR 0400) and fog (ADR
/// 0273) over the 2 s, a frame in 6, and the GPU's time for each frame drawn from a second
/// before. Pairs are numbered on from those in the folder.
///
/// `sides` in place of a kind measures why a wide mix darkens under Stereo Pulls the Sides
/// (ADR 0322) instead: the run at 0 and at 1, each frame in 30 over the 2 s, the share of the
/// particles inside the camera's frame, the flock's middle and its spread along the camera's
/// right in radii, the frame's mean light and its lit share, to `sides.txt`. Measures only.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_STEREO_SHOW"] != nil),
    .serialized, .largeStack)
struct StereoShowStrips {
    static let environment = ProcessInfo.processInfo.environment
    static let fps = 60.0
    static let seconds = 2.0
    static let every = 4
    static let columns = 5
    static let levers: [Tune] = [.stereoLight, .stereoTone, .stereoHits]

    struct Passage {
        var id: String
        var second: Double
        var kind: String
    }

    struct Side {
        var thumbs: [(frame: Int, image: CGImage)] = []
        var sharpness = 0.0
        var fog = 0.0
        var count = 0
        var gpu: [Double] = []
        var sides: [String] = []
    }

    static var passages: [Passage] {
        get throws {
            try (environment["VISUALIZER_STEREO_SHOW_PASSAGES"] ?? "").split(separator: ";").map {
                let parts = $0.split(separator: "@").map(String.init)
                try #require(parts.count == 3, "\($0)")
                return Passage(id: parts[0], second: try #require(Double(parts[1])), kind: parts[2])
            }
        }
    }

    @Test func drawThePairs() throws {
        let out = URL(fileURLWithPath: try #require(Self.environment["VISUALIZER_STEREO_SHOW"]))
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let manifest = try CorpusManifest.load()
        let hash = try FeatureCache.sourceHash()
        let existing = (try? FileManager.default.contentsOfDirectory(atPath: out.path)) ?? []
        var number = existing.filter { $0.hasPrefix("pair-") }.count
        var key = ""
        var measures = ""
        var sides = ""
        for passage in try Self.passages {
            let loaded = try CorpusRenderTests.load(
                try manifest.tracks([passage.id])[0], hash: hash)
            let features = CorpusRender.heard(loaded.cache, framesPerSecond: Self.fps)
            let start = Int(passage.second * Self.fps)
            let end = start + Int(Self.seconds * Self.fps)
            let strip = Set(stride(from: start, to: end, by: Self.every))
            let measured = Set(stride(from: start, to: end, by: 6))
            let sampled = Set(stride(from: start, to: end, by: 30))
            func run(_ on: Bool) throws -> Side {
                var tuning = TuningValues()
                for lever in Self.levers {
                    tuning[lever] =
                        on
                            && (passage.kind == "all"
                                || "\(lever)".lowercased().hasSuffix(passage.kind))
                        ? 1 : 0
                }
                if passage.kind == "sides" { tuning[.stereoSides] = on ? 1 : 0 }
                let render = try CorpusRender(
                    particles: 2_000_000, track: loaded.identity, seed: loaded.seed,
                    map: loaded.cache.map, width: 960, height: 540, tuning: tuning)
                var side = Side()
                _ = try render.run(
                    features: features, framesPerSecond: Self.fps, last: end,
                    draws: { $0 >= start - Int(Self.fps) },
                    holds: {
                        passage.kind == "sides"
                            ? sampled.contains($0) : strip.contains($0) || measured.contains($0)
                    },
                    onGrid: { side.gpu.append($0.gpuMilliseconds) },
                    onHeld: { frame, _ in
                        if passage.kind == "sides" {
                            side.sides.append(try Self.framing(render, frame: frame, on: on))
                            return
                        }
                        if strip.contains(frame) {
                            let image = try StillImage.image(
                                try render.pixels(), width: 960, height: 540)
                            side.thumbs.append((frame, try StillImage.scaled(image, longEdge: 384)))
                        }
                        if measured.contains(frame) {
                            let image = try render.reducedImage()
                            let (w, h) = (PictureDescriptors.width, PictureDescriptors.height)
                            side.sharpness +=
                                PictureDescriptors(pixels: image, width: w, height: h).sharpness
                            side.fog += Fog.of(pixels: image, width: w, height: h)
                            side.count += 1
                        }
                    })
                return side
            }
            let before = try run(false)
            let after = try run(true)
            let what = String(format: "%@ at %.1f s, %@", passage.id, passage.second, passage.kind)
            if passage.kind == "sides" {
                sides += what + "\n" + (before.sides + after.sides).joined(separator: "\n") + "\n"
                continue
            }
            // Each strip holds its own run's frames, one each fourth frame over the window.
            for side in [before, after] {
                #expect(side.thumbs.map(\.frame) == strip.sorted(), "\(what)")
            }
            number += 1
            let pair = out.appendingPathComponent("pair-\(number)", isDirectory: true)
            try FileManager.default.createDirectory(at: pair, withIntermediateDirectories: true)
            let afterIsA = Bool.random()
            for (name, side) in [
                ("A", afterIsA ? after : before), ("B", afterIsA ? before : after),
            ] {
                try StillImage.writePNG(
                    try Self.sheet(side.thumbs, start: start),
                    to: pair.appendingPathComponent("\(name)-strip.png"))
            }
            key +=
                "pair-\(number) (\(what)): A is \(afterIsA ? "on" : "off (lever 0)"), B is "
                + "\(afterIsA ? "off (lever 0)" : "on")\n"
            try (what + ". Every fourth frame at 60 fps over 2 s, the whole frame.\n").write(
                to: pair.appendingPathComponent("what.txt"), atomically: true, encoding: .utf8)
            for (label, side) in [("off", before), ("on", after)] {
                let sorted = side.gpu.sorted()
                measures += String(
                    format:
                        "pair-%d %@ %@: lit edge p99 %.4f, fog %.4f (%d frames); "
                        + "GPU ms mean %.2f, p95 %.2f, worst %.2f over %d frames\n",
                    number, what, label, side.sharpness / Double(max(side.count, 1)),
                    side.fog / Double(max(side.count, 1)), side.count,
                    sorted.reduce(0, +) / Double(max(sorted.count, 1)),
                    sorted.isEmpty ? 0 : sorted[Int(Double(sorted.count - 1) * 0.95)],
                    sorted.last ?? 0, sorted.count)
            }
        }
        func append(_ text: String, to name: String) throws {
            guard !text.isEmpty else { return }
            let url = out.appendingPathComponent(name)
            let kept = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
            try (kept + text).write(to: url, atomically: true, encoding: .utf8)
        }
        try append(key, to: "key.txt")
        try append(measures, to: "measures.txt")
        try append(sides, to: "sides.txt")
        print(measures + sides)
    }

    /// Where the flock sits against the camera's framing at `frame`: the share of particles
    /// inside the frame, their middle and spread along the camera's right in radii, and the
    /// frame's mean light and lit share.
    static func framing(_ render: CorpusRender, frame: Int, on: Bool) throws -> String {
        let uniforms = try #require(render.renderer.lastStep)
        let right = render.renderer.cameraRight
        let positions = try render.renderer.readPositions()
        var inside = 0
        var (sum, squares) = (0.0, 0.0)
        for position in positions {
            let clip = uniforms.viewProjection * SIMD4(position.x, position.y, position.z, 1)
            if clip.w > 0, abs(clip.x) <= clip.w, abs(clip.y) <= clip.w { inside += 1 }
            let along = Double(simd_dot(SIMD3(position.x, position.y, position.z), right))
            sum += along
            squares += along * along
        }
        let count = Double(positions.count)
        let middle = sum / count
        let spread = (squares / count - middle * middle).squareRoot()
        let image = try render.reducedImage()
        let pixels = image.count / 4
        var (light, lit) = (0.0, 0)
        for index in 0..<pixels {
            let luma =
                0.2126 * Double(image[4 * index]) + 0.7152 * Double(image[4 * index + 1])
                + 0.0722 * Double(image[4 * index + 2])
            light += luma
            if luma > 0.02 { lit += 1 }
        }
        let radius = Double(FlockSpace.sphereRadius)
        return String(
            format: "  %@ %.1f s: inside the frame %.3f, middle %+.3f, spread %.3f radii; "
                + "mean light %.4f, lit share %.3f",
            on ? "on " : "off", Double(frame) / fps, Double(inside) / count, middle / radius,
            spread / radius, light / Double(pixels), Double(lit) / Double(pixels))
    }

    /// `thumbs` in rows of `columns`, each labelled with its time from the strip's start.
    static func sheet(_ thumbs: [(frame: Int, image: CGImage)], start: Int) throws -> CGImage {
        let (w, h) = (thumbs[0].image.width, thumbs[0].image.height + 18)
        let rows = (thumbs.count + columns - 1) / columns
        let context = try StillImage.context(width: w * columns, height: h * rows)
        context.setFillColor(gray: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: w * columns, height: h * rows))
        for (index, thumb) in thumbs.enumerated() {
            let (column, row) = (index % columns, index / columns)
            let y = (rows - 1 - row) * h
            context.draw(
                thumb.image,
                in: CGRect(x: column * w, y: y, width: w, height: thumb.image.height))
            let ms = Int((Double(thumb.frame - start) / fps * 1000).rounded())
            StillImage.label(
                "+\(ms) ms", in: context, x: CGFloat(column * w + 4),
                y: CGFloat(y + thumb.image.height + 4))
        }
        return try #require(context.makeImage())
    }
}
