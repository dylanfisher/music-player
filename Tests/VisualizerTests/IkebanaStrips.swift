import CoreGraphics
import Foundation
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// The compositions (ADR 0523) as stills, opt-in: `VISUALIZER_IKEBANA=<folder> ./scripts/test
/// --filter '^VisualizerTests\.IkebanaStrips'`. Generated calm, medium and hard music, or
/// `course`, a build and a breakdown, the director on, a look held and every showing a composition, four
/// seeds. Each `<formation>-<music>-<lever>.png` has a row a seed, at 14, 20 and 26 s.
/// `VISUALIZER_IKEBANA_FORMS`, `_MUSIC`, `_LEVERS`, `_SEEDS`, `_SECONDS` and `_PARTICLES`
/// narrow it, and `_TUNE`, as `slowBody=1`, sets the panel. A song's map as `_MUSIC`, a path to a
/// `.plist`, is played from `_FROM` seconds in. Measures only.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_IKEBANA"] != nil),
    .serialized, .largeStack)
struct IkebanaStrips {
    static let fps = 60.0
    static let held = list("SECONDS", "14,20,26").map { Int($0)! * Int(fps) }
    static let cell = 640

    static func list(_ key: String, _ others: String) -> [String] {
        (ProcessInfo.processInfo.environment["VISUALIZER_IKEBANA_" + key] ?? others)
            .split(separator: ",").map(String.init)
    }

    @Test func drawTheCompositions() throws {
        let folder = try #require(ProcessInfo.processInfo.environment["VISUALIZER_IKEBANA"])
        let out = URL(fileURLWithPath: folder)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let particles = Int(Self.list("PARTICLES", "1000000")[0])!
        for form in Self.list("FORMS", "field,cells,galaxy") {
            for music in Self.list("MUSIC", "calm,medium") {
                for lever in Self.list("LEVERS", "1,0") {
                    let rows = try Self.list("SEEDS", "7,21,33,45").map {
                        try Self.stills(
                            Formation(rawValue: form)!, music, seed: UInt32($0)!,
                            lever: Double(lever)!, particles: particles)
                    }
                    let played = URL(fileURLWithPath: music).deletingPathExtension()
                    let name = "\(form)-\(played.lastPathComponent)-\(lever).png"
                    try Self.write(rows, to: out.appendingPathComponent(name))
                }
            }
        }
    }

    static func stills(
        _ formation: Formation, _ music: String, seed: UInt32, lever: Double, particles: Int
    ) throws -> [(CGImage, String)] {
        var tuning = TuningValues()
        tuning[.ikebana] = lever
        // Nothing that holds the whole flock.
        tuning[.macroEvents] = 0
        tuning[.fieldTakeovers] = 0
        tuning[.formation] = Double(Formation.allCases.firstIndex(of: formation)!)
        for held in list("TUNE", "") {
            let pair = held.split(separator: "=").map(String.init)
            tuning[Tune(rawValue: pair[0])!] = Double(pair[1])!
        }
        let map =
            try music.hasSuffix(".plist")
            ? PropertyListDecoder().decode(
                SongMap.self, from: Data(contentsOf: URL(fileURLWithPath: music))) : nil
        let from = map == nil ? 0 : Double(list("FROM", "40")[0])!
        let render = try CorpusRender(
            particles: particles,
            track: music == "medium"
                ? VisualizedTrack(title: "Medium", artist: "Test", genre: "House")
                : OrganicStills.track(music == "hard" ? "hard" : "calm"),
            seed: seed, map: map, width: CannonStrips.width, height: CannonStrips.height,
            tuning: tuning)
        let source: (Double) -> LiveFeatures =
            switch music {
            case "medium": { CellFoamTests.busy($0) }
            case "hard": { DirectorTests.hard($0) }
            case "course": { Self.course($0) }
            default:
                { seconds in
                    map.map { LocalTimeStrips.music($0, from + seconds) }
                        ?? DirectorTests.ambient(seconds)
                }
            }
        var stills: [(CGImage, String)] = []
        _ = try render.run(
            features: (0...held.max()!).map { source(Double($0) / fps) }, framesPerSecond: fps,
            position: map.map { _ in { from + Double($0) / fps } }, draws: { held.contains($0) },
            holds: { held.contains($0) },
            onHeld: { frame, _ in
                let made = render.renderer
                let showing = made.director.ikebana
                let image = try StillImage.image(
                    try render.pixels(), width: CannonStrips.width, height: CannonStrips.height)
                let label = String(
                    format: "%d %ds %.2f way %.1f,%.1f fill %.2f off %.2f pare %.2f"
                        + " long %.2f droop %.2f lit %.2f calm %.2f swim %.2f trace %.2f",
                    seed, frame / 60, showing.share, showing.active.place.way.x,
                    showing.active.place.way.y, showing.active.place.fill,
                    showing.active.place.off, showing.active.pare,
                    showing.course.shown.x, showing.course.shown.y, made.litShare ?? 0,
                    made.direction?.ambience.calm ?? 0, made.direction?.swimmerShowing ?? 0,
                    made.direction?.tracerShowing.share ?? 0)
                print("ikebana \(formation.rawValue) \(music) \(lever) \(label)")
                stills.append((try StillImage.scaled(image, longEdge: cell), label))
            },
            // The first frame makes the director anew.
            onStep: { frame, _ in
                if frame == 1 { render.renderer.director.ikebana.always = true }
            })
        return stills
    }

    /// Calm music that builds slowly for 34 s, then loses its low end and its beat for the rest:
    /// a build and a breakdown the cues hear.
    static func course(_ seconds: Double) -> LiveFeatures {
        let along = Float(min(seconds / 34, 1))
        var features = DirectorTests.ambient(seconds)
        let fallen = seconds >= 34
        features.bands = SIMD16(repeating: fallen ? 0.3 : 0.35 + 0.3 * along)
        for band in Orbs.lowBands { features.bands[band] = fallen ? 0.1 : 0.4 + 0.4 * along }
        features.level = fallen ? 0.6 : 0.65 + 0.27 * along
        if fallen { features.onsets = .zero }
        return features
    }

    static func write(_ rows: [[(CGImage, String)]], to url: URL) throws {
        let height = cell * CannonStrips.height / CannonStrips.width
        let line = height + 18
        let context = try StillImage.context(
            width: cell * held.count, height: line * rows.count)
        for (row, stills) in rows.enumerated() {
            for (column, still) in stills.enumerated() {
                let (x, y) = (column * cell, (rows.count - 1 - row) * line)
                context.draw(still.0, in: CGRect(x: x, y: y, width: cell - 2, height: height))
                StillImage.label(
                    still.1, in: context, x: CGFloat(x + 4), y: CGFloat(y + height + 4))
            }
        }
        try StillImage.writePNG(try #require(context.makeImage()), to: url)
    }
}

/// What the growth costs, opt-in: `VISUALIZER_GROWTH_COST=1 ./scripts/test --filter
/// '^VisualizerTests\.BodyGrowthCost'`. The whole step's GPU time at 2M on calm music with the
/// growth's pass, the outline's in its place, and neither, taken in turn on one flock, so
/// another load on the GPU falls on all three. Measures only.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_GROWTH_COST"] != nil),
    .serialized, .largeStack)
struct BodyGrowthCost {
    @Test func timeTheStep() throws {
        let made = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: 2_000_000)
        made.tuning[.macroEvents] = 0
        made.tuning[.fieldTakeovers] = 0
        made.tuning[.formation] = Double(Formation.allCases.firstIndex(of: .field)!)
        var times: [[Double]] = [[], [], []]
        for frame in 0..<1800 {
            if frame == 1 { made.director.ikebana.always = true }
            try autoreleasepool {
                let live = DirectorTests.ambient(Double(frame) / 60)
                var u = made.makeUniforms(live, dt: 1 / 60, headroom: 1, width: 960, height: 540)
                let turn = frame / 10 % 3
                if frame >= 900 {
                    #expect(BodyGrowthShaders.runs(u) && BoundOutlineShaders.runs(u))
                    if turn > 0 { u.strands.3 = .zero }
                    if turn > 1 { u.outline = .zero }
                }
                let commands = try #require(made.makeCommandBuffer())
                made.encodeStep(&u, on: commands)
                commands.commit()
                commands.waitUntilCompleted()
                if frame >= 900 {
                    times[turn].append(1000 * (commands.gpuEndTime - commands.gpuStartTime))
                }
            }
        }
        for (name, all) in zip(["growth", "outline", "neither"], times) {
            let sorted = all.sorted()
            print(
                String(
                    format: "growth cost %@: mean %.3f median %.3f p95 %.3f worst %.3f ms", name,
                    all.reduce(0, +) / Double(all.count), sorted[all.count / 2],
                    sorted[all.count * 95 / 100], sorted.last!))
        }
    }
}
