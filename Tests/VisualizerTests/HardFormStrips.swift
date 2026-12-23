import CoreGraphics
import Foundation
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// The hard forms (ADR 0514) as stills, opt-in: `VISUALIZER_HARD_FORM_STRIPS=<folder>
/// ./scripts/test --filter '^VisualizerTests\.HardFormStrips'`. The generated hard music with
/// the director on, two seeds, a showing started at 10 s: rows of stills before it, as it
/// forms, as it stands and as it dissolves, the same frames with Hard Forms at 0 at the right,
/// in `hard-forms-<seed>.png`. Measures only.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_HARD_FORM_STRIPS"] != nil),
    .serialized, .largeStack)
struct HardFormStrips {
    static let environment = ProcessInfo.processInfo.environment
    static let fps = 60.0
    static let begins = 10 * 60
    static let held: [Int: String] = [
        begins - 1: "before", begins + 150: "forming", begins + 360: "standing",
        begins + 660: "standing", begins + 960: "standing",
    ]
    static let last = 62 * 60

    @Test(arguments: [UInt32(7), 21]) func drawTheForms(seed: UInt32) throws {
        let out = URL(
            fileURLWithPath: try #require(Self.environment["VISUALIZER_HARD_FORM_STRIPS"]))
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let particles =
            Self.environment["VISUALIZER_HARD_FORM_PARTICLES"].flatMap(Int.init) ?? 400_000
        // The frames the forms are half dissolved and gone at, as the first run finds them.
        var dissolving: [Int: String] = [:]
        var columns: [[(CGImage, String)]] = []
        for lever in [1.0, 0] {
            var tuning = TuningValues()
            tuning[.macroEvents] = 0
            tuning[.fieldTakeovers] = 0
            tuning[.hardForms] = 0
            if let name = Self.environment["VISUALIZER_HARD_FORM_LOOK"],
                let formation = Formation(rawValue: name)
            {
                tuning[.formation] = Double(Formation.allCases.firstIndex(of: formation)!)
            }
            let render = try CorpusRender(
                particles: particles,
                track: VisualizedTrack(title: "Hard", artist: "Test", genre: "Techno"),
                seed: seed, map: nil, width: CannonStrips.width, height: CannonStrips.height,
                tuning: tuning)
            let features = (0..<Self.last).map { DirectorTests.hard(Double($0) / Self.fps) }
            var stills: [(CGImage, String)] = []
            var shown: Float = 0
            /// Read by the renderer before each frame's step, so a frame found now is drawn.
            func wanted(_ frame: Int) -> String? { Self.held[frame] ?? dissolving[frame] }
            _ = try render.run(
                features: features, framesPerSecond: Self.fps, last: Self.last - 1,
                draws: { wanted($0) != nil }, holds: { wanted($0) != nil },
                onHeld: { frame, _ in
                    let forms = render.renderer.direction?.hardForms ?? .init()
                    stills.append(
                        (
                            try StillImage.image(
                                try render.pixels(), width: CannonStrips.width,
                                height: CannonStrips.height),
                            String(
                                format: "seed %d %@, lever %.0f, amount %.2f, %d faces, %@", seed,
                                wanted(frame)!, lever, forms.amount, forms.faces.count,
                                render.renderer.director.looks.look.formation.rawValue)
                        ))
                },
                onStep: { frame, _ in
                    if frame == Self.begins {
                        render.renderer.director.hardForms.always = true
                        render.renderer.tuning[.hardForms] = lever
                    }
                    let amount = render.renderer.direction?.hardForms.amount ?? 0
                    if lever > 0, amount > 0, shown == 0 {
                        print("hard forms \(seed): \(render.renderer.direction!.hardForms)")
                    }
                    if lever > 0, frame > Self.begins + 960, dissolving.count < 2 {
                        if amount < 0.5, shown >= 0.5 { dissolving[frame + 1] = "dissolving" }
                        if amount <= 0, shown > 0 { dissolving[frame + 60] = "gone" }
                    }
                    // One showing alone, so the last still is after it.
                    if amount == 0, shown > 0 { render.renderer.director.hardForms.always = false }
                    shown = amount
                })
            columns.append(stills)
        }
        let rows = zip(columns[0], columns[1]).flatMap { [$0, $1] }
        try CannonStrips.write(rows, to: out.appendingPathComponent("hard-forms-\(seed).png"))
    }
}
