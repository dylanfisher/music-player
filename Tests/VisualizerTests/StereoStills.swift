import Foundation
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography
@testable import Fixtures
@testable import Visualizer
@testable import VisualizerCorpus

/// Whether the stereo image shows (99w4, ADR 0320), opt-in:
/// `VISUALIZER_STEREO_STILLS=<folder> ./scripts/test --filter StereoStills`. A generated track,
/// a centred kick and bass at 126 BPM under a wide pad, with the hats panned hard right for
/// 8 s, hard left for 8 s, then everything centred for 8 s, read through `TrackFeatures`'
/// stereo feed and drawn as a corpus run draws a track, at 300k particles and 1920 by 1080,
/// once with Stereo Width Spreads and Orbs Follow the Pan at their defaults and once at 0. A
/// still of each at 6, 14 and 22 s, full size and on `stereo.png`, with the eased lean and
/// spread at each in `stereo.txt`.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_STEREO_STILLS"] != nil),
    .serialized, .largeStack)
struct StereoStills {
    static let fps = 60.0
    static let rateHz = 44_100
    static let seconds = 24
    static let times = [6.0, 14.0, 22.0]

    /// The track as FLAC in `folder`.
    static func make(in folder: URL) throws -> URL {
        let url = folder.appendingPathComponent("stereo-\(seconds)s.flac")
        let beat = 60 / 126.0
        var noise = SplitMix64(seed: 5)
        try makeEncoded(
            at: url, sampleRateHz: rateHz, bitsPerSample: 24, frames: rateHz * seconds
        ) { frame, channel in
            let t = Double(frame) / Double(rateHz)
            let intoBeat = t.truncatingRemainder(dividingBy: beat)
            let kick = sin(2 * .pi * 55 * intoBeat) * exp(-intoBeat * 14)
            let bass = 0.4 * sin(2 * .pi * 41.2 * t)
            let intoHat = (t + beat / 4).truncatingRemainder(dividingBy: beat / 2)
            let hiss = Double(Int64(bitPattern: noise.next())) / Double(Int64.max)
            let hat = hiss * exp(-intoHat * 50)
            let part = Int(t / 8)
            // Unrelated tones in each channel, a wide pad, until the centred part.
            let pad =
                part == 2
                ? (sin(2 * .pi * 220 * t) + sin(2 * .pi * 277.2 * t)) / 2
                : channel == 0
                    ? (sin(2 * .pi * 220 * t) + sin(2 * .pi * 277.2 * t)) / 2
                    : (sin(2 * .pi * 221.7 * t + 1.4) + sin(2 * .pi * 275.6 * t + 2.1)) / 2
            let hatSide: Double =
                switch part {
                case 0: channel == 1 ? 1 : 0
                case 1: channel == 0 ? 1 : 0
                default: 0.5
                }
            let value = 0.45 * kick + bass * 0.5 + 0.25 * pad + 0.5 * hat * hatSide
            return Int32(max(-1, min(1, value)) * Double((1 << 23) - 1))
        }
        return url
    }

    @Test func drawTheStereoImage() throws {
        let environment = ProcessInfo.processInfo.environment
        let out = URL(
            fileURLWithPath: try #require(environment["VISUALIZER_STEREO_STILLS"]))
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let temporary = FileManager.default.temporaryDirectory.appendingPathComponent(
            "visualizer-stereo-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temporary, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temporary) }
        let file = try Self.make(in: temporary)
        let cache = try FeatureCache.decode(file, framesPerSecond: Self.fps)
        let features = CorpusRender.heard(cache, framesPerSecond: Self.fps)
        let track = VisualizedTrack(title: "Stereo", artist: "Test", genre: "Techno")
        let held = Set(Self.times.map { Int($0 * Self.fps) })
        var text =
            "lever  time  width  pan (low mid high)  lean (low mid high)  stereo spread  spread\n"
        var rows: [[DropStills.Still]] = []
        for (name, lever) in [("on", 1.0), ("off", 0.0)] {
            let render = try CorpusRender(
                particles: 300_000, track: track, seed: 7, map: cache.map)
            render.renderer.tuning[.stereoSpread] = lever
            render.renderer.tuning[.stereoOrbs] = lever
            var row: [DropStills.Still] = []
            _ = try render.run(
                features: features, framesPerSecond: Self.fps, last: held.max().map { $0 + 1 },
                draws: { held.contains($0) }, holds: { held.contains($0) },
                onHeld: { frame, _ in
                    let pixels = try render.pixels()
                    let label = String(format: "%@ %.0f s", name, Double(frame) / Self.fps)
                    try FlockClipTests.writePNG(
                        pixels,
                        to: out.appendingPathComponent(
                            String(format: "%@-%02.0f.png", name, Double(frame) / Self.fps)))
                    let image = try StillImage.image(
                        pixels, width: CorpusRender.width, height: CorpusRender.height)
                    row.append(
                        DropStills.Still(
                            label: label, image: try StillImage.scaled(image, longEdge: 320)))
                    let heard = features[frame - 1].stereo
                    let director = render.renderer.director
                    text += String(
                        format:
                            "%@  %4.0f  %.2f  %+.2f %+.2f %+.2f  %+.2f %+.2f %+.2f  %.3f  %.3f\n",
                        name, Double(frame) / Self.fps, heard.width, heard.pan.x, heard.pan.y,
                        heard.pan.z, director.stereo.pan.x, director.stereo.pan.y,
                        director.stereo.pan.z, director.stereo.spread,
                        render.renderer.direction?.spread ?? 0)
                })
            rows.append(row)
        }
        try text.write(
            to: out.appendingPathComponent("stereo.txt"), atomically: true, encoding: .utf8)
        try StillImage.writePNG(
            try DropStills().sheet(
                rows,
                title:
                    "Hats right (6 s), left (14 s), centred (22 s): levers on (top), off (bottom)"),
            to: out.appendingPathComponent("stereo.png", isDirectory: false))
        print(text)
    }
}
