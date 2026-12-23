import CoreGraphics
import Foundation
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// The compositions (ADR 0523) as stills, opt-in: `VISUALIZER_IKEBANA=<folder> ./scripts/test
/// --filter '^VisualizerTests\.IkebanaStrips'`. Generated calm and medium music, the director
/// on, a look held and every showing a composition, four seeds. Each
/// `<formation>-<music>-<lever>.png` has a row a seed, at 20, 40 and 60 s.
/// `VISUALIZER_IKEBANA_FORMS`, `_MUSIC`, `_LEVERS`, `_SEEDS` and `_PARTICLES` narrow it.
/// Measures only.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_IKEBANA"] != nil),
    .serialized, .largeStack)
struct IkebanaStrips {
    static let fps = 60.0
    static let held = [20, 40, 60].map { $0 * Int(fps) }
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
                    let name = "\(form)-\(music)-\(lever).png"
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
        let render = try CorpusRender(
            particles: particles,
            track: music == "medium"
                ? VisualizedTrack(title: "Medium", artist: "Test", genre: "House")
                : OrganicStills.track("calm"),
            seed: seed, map: nil, width: CannonStrips.width, height: CannonStrips.height,
            tuning: tuning)
        let source: (Double) -> LiveFeatures =
            music == "medium" ? { CellFoamTests.busy($0) } : { DirectorTests.ambient($0) }
        var stills: [(CGImage, String)] = []
        _ = try render.run(
            features: (0...held.max()!).map { source(Double($0) / fps) }, framesPerSecond: fps,
            draws: { held.contains($0) }, holds: { held.contains($0) },
            onHeld: { frame, _ in
                let made = render.renderer
                let showing = made.director.ikebana
                let image = try StillImage.image(
                    try render.pixels(), width: CannonStrips.width, height: CannonStrips.height)
                let label = String(
                    format: "%d %ds %.2f way %.1f,%.1f fill %.2f off %.2f pare %.2f str %.2f"
                        + " lit %.2f calm %.2f",
                    seed, frame / 60, showing.share, showing.active.place.way.x,
                    showing.active.place.way.y, showing.active.place.fill,
                    showing.active.place.off, showing.active.pare,
                    made.direction?.escapeStrands.weight ?? 0, made.litShare ?? 0,
                    made.direction?.ambience.calm ?? 0)
                print("ikebana \(formation.rawValue) \(music) \(lever) \(label)")
                stills.append((try StillImage.scaled(image, longEdge: cell), label))
            },
            // The first frame makes the director anew.
            onStep: { frame, _ in
                if frame == 1 { render.renderer.director.ikebana.always = true }
            })
        return stills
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
