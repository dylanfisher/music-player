import CoreGraphics
import Foundation
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// The flock's spin (ADR 0546) over seven swells as stills, opt-in:
/// `VISUALIZER_MOMENTUM=<folder> ./scripts/test --filter '^VisualizerTests\.MomentumStrips/'`.
/// A generated track of swells 13.6 s apart, the director on and a formation held, 2M particles: a
/// row for each swell, from 1.2 s before it to 8 s after, seen from a camera that stands,
/// `<body>-<lever>-<seed>.png`. `VISUALIZER_MOMENTUM_BODIES`, `_LEVERS` and `_SEEDS` hold others, and
/// `_FREE` leaves the camera and the drops' other answers to the director. Measures only.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_MOMENTUM"] != nil),
    .serialized, .largeStack)
struct MomentumStrips {
    static let environment = ProcessInfo.processInfo.environment
    static let fps = 60.0
    static let (width, height) = (1280, 720)
    /// Nine, of which the first seven are drawn: a track of swells has at least eight.
    static let swells = (0..<9).map { 10 + 13.6 * Double($0) }
    static let after = [-1.2, 0.35, 1.6, 4, 8]

    private static func list(_ key: String, _ usual: String) -> [String] {
        (environment["VISUALIZER_MOMENTUM_" + key] ?? usual).split(separator: ",").map(String.init)
    }

    static let map: SongMap = {
        let frames = (0..<SongMap.frameCount(durationSeconds: 130)).map { index in
            let at = Double(index) / SongMap.framesPerSecond
            let x =
                swells.enumerated().map { index, top -> Float in
                    let high: Float = [0.8, 0.95, 0.7, 1, 0.85, 0.95, 0.9][index % 7]
                    let since = Float(at - top)
                    return since < -3
                        ? 0 : since < 0 ? 0.3 * (3 + since) / 3 : high * exp(-since / 3)
                }.max()!
            return SongMap.Frame(
                intensity: max(x, 0.03), level: 0.15 + 0.7 * x, low: 0.8 * x, onsetRate: 4 * x)
        }
        return SongMap(
            durationSeconds: 130, frames: frames, beats: nil,
            sections: [
                SongSection(
                    startSeconds: 0, endSeconds: 130, kind: .main, intensity: 0.5, rise: 0,
                    dropRank: nil, arrivalRank: nil)
            ],
            character: SongCharacter(calm: 0.2, hardness: 0.6, drops: 0, pace: 0.5))
    }()

    @Test(arguments: list("BODIES", "torus,vortex"), list("LEVERS", "0,1"))
    func drawTheSwells(_ body: String, _ lever: String) throws {
        let out = URL(fileURLWithPath: try #require(Self.environment["VISUALIZER_MOMENTUM"]))
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let isFree = Self.environment["VISUALIZER_MOMENTUM_FREE"] != nil
        for seed in Self.list("SEEDS", "7").compactMap(UInt32.init) {
            var tuning = TuningValues()
            tuning[.momentum] = try #require(Double(lever))
            tuning[.formation] = Double(
                try #require(Formation.allCases.firstIndex { $0.rawValue == body }))
            if !isFree { (tuning[.dropVerbs], tuning[.fieldTakeovers]) = (0, 0) }
            let render = try CorpusRender(
                particles: 2_000_000,
                track: VisualizedTrack(title: "Swells", artist: "Test", genre: "Techno"),
                seed: seed, map: Self.map, width: Self.width, height: Self.height, tuning: tuning)
            let made = render.renderer
            if !isFree { made.pinnedPose = ChainStrips.pose(at: 2.3, from: .zero) }
            let held = Dictionary(
                uniqueKeysWithValues: Self.swells.prefix(7).flatMap { swell in
                    Self.after.map { (Int((swell + $0) * Self.fps), $0) }
                })
            var stills: [(CGImage, String)] = []
            let last = held.keys.max()!
            _ = try render.run(
                features: (0...last).map { index in
                    let frame = Self.map.frame(at: Double(index) / Self.fps)
                    return LiveFeatures(
                        bands: SIMD16(repeating: 0.7 * frame.level), level: frame.level,
                        onsets: .zero, isTapped: true)
                },
                framesPerSecond: Self.fps, last: last + 1, draws: { held[$0] != nil },
                holds: { held[$0] != nil },
                onHeld: { frame, _ in
                    let image = try StillImage.image(
                        try render.pixels(), width: Self.width, height: Self.height)
                    let spin = made.direction?.momentum ?? MomentumFrame()
                    stills.append(
                        (
                            image,
                            String(
                                format: "%.1f s %+.1f spin %.2f slip %.2f",
                                Double(frame) / Self.fps,
                                held[frame]!, spin.spin, spin.slip)
                        ))
                })
            #expect(lever == "0" || made.director.dropMoves.momentum.spin != 0)
            for line in made.director.log.lines
            where line.contains("swell #") || line.contains("slips") {
                print("strip \(body) \(lever) \(seed): \(line)")
            }
            try DetonationStrips.write(
                stills, to: out.appendingPathComponent("\(body)-\(lever)-\(seed).png"))
        }
    }
}
