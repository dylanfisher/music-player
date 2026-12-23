import CoreGraphics
import Foundation
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// Form Clarity (ADR 0513) as stills, opt-in: `VISUALIZER_FORMS=<folder> ./scripts/test
/// --filter '^VisualizerTests\.FormClarityStrips'`. Generated music, the director on and the
/// formation held, two seeds: the knot and the strip over calm music, and the nova, the knot,
/// the mirror and the lattice over a quiet intro into hard music. Each `<name>-<seed>.png` has
/// the lever at 0 on the left and at 1 on the right, a row a moment. `VISUALIZER_FORMS_SHOTS`
/// narrows the shots by name, comma-separated. Measures only.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_FORMS"] != nil),
    .serialized, .largeStack)
struct FormClarityStrips {
    static let environment = ProcessInfo.processInfo.environment
    static let fps = 60.0
    /// The second the intro's drums and bass come in.
    static let arrives = 44.0

    struct Shot {
        var name: String
        var formation: Formation
        var isHard: Bool
        var seconds: [Double]
    }

    static let shots = [
        Shot(name: "knot", formation: .torusKnot, isHard: false, seconds: [15, 25, 35, 45]),
        Shot(name: "strip", formation: .mobius, isHard: false, seconds: [15, 25, 35, 45]),
        Shot(name: "intro-nova", formation: .nova, isHard: true, seconds: [20, 30, 40, 54]),
        Shot(name: "intro-knot", formation: .torusKnot, isHard: true, seconds: [20, 30, 40, 54]),
        Shot(name: "intro-mirror", formation: .mirror, isHard: true, seconds: [20, 30, 40, 54]),
        Shot(name: "intro-lattice", formation: .lattice, isHard: true, seconds: [20, 30, 40, 54]),
    ]

    /// Hard music's hats alone at a third of the level until the drums and the bass come in.
    static func intro(_ seconds: Double) -> LiveFeatures {
        var heard = DirectorTests.hard(seconds)
        guard seconds < arrives else { return heard }
        heard.bands *= 0.35
        heard.level *= 0.35
        heard.onsets = SIMD3(0, 0, heard.onsets.z)
        return heard
    }

    /// `intro`'s map, a hard track of two minutes: the quiet intro, then the main part.
    static let map: SongMap = {
        let duration = 120.0
        let beat = 60.0 / 138
        let frames = (0..<SongMap.frameCount(durationSeconds: duration)).map { index in
            Double(index) / SongMap.framesPerSecond < arrives
                ? SongMap.Frame(intensity: 0.04, level: 0.33, low: 0.3, onsetRate: 5)
                : SongMap.Frame(intensity: 0.95, level: 0.95, low: 0.85, onsetRate: 13)
        }
        let sections = [
            (0, arrives, SongSection.Kind.intro, Float(0.04)),
            (arrives, duration, .main, 0.95),
        ].map { start, end, kind, intensity in
            SongSection(
                startSeconds: start, endSeconds: end, kind: kind, intensity: intensity, rise: 0.5)
        }
        return SongMap(
            durationSeconds: duration, frames: frames,
            beats: BeatGrid(
                firstSeconds: 0, beatSeconds: beat, count: Int(duration / beat), confidence: 0.8),
            sections: sections,
            character: SongCharacter(calm: 0.1, hardness: 0.9, drops: 0, pace: 0.7))
    }()

    @Test func drawTheForms() throws {
        let out = URL(fileURLWithPath: try #require(Self.environment["VISUALIZER_FORMS"]))
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let wanted = Self.environment["VISUALIZER_FORMS_SHOTS"].map {
            Set($0.split(separator: ",").map(String.init))
        }
        for shot in Self.shots where wanted?.contains(shot.name) ?? true {
            for seed: UInt32 in [7, 21] {
                let columns = try [0.0, 1].map { try Self.stills(shot, seed: seed, lever: $0) }
                try CannonStrips.write(
                    zip(columns[0], columns[1]).flatMap { [$0, $1] },
                    to: out.appendingPathComponent("\(shot.name)-\(seed).png"))
            }
        }
    }

    static func stills(_ shot: Shot, seed: UInt32, lever: Double) throws -> [(CGImage, String)] {
        var tuning = TuningValues()
        tuning[.formClarity] = lever
        // Nothing that holds the whole flock or hides the figure.
        tuning[.macroEvents] = 0
        tuning[.fieldTakeovers] = 0
        tuning[.cannon] = 0
        tuning[.formation] = Double(Formation.allCases.firstIndex(of: shot.formation)!)
        let render = try CorpusRender(
            particles: 400_000, track: OrganicStills.track(shot.isHard ? "hard" : "calm"),
            seed: seed, map: shot.isHard ? map : nil, width: CannonStrips.width,
            height: CannonStrips.height,
            tuning: tuning)
        let held = Set(shot.seconds.map { Int($0 * fps) })
        let last = held.max()! + 1
        var stills: [(CGImage, String)] = []
        _ = try render.run(
            features: (0..<last).map {
                shot.isHard ? intro(Double($0) / fps) : DirectorTests.ambient(Double($0) / fps)
            },
            framesPerSecond: fps, last: last, draws: held.contains, holds: held.contains,
            onHeld: { frame, _ in
                let made = render.renderer
                let direction = try #require(made.direction)
                let organic = direction.shapeOrganic
                stills.append(
                    (
                        try StillImage.image(
                            try render.pixels(), width: CannonStrips.width,
                            height: CannonStrips.height),
                        String(
                            format: "seed %d, %d s, lever %.0f: calm %.2f, still %.2f, lens %.2f,"
                                + " camera %.2f, on %.2f, tight %.2f, loose %.2f, tendril %.2f,"
                                + " pull %.2f",
                            seed, frame / 60, lever, made.director.shown.calm,
                            made.director.cuts.still,
                            direction.fieldOfView, direction.camera.distance, organic.a.x,
                            organic.a.y, organic.a.z, organic.a.w,
                            direction.ambience.formationPull)
                    ))
            })
        return stills
    }
}
