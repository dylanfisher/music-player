import CoreGraphics
import Foundation
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// Form Clarity (ADR 0513) as stills, opt-in: `VISUALIZER_FORMS=<folder> ./scripts/test
/// --filter '^VisualizerTests\.FormClarityStrips'`. Generated music, the director on and the
/// formation held, two seeds: the knot and the strip over calm music, and the nova, the knot,
/// the mirror and the lattice over a quiet intro into hard music, the tunnel over each, and three
/// older formations over a loud, bright house part. Each `<name>-<seed>.png` has the lever at 0
/// on the left and at 1 on the right, a row a moment. `VISUALIZER_FORMS_SHOTS` narrows the shots
/// by name, comma-separated, `VISUALIZER_FORMS_ALONE=1` draws the lever at 1 alone and
/// `VISUALIZER_FORMS_PARTICLES` sets the count. Measures only.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_FORMS"] != nil),
    .serialized, .largeStack)
struct FormClarityStrips {
    static let environment = ProcessInfo.processInfo.environment
    static let fps = 60.0
    /// The second the intro's drums and bass come in.
    static let arrives = 44.0

    enum Music { case calm, intro, hard, house }

    struct Shot {
        var name: String
        var formation: Formation
        var music: Music
        var seconds: [Double]
    }

    static let shots = [
        Shot(name: "knot", formation: .torusKnot, music: .calm, seconds: [15, 25, 35, 45]),
        Shot(name: "strip", formation: .mobius, music: .calm, seconds: [20, 40, 60, 90]),
        Shot(name: "intro-nova", formation: .nova, music: .intro, seconds: [20, 30, 40, 54]),
        Shot(name: "intro-knot", formation: .torusKnot, music: .intro, seconds: [20, 30, 40, 54]),
        Shot(name: "intro-mirror", formation: .mirror, music: .intro, seconds: [20, 30, 40, 54]),
        Shot(name: "intro-lattice", formation: .lattice, music: .intro, seconds: [20, 30, 40, 54]),
        Shot(name: "tunnel", formation: .tunnel, music: .calm, seconds: [15, 25, 35, 45]),
        Shot(name: "hard-tunnel", formation: .tunnel, music: .hard, seconds: [15, 25, 35, 45]),
        Shot(name: "intro-tunnel", formation: .tunnel, music: .intro, seconds: [20, 30, 40, 54]),
        Shot(name: "hard-mirror", formation: .mirror, music: .hard, seconds: [15, 25, 35, 45]),
        Shot(name: "house-tunnel", formation: .tunnel, music: .house, seconds: [15, 30, 45, 60]),
        Shot(name: "house-mirror", formation: .mirror, music: .house, seconds: [15, 30, 45, 60]),
        Shot(name: "house-torus", formation: .torus, music: .house, seconds: [15, 30, 45, 60]),
        Shot(name: "calm-tunnel", formation: .tunnel, music: .calm, seconds: [15, 30, 45, 60]),
        Shot(name: "calm-mirror", formation: .mirror, music: .calm, seconds: [15, 30, 45, 60]),
        Shot(name: "calm-torus", formation: .torus, music: .calm, seconds: [15, 30, 45, 60]),
        Shot(name: "calm-ribbons", formation: .ribbons, music: .calm, seconds: [15, 30, 45, 60]),
        Shot(
            name: "hard-galaxy", formation: .galaxy, music: .hard,
            seconds: [25.0, 25.07, 25.15, 25.25, 25.35, 25.45]),
        Shot(
            name: "calm-galaxy", formation: .galaxy, music: .calm,
            seconds: [25.05, 25.15, 25.3, 25.5, 25.75, 26.1]),
        Shot(
            name: "takeover", formation: .takeover, music: .house,
            seconds: [20, 25, 30.5, 32, 34, 37]),
        Shot(name: "house-rings", formation: .rings, music: .house, seconds: [20, 30, 45, 60]),
        Shot(name: "house-columns", formation: .columns, music: .house, seconds: [20, 30, 45, 60]),
        Shot(name: "house-vortex", formation: .vortex, music: .house, seconds: [20, 30, 45, 60]),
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

    /// A loud, bright house part at 123 beats a minute: a kick a beat, a clap every other one,
    /// open hats between them, and the high bands as full as the low.
    static func house(_ seconds: Double) -> LiveFeatures {
        let beat = 60.0 / 123
        func pulse(every period: Double, offset: Double = 0) -> Float {
            let since = (seconds - offset).truncatingRemainder(dividingBy: period)
            return since < 0 ? 0 : Float(exp(-since / 0.12))
        }
        let kick = pulse(every: beat)
        var bands = SIMD16<Float>(repeating: 0.85)
        for band in Orbs.lowBands { bands[band] = 0.75 + 0.2 * kick }
        return LiveFeatures(
            bands: bands, level: 0.92 + 0.05 * kick,
            onsets: SIMD3(
                kick, pulse(every: 2 * beat, offset: beat), pulse(every: beat, offset: beat / 2)),
            isTapped: true)
    }

    static func heard(_ music: Music, _ seconds: Double) -> LiveFeatures {
        switch music {
        case .calm: DirectorTests.ambient(seconds)
        case .intro: intro(seconds)
        case .hard: DirectorTests.hard(seconds)
        case .house: house(seconds)
        }
    }

    static func track(_ music: Music) -> VisualizedTrack {
        switch music {
        case .calm: OrganicStills.track("calm")
        case .intro, .hard: OrganicStills.track("hard")
        case .house: VisualizedTrack(title: "Bright", artist: "Test", genre: "House")
        }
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
                if Self.environment["VISUALIZER_FORMS_ALONE"] != nil {
                    try CannonStrips.write(
                        try Self.stills(shot, seed: seed, lever: 1),
                        to: out.appendingPathComponent("\(shot.name)-\(seed).png"))
                    continue
                }
                let columns = try [0.0, 1].map { try Self.stills(shot, seed: seed, lever: $0) }
                try CannonStrips.write(
                    zip(columns[0], columns[1]).flatMap { [$0, $1] },
                    to: out.appendingPathComponent("\(shot.name)-\(seed).png"))
            }
        }
    }

    /// How far along the formations' axis nine tenths of the flock lie, either way.
    static func ends(_ made: FlockRenderer) throws -> Float {
        let axis = FlockSpace.formationAxis(try #require(made.direction).look.geometry.axis)
        let along = try made.readPositions().map { abs(simd_dot(SIMD3($0.x, $0.y, $0.z), axis)) }
        return along.sorted()[along.count * 9 / 10]
    }

    static func stills(_ shot: Shot, seed: UInt32, lever: Double) throws -> [(CGImage, String)] {
        var tuning = TuningValues()
        tuning[.formClarity] = lever
        tuning[.hardViews] = lever
        // Nothing that holds the whole flock or hides the figure.
        tuning[.macroEvents] = 0
        tuning[.fieldTakeovers] = 0
        tuning[.cannon] = 0
        tuning[.formation] = Double(Formation.allCases.firstIndex(of: shot.formation)!)
        let render = try CorpusRender(
            particles: environment["VISUALIZER_FORMS_PARTICLES"].flatMap(Int.init) ?? 400_000,
            track: track(shot.music),
            seed: seed, map: shot.music == .intro ? map : nil, width: CannonStrips.width,
            height: CannonStrips.height,
            tuning: tuning)
        let held = Set(shot.seconds.map { Int($0 * fps) })
        let last = held.max()! + 1
        var stills: [(CGImage, String)] = []
        _ = try render.run(
            features: (0..<last).map { heard(shot.music, Double($0) / fps) },
            framesPerSecond: fps, last: last, draws: held.contains, holds: held.contains,
            onHeld: { frame, _ in
                let made = render.renderer
                let direction = try #require(made.direction)
                let organic = direction.shapeOrganic
                let fog = Fog.of(
                    pixels: try render.reducedImage(), width: PictureDescriptors.width,
                    height: PictureDescriptors.height)
                stills.append(
                    (
                        try StillImage.image(
                            try render.pixels(), width: CannonStrips.width,
                            height: CannonStrips.height),
                        String(
                            format: "fog %.2f, seed %d, %d s, lever %.0f: calm %.2f, still %.2f,"
                                + " radii %.2f, counted %.2f, lens %.2f,"
                                + " camera %.2f, on %.2f, tight %.2f, loose %.2f, tendril %.2f,"
                                + " pull %.2f, bound %.2f of %.2f, reach %.2f, ends %.2f",
                            fog, seed, frame / 60, lever, made.director.shown.calm,
                            made.director.cuts.still, organic.formRadii, made.measuredFog ?? 0,
                            direction.fieldOfView, direction.camera.distance, organic.a.x,
                            organic.a.y, organic.a.z, organic.a.w,
                            direction.ambience.formationPull,
                            made.body.shown.outline.amount, made.body.shown.outline.stretch,
                            made.flockReach ?? 0, try ends(made))
                    ))
            },
            onStep: { frame, _ in
                // The haze a burst's scatter leaves over a takeover's field.
                if shot.name == "takeover", frame == 30 * 60 {
                    render.renderer.events.startBurst(size: 1)
                }
                // A shock of its own on calm music, whose kicks start none.
                if shot.name == "calm-galaxy", frame == 25 * 60 {
                    render.renderer.events.startShock(
                        at: render.renderer.orbs.orbs[0].position, size: 1)
                }
            })
        return stills
    }
}
