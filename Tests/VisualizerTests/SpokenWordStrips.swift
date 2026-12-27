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
/// `_LEVERS` sets Spoken Word, or the setting `_TUNE` names, `_SEEDS` the seeds. With `_SUNG=1` a
/// made-up tune is sung in the lines of the map's voice (ADR 0599), its notes open, closed and noisy by
/// turns (ADR 0660), or all of them as `_SOUND=<open>:<noise>` says. Measures only.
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
        if value("SUNG") != nil {
            features.vocal.open.band = 0.1 * frame.level
            if map.layers?.voice?.isPresent(at: seconds) == true {
                // A note of 0.4 to 1.6 s, bent into and with a vibrato as it is held.
                let notes: [(key: Float, seconds: Double, loud: Float, open: Float, noise: Float)] =
                    [
                        (57, 0.5, 0.6, 0.5, 0), (60, 0.4, 0.9, 0.2, 0.8), (62, 1.6, 1, 1, 0),
                        (60, 0.5, 0.4, 0.2, 0.9), (57, 0.8, 0.8, 0.1, 0), (64, 1.2, 1, 0.9, 0),
                        (62, 0.4, 0.3, 0.1, 1), (55, 1.4, 0.7, 0.4, 0.5),
                    ]
                var at = seconds.truncatingRemainder(
                    dividingBy: notes.reduce(0) { $0 + $1.seconds })
                var index = 0
                while at >= notes[index].seconds {
                    at -= notes[index].seconds
                    index += 1
                }
                let bent = notes[index].key - 1.5 * Float(exp(-at / 0.08))
                let key = bent + 0.4 * Float(min(at, 1) * sin(2 * .pi * 5.5 * at))
                features.melody = MelodyReading(key: key, confidence: 0.8)
                features.vocal.open.band *= notes[index].loud
                features.vocal.open.syllable = notes[index].loud * Float(exp(-at / 0.15))
                features.vocal.open.vibrato = Float(min(at, 1))
                let sound = numbers("SOUND", "\(notes[index].open):\(notes[index].noise)")
                (features.vocal.open.openness, features.vocal.open.noise) = (
                    Float(sound[0]), Float(sound[1])
                )
            }
        }
        return features
    }

    @Test(arguments: numbers("LEVERS", "0,1"), numbers("SEEDS", "7"))
    func drawTheTalk(lever: Double, seed: Double) throws {
        let out = URL(fileURLWithPath: try #require(Self.environment["VISUALIZER_SPOKEN"]))
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let path = URL(fileURLWithPath: try #require(Self.value("MAP")))
        let map = try PropertyListDecoder().decode(SongMap.self, from: Data(contentsOf: path))
        var tuning = TuningValues()
        tuning[try #require(Tune(rawValue: Self.value("TUNE") ?? "spokenWord"))] = lever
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
                    format:
                        "%.2f s %@ talk %.2f %.2f %.2f voice %.2f puffs %d open %.2f noisy %.2f room %.2f",
                    seconds, director.looks.look.formation.rawValue, spoken.share, spoken.phrase,
                    spoken.pause, director.leadPart.frame.hold,
                    director.voicePuffs.puffs.count, director.voiceManner.frame.smooth[3],
                    director.voiceManner.frame.noisy[3], director.voiceManner.frame.room)
                stills.append((image, label))
            })
        for line in result.log { print("spoken \(lever) \(Int(seed)): \(line)") }
        let name = path.deletingPathExtension().lastPathComponent
        try DetonationStrips.write(
            stills,
            to: out.appendingPathComponent("\(name)-\(Int(from))-\(lever)-\(Int(seed)).png"))
    }
}
