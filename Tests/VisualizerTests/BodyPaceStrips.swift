import CoreGraphics
import Foundation
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// A slow body under fast accents (plan item 29) in motion, as blind pairs, opt-in:
/// `VISUALIZER_BODY_STRIPS=<folder> VISUALIZER_BODY_PASSAGES=<id>@<second>;...
/// VISUALIZER_BODY_LEVER=<value> ./scripts/test --filter BodyPaceStrips`. Each passage is its
/// corpus track from its own seed and map, drawn twice at 500k particles
/// (`VISUALIZER_BODY_PARTICLES` sets another count), 960 by 540 and 60 frames a second, from the
/// track's start: once at Slow Body 0 and once at the value. A strip of every 24th frame over the 8
/// s from the second, the whole frame, so the body's pace shows across it and the hits inside it.
/// In the folder, `pair-N/A-strip.png` and `B-strip.png`, the sides by a random draw,
/// `pair-N/what.txt` (the track and the second, not the sides), `key.txt` (the sides, appended),
/// and `measures.txt` (appended): the lit edge p99 (ADR 0400) and fog (ADR 0273) a frame in 6; the
/// particles' rms speed in radii a second, every 8th particle between two frames a twelfth of a
/// second apart, its median and its 90th percentile over the 8 s, the body's own pace and its
/// peaks; and the GPU's time for each frame drawn from a second before. Pairs are numbered on from
/// those in the folder.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_BODY_STRIPS"] != nil),
    .serialized, .largeStack)
struct BodyPaceStrips {
    static let environment = ProcessInfo.processInfo.environment
    static let fps = 60.0
    static let seconds = 8.0
    static let every = 24
    /// The frames between the two reads of a speed, and the particles read, every this many.
    static let speedGap = 5
    static let speedEvery = 8

    struct Side {
        var thumbs: [(frame: Int, image: CGImage)] = []
        var sharpness = 0.0
        var fog = 0.0
        var count = 0
        var gpu: [Double] = []
        var speeds: [Double] = []
        var last: [SIMD4<Float>]?
    }

    @Test func drawThePairs() throws {
        let out = URL(fileURLWithPath: try #require(Self.environment["VISUALIZER_BODY_STRIPS"]))
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let lever = try #require(Double(Self.environment["VISUALIZER_BODY_LEVER"] ?? "1"))
        let manifest = try CorpusManifest.load()
        let hash = try FeatureCache.sourceHash()
        let existing = (try? FileManager.default.contentsOfDirectory(atPath: out.path)) ?? []
        var number = existing.filter { $0.hasPrefix("pair-") }.count
        var (key, measures) = ("", "")
        let passages = (Self.environment["VISUALIZER_BODY_PASSAGES"] ?? "").split(separator: ";")
        for passage in passages {
            let parts = passage.split(separator: "@").map(String.init)
            try #require(parts.count == 2, "\(passage)")
            let (id, second) = (parts[0], try #require(Double(parts[1])))
            let loaded = try CorpusRenderTests.load(try manifest.tracks([id])[0], hash: hash)
            let features = CorpusRender.heard(loaded.cache, framesPerSecond: Self.fps)
            let start = Int(second * Self.fps)
            let end = start + Int(Self.seconds * Self.fps)
            let strip = Set(stride(from: start, to: end, by: Self.every))
            let measured = Set(stride(from: start, to: end, by: 6))
            let speedFrom = Set(stride(from: start, to: end, by: 15))
            func run(_ value: Double) throws -> Side {
                var tuning = TuningValues()
                tuning[.slowBody] = value
                let render = try CorpusRender(
                    particles: Int(Self.environment["VISUALIZER_BODY_PARTICLES"] ?? "") ?? 500_000,
                    track: loaded.identity, seed: loaded.seed,
                    map: loaded.cache.map, width: 960, height: 540, tuning: tuning)
                var side = Side()
                _ = try render.run(
                    features: features, framesPerSecond: Self.fps, last: end,
                    draws: { $0 >= start - Int(Self.fps) },
                    holds: {
                        strip.contains($0) || measured.contains($0) || speedFrom.contains($0)
                            || speedFrom.contains($0 - Self.speedGap)
                    },
                    onGrid: { side.gpu.append($0.gpuMilliseconds) },
                    onHeld: { frame, _ in
                        if speedFrom.contains(frame) {
                            side.last = try render.renderer.readPositions()
                        } else if speedFrom.contains(frame - Self.speedGap), let last = side.last {
                            let now = try render.renderer.readPositions()
                            side.speeds.append(Self.rmsSpeed(from: last, to: now))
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
            let before = try run(0)
            let after = try run(lever)
            let what = String(format: "%@ at %.1f s", id, second)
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
                    try StereoShowStrips.sheet(side.thumbs, start: start),
                    to: pair.appendingPathComponent("\(name)-strip.png"))
            }
            key +=
                "pair-\(number) (\(what)): A is \(afterIsA ? "Slow Body \(lever)" : "0"), B is "
                + "\(afterIsA ? "0" : "Slow Body \(lever)")\n"
            try (what + ". Every 24th frame at 60 fps over 8 s, the whole frame.\n").write(
                to: pair.appendingPathComponent("what.txt"), atomically: true, encoding: .utf8)
            for (label, side) in [("0", before), (String(lever), after)] {
                let gpu = side.gpu.sorted()
                let speeds = side.speeds.sorted()
                func at(_ q: Double, _ values: [Double]) -> Double {
                    values.isEmpty ? 0 : values[Int(Double(values.count - 1) * q)]
                }
                measures += String(
                    format:
                        "pair-%d %@ at %@: lit edge p99 %.4f, fog %.4f (%d frames); rms speed "
                        + "median %.4f, p90 %.4f radii/s (%d); GPU ms mean %.2f, p95 %.2f, "
                        + "worst %.2f over %d frames\n",
                    number, what, label, side.sharpness / Double(max(side.count, 1)),
                    side.fog / Double(max(side.count, 1)), side.count, at(0.5, speeds),
                    at(0.9, speeds), speeds.count, gpu.reduce(0, +) / Double(max(gpu.count, 1)),
                    at(0.95, gpu), gpu.last ?? 0, gpu.count)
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
        print(measures)
    }

    /// The rms speed of every `speedEvery`th particle from `before` to `after`, `speedGap`
    /// frames apart, in the flock's radii a second.
    static func rmsSpeed(from before: [SIMD4<Float>], to after: [SIMD4<Float>]) -> Double {
        var (sum, count) = (0.0, 0)
        for index in stride(from: 0, to: min(before.count, after.count), by: speedEvery) {
            let move =
                SIMD3(after[index].x, after[index].y, after[index].z)
                - SIMD3(before[index].x, before[index].y, before[index].z)
            sum += Double(simd_length_squared(move))
            count += 1
        }
        let seconds = Double(speedGap) / fps
        return (sum / Double(max(count, 1))).squareRoot() / seconds
            / Double(FlockSpace.sphereRadius)
    }
}
