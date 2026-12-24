import CoreGraphics
import Foundation
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// What a swell sounds like (ADR 0550) on the flock as stills, opt-in:
/// `VISUALIZER_SWELL_SOUND=<folder> ./scripts/test --filter '^VisualizerTests\.SwellSoundStrips/'`.
/// Made-up sound on `MomentumStrips`' track of swells: noise that sweeps as it swells, then a buzz
/// that wobbles 2.4 times a second and dies away. The director on, a formation held, 2M particles
/// and a camera that stands: a row through the noise and rows a tenth of a second apart through the
/// wobble, `<body>-<lever>.png`. `VISUALIZER_SWELL_SOUND_BODIES` holds others. Measures only.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_SWELL_SOUND"] != nil),
    .serialized, .largeStack)
struct SwellSoundStrips {
    static let environment = ProcessInfo.processInfo.environment
    static let bodies = (environment["VISUALIZER_SWELL_SOUND_BODIES"] ?? "torus,sphere")
        .split(separator: ",").map(String.init)
    static let fps = 60.0
    /// The stills' seconds from the second swell's height.
    static let at =
        [-1.6, -0.8, -0.3, 0.4, 0.9] + (0..<5).map { 2.6 + 0.1 * Double($0) }
        + (0..<5).map { 5.2 + 0.1 * Double($0) }

    static func features(seconds: Double) -> [LiveFeatures] {
        let analyzer = LiveAnalyzer()
        let rate = 44_100.0
        var random = SeededRandom(seed: 9)
        var (low, band) = (Float(0), Float(0))
        let count = Int(rate / fps)
        return (0..<Int(seconds * fps)).map { frame in
            let samples = (0..<count).map { index -> Float in
                let at = Double(frame * count + index) / rate
                let since = MomentumStrips.swells.map { at - $0 }.filter { $0 >= -3 }.last ?? -3
                // The noise's pitch sweeps faster as it swells.
                let center = 1400 * pow(2, 1.8 * sin(1.2 * since * since))
                let f = Float(2 * sin(.pi * center / rate))
                let noise = 2 * random.next() - 1
                low += f * band
                band += f * (noise - low - 0.7 * band)
                let up = since < 0 ? -36 + 12 * (since + 3) : -14 * since
                let swing = since > 0.8 ? 3.5 * sin(2 * .pi * 2.4 * since) : 0
                let buzz = (1...8).reduce(0.0) {
                    $0 + sin(2 * .pi * 82 * Double($1) * at) / Double($1)
                }
                let under = since < 0 ? -26 : -7 - 2.2 * since + swing
                return Float(pow(10, up / 20)) * band
                    + Float(0.3 * buzz * pow(10, under / 20))
            }
            samples.withUnsafeBufferPointer { analyzer.add($0, sampleRateHz: rate) }
            return analyzer.features
        }
    }

    @Test(arguments: bodies, ["0", "1"]) func drawTheSound(_ body: String, _ lever: String) throws {
        let out = URL(fileURLWithPath: try #require(Self.environment["VISUALIZER_SWELL_SOUND"]))
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        var tuning = TuningValues()
        for tune in [Tune.swellStir, .wobbleRock] { tuning[tune] = try #require(Double(lever)) }
        for tune in [Tune.dropVerbs, .fieldTakeovers, .momentum] { tuning[tune] = 0 }
        tuning[.formation] = Double(
            try #require(Formation.allCases.firstIndex { $0.rawValue == body }))
        let (width, height) = (MomentumStrips.width, MomentumStrips.height)
        let render = try CorpusRender(
            particles: 2_000_000,
            track: VisualizedTrack(title: "Swells", artist: "Test", genre: "Techno"),
            seed: 7, map: MomentumStrips.map, width: width, height: height, tuning: tuning)
        let made = render.renderer
        made.pinnedPose = ChainStrips.pose(at: 2.3, from: .zero)
        let held = Dictionary(
            uniqueKeysWithValues: Self.at.map {
                (Int(((MomentumStrips.swells[1] + $0) * Self.fps).rounded()), $0)
            })
        let last = held.keys.max()!
        var stills: [(CGImage, String)] = []
        _ = try render.run(
            features: Self.features(seconds: Double(last + 1) / Self.fps),
            framesPerSecond: Self.fps, last: last + 1, draws: { held[$0] != nil },
            holds: { held[$0] != nil },
            onHeld: { frame, _ in
                let sound = made.direction?.swellSound ?? SwellSoundFrame()
                stills.append(
                    (
                        try StillImage.image(
                            try render.pixels(), width: width, height: height),
                        String(
                            format: "%+.1f s rock %.2f %.1f Hz stir %.2f fine %.2f", held[frame]!,
                            sound.rock, sound.rate, sound.stir, sound.fine)
                    ))
            })
        try DetonationStrips.write(stills, to: out.appendingPathComponent("\(body)-\(lever).png"))
    }
}
