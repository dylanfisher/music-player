import CoreGraphics
import Foundation
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// The camera's rare moves (ADR 0583) as strips, opt-in: `VISUALIZER_RARE=<folder>
/// VISUALIZER_RARE_MAPS=<song maps' plists, a comma between> ./scripts/test --filter
/// '^VisualizerTests\.CameraRareStrips/'`, 2M particles, the director on and its own camera. In a
/// stand-in for each track's sound, a move is started `_AT` seconds in (40), and a sheet of eight
/// stills runs from its start to its end, `<map>-<kind>.png`, beside one with none,
/// `<map>-off.png`. `_KINDS` holds others of the kinds, `_SEED` the play's seed. Measures only.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_RARE"] != nil),
    .serialized, .largeStack)
struct CameraRareStrips {
    static let environment = ProcessInfo.processInfo.environment
    static let maps = (environment["VISUALIZER_RARE_MAPS"] ?? "").split(separator: ",").map(
        String.init)
    static let kinds = (environment["VISUALIZER_RARE_KINDS"] ?? "off,roll,over,pass")
        .split(separator: ",").map(String.init)
    static let (fps, width, height, stills) = (60.0, 1280, 720, 8)

    @Test(arguments: maps, kinds) func drawAMove(_ path: String, _ name: String) throws {
        let out = URL(fileURLWithPath: try #require(Self.environment["VISUALIZER_RARE"]))
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let url = URL(fileURLWithPath: path)
        let map = try PropertyListDecoder().decode(SongMap.self, from: Data(contentsOf: url))
        let kind = CameraRare.Kind.allCases.first { "\($0)" == name }
        let starts = Int(
            (Self.environment["VISUALIZER_RARE_AT"].flatMap(Double.init) ?? 40) * Self.fps)
        let render = try CorpusRender(
            particles: 2_000_000,
            track: VisualizedTrack(title: "Strip", artist: "Test", genre: "Techno"),
            seed: Self.environment["VISUALIZER_RARE_SEED"].flatMap(UInt32.init) ?? 1, map: map,
            width: Self.width, height: Self.height, tuning: TuningValues())
        let made = render.renderer
        // Nine seconds, about what a move takes, for the sheet without one.
        let every = 77
        func isHeld(_ frame: Int) -> Bool {
            frame >= starts && (frame - starts) % every == 0
                && (frame - starts) / every < Self.stills
        }
        var sheet: [(CGImage, String)] = []
        let last = starts + every * Self.stills
        _ = try render.run(
            features: (0...last).map { SceneStrips.music(map, Double($0) / Self.fps) },
            framesPerSecond: Self.fps, last: last, draws: isHeld, holds: isHeld,
            onHeld: { frame, seconds in
                let camera = try #require(made.pose).camera
                sheet.append(
                    (
                        try StillImage.image(
                            try render.pixels(), width: Self.width, height: Self.height),
                        String(
                            format: "%@ %.1f s %@ eye %.2f reach %.2f fog %.2f", name, seconds,
                            made.director.looks.look.formation.rawValue, simd_length(camera.eye),
                            made.flockReach ?? 0, made.measuredFog ?? 0)
                    ))
            },
            onStep: { frame, _ in
                guard frame == starts - 1, let kind else { return }
                let started = made.director.cuts.rare.start(
                    kind,
                    CameraRare.Moment(
                        energy: 0.6, calm: 0, large: 1, passes: true, room: .infinity, bar: 2))
                #expect(started)
            })
        try DetonationStrips.write(
            sheet,
            to: out.appendingPathComponent(
                "\(url.deletingPathExtension().lastPathComponent)-\(name).png"))
    }
}
