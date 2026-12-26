import CoreGraphics
import Foundation
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// Spoken word (ADR 0598) as stills, opt-in: `VISUALIZER_SPOKEN=<folder> ./scripts/test --filter
/// '^VisualizerTests\.SpokenWordStrips/'`, the director on, its own camera. `_MAP=<a song map's
/// plist>` plays a stand-in for that track's sound made from its map's level. `_FROM` is the second
/// it starts at, `_AT=<start>:<seconds>` the seconds drawn after it, `_EVERY` those between stills,
/// `_LEVERS` sets Spoken Word, `_SEEDS` the seeds. Measures only.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_SPOKEN"] != nil),
    .serialized, .largeStack)
struct SpokenWordStrips {
    static let environment = ProcessInfo.processInfo.environment
    static func value(_ name: String) -> String? { environment["VISUALIZER_SPOKEN_\(name)"] }
    static func numbers(_ name: String, _ usual: String) -> [Double] {
        (value(name) ?? usual).split { ",:".contains($0) }.compactMap { Double($0) }
    }
    static let fps = 60.0
    static let (width, height) = (960, 540)

    /// The talk's level with syllables five a second on it, and an onset as it rises.
    static func talk(_ map: SongMap, _ seconds: Double) -> LiveFeatures {
        let frame = map.frame(at: seconds)
        let before = map.frame(at: max(seconds - 0.1, 0)).level
        let said = frame.level * Float(0.85 + 0.15 * sin(2 * .pi * 5 * seconds))
        let rise = max(frame.level - before, 0)
        var features = LiveFeatures(
            bands: SIMD16(repeating: 0.8 * said), level: said,
            onsets: SIMD3(2 * rise, 3 * rise, 2 * rise), isTapped: true)
        for band in Orbs.lowBands { features.bands[band] = frame.low }
        return features
    }

    @Test(arguments: numbers("LEVERS", "0,1"), numbers("SEEDS", "7"))
    func drawTheTalk(lever: Double, seed: Double) throws {
        let out = URL(fileURLWithPath: try #require(Self.environment["VISUALIZER_SPOKEN"]))
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let path = URL(fileURLWithPath: try #require(Self.value("MAP")))
        let map = try PropertyListDecoder().decode(SongMap.self, from: Data(contentsOf: path))
        var tuning = TuningValues()
        tuning[.spokenWord] = lever
        let render = try CorpusRender(
            particles: 1_000_000,
            track: VisualizedTrack(title: "Strip", artist: "Test", genre: nil),
            seed: UInt32(seed), map: map, width: Self.width, height: Self.height, tuning: tuning)
        let from = Self.numbers("FROM", "0")[0]
        let at = Self.numbers("AT", "12:15")
        let step = Int(Self.numbers("EVERY", "1")[0] * Self.fps)
        let last = Int((at[0] + at[1]) * Self.fps)
        func isHeld(_ frame: Int) -> Bool {
            frame >= Int(at[0] * Self.fps) && (frame - Int(at[0] * Self.fps)) % step == 0
        }
        var stills: [(CGImage, String)] = []
        let result = try render.run(
            features: (0...last).map { Self.talk(map, from + Double($0) / Self.fps) },
            framesPerSecond: Self.fps, last: last, position: { from + Double($0) / Self.fps },
            draws: isHeld, holds: isHeld,
            onHeld: { frame, _ in
                let director = render.renderer.director
                let seconds = from + Double(frame) / Self.fps
                let spoken = director.spoken
                let image = try StillImage.image(
                    try render.pixels(), width: Self.width, height: Self.height)
                let label = String(
                    format: "%.1f s %@ talk %.2f level %.2f phrase %.2f pause %.2f", seconds,
                    director.looks.look.formation.rawValue, spoken.share,
                    map.frame(at: seconds).level, spoken.phrase, spoken.pause)
                stills.append((image, label))
            })
        for line in result.log { print("spoken \(lever) \(Int(seed)): \(line)") }
        let name = path.deletingPathExtension().lastPathComponent
        try DetonationStrips.write(
            stills,
            to: out.appendingPathComponent("\(name)-\(Int(from))-\(lever)-\(Int(seed)).png"))
    }
}
