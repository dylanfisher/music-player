import Foundation
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography
@testable import Fixtures
@testable import Visualizer
@testable import VisualizerCorpus

/// Whether the voice's figure and the stereo sides show on corpus tracks (item 16, ADRs 0321
/// and 0322), opt-in: `VISUALIZER_ITEM16_STILLS=<folder> VISUALIZER_ITEM16_SHOTS=<shots>
/// ./scripts/test --filter VoiceStereoStills`. A shot is `name:id:lever:seconds,…`, shots
/// separated by `;`: corpus track `id`, from its cached features and map with its own seed, at
/// 300k particles and 1920 by 1080, once with the panel value `lever` (a `Tune` case) at 1 and
/// once at 0, a still of each at each time, `<name>-on-<s>.png` and `<name>-off-<s>.png`, both
/// on `<name>.png`, on above off. `VISUALIZER_ITEM16_SCAN=<id,…>` instead prints each listed
/// track's detector confidence, its share of frames at 0.6 or over, and its width, 5 s at a
/// time, from the cached features, with no GPU.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_ITEM16_STILLS"] != nil),
    .serialized, .largeStack)
struct VoiceStereoStills {
    static let fps = 60.0
    static let environment = ProcessInfo.processInfo.environment

    @Test func writeTheStills() throws {
        let out = URL(fileURLWithPath: try #require(Self.environment["VISUALIZER_ITEM16_STILLS"]))
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let manifest = try CorpusManifest.load()
        let hash = try FeatureCache.sourceHash()
        if let scan = Self.environment["VISUALIZER_ITEM16_SCAN"] {
            for track in try manifest.tracks(scan.split(separator: ",").map(String.init)) {
                print(Self.scan(try CorpusRenderTests.load(track, hash: hash).cache, id: track.id))
            }
            return
        }
        let shots = try #require(Self.environment["VISUALIZER_ITEM16_SHOTS"])
        for shot in shots.split(separator: ";") {
            let parts = shot.split(separator: ":").map(String.init)
            try #require(parts.count == 4, "name:id:lever:seconds, not \(shot)")
            let lever = try #require(Tune.allCases.first { "\($0)" == parts[2] }, "\(parts[2])")
            let times = parts[3].split(separator: ",").compactMap { Double($0) }
            let track = try #require(try manifest.tracks([parts[1]]).first)
            try write(parts[0], track, lever: lever, times: times, hash: hash, in: out)
        }
    }

    static func scan(_ cache: FeatureCache, id: String) -> String {
        let step = Int(cache.framesPerSecond * 5)
        var text = "ITEM16 SCAN \(id)\n  s  confidence  sure  width  pan(low mid high)\n"
        for start in stride(from: 0, to: cache.features.count, by: step) {
            let part = cache.features[start..<min(start + step, cache.features.count)]
            let count = Float(part.count)
            let confidence = part.map(\.vocal.confidence).reduce(0, +) / count
            let sure = Float(part.filter { $0.vocal.confidence >= 0.6 }.count) / count
            let width = part.map(\.stereo.width).reduce(0, +) / count
            let pan = part.map(\.stereo.pan).reduce(.zero, +) / count
            text += String(
                format: "%4.0f  %.2f  %.2f  %.3f  %+.2f %+.2f %+.2f\n",
                Double(start) / cache.framesPerSecond, confidence, sure, width, pan.x, pan.y,
                pan.z)
        }
        return text
    }

    func write(
        _ name: String, _ track: CorpusManifest.Track, lever: Tune, times: [Double],
        hash: String, in out: URL
    ) throws {
        let loaded = try CorpusRenderTests.load(track, hash: hash)
        let features = CorpusRender.heard(loaded.cache, framesPerSecond: Self.fps)
        let held = Dictionary(
            uniqueKeysWithValues: times.map { (Int(($0 * Self.fps).rounded()), $0) })
        var rows: [[DropStills.Still]] = []
        for (side, value) in [("on", 1.0), ("off", 0.0)] {
            let render = try CorpusRender(
                particles: 300_000, track: loaded.identity, seed: loaded.seed,
                map: loaded.cache.map)
            render.renderer.tuning[lever] = value
            var row: [DropStills.Still] = []
            _ = try render.run(
                features: features, framesPerSecond: Self.fps, last: held.keys.max()!,
                draws: { held[$0] != nil }, holds: { held[$0] != nil },
                onHeld: { frame, _ in
                    let seconds = try #require(held[frame])
                    let pixels = try render.pixels()
                    let file = String(format: "%@-%@-%03.0f.png", name, side, seconds)
                    try FlockClipTests.writePNG(pixels, to: out.appendingPathComponent(file))
                    let image = try StillImage.image(
                        pixels, width: CorpusRender.width, height: CorpusRender.height)
                    row.append(
                        DropStills.Still(
                            label: String(format: "%@ %.0f s", side, seconds),
                            image: try StillImage.scaled(image, longEdge: 480)))
                    let heard = features[frame - 1]
                    let direction = render.renderer.direction
                    print(
                        String(
                            format:
                                "ITEM16 %@ %@ %.0f s: confidence %.2f width %.2f pan %+.2f %+.2f %+.2f voice %.2f sides %+.2f %+.2f %+.2f %.3f",
                            name, side, seconds, heard.vocal.confidence, heard.stereo.width,
                            heard.stereo.pan.x, heard.stereo.pan.y, heard.stereo.pan.z,
                            direction?.voice.w ?? 0, direction?.stereoSides.x ?? 0,
                            direction?.stereoSides.y ?? 0, direction?.stereoSides.z ?? 0,
                            direction?.stereoSides.w ?? 0))
                })
            rows.append(row)
        }
        try StillImage.writePNG(
            try DropStills().sheet(
                rows, title: "\(track.id), \(lever) at 1 (top) and 0 (bottom)"),
            to: out.appendingPathComponent("\(name).png", isDirectory: false))
    }
}
