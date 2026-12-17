import Foundation
import Testing

@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// The sphere with a ring of 7 orbs in hard techno at chosen seconds, opt-in:
/// `VISUALIZER_SPHERE_STILLS=<folder> VISUALIZER_SPHERE_TIMES=96,100,112 ./scripts/test --filter
/// SphereGiveStills`. A still of each second, `<second>.png`, with its occupancy in
/// `occupancy.txt`.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_SPHERE_STILLS"] != nil),
    .serialized, .largeStack)
struct SphereGiveStills {
    @Test func drawTheSphereWithARingOfSeven() throws {
        let environment = ProcessInfo.processInfo.environment
        let out = URL(
            fileURLWithPath: try #require(environment["VISUALIZER_SPHERE_STILLS"]))
        let times = Set(
            try #require(environment["VISUALIZER_SPHERE_TIMES"]).split(separator: ",")
                .compactMap { Double($0) })
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        var text = ""
        _ = try HardTechnoRun.play(
            seconds: (times.max() ?? 0) + 1,
            configure: HardTechnoRun.holdingSphere(orbs: 7, in: .ring)
        ) { made, now, occupancy in
            guard times.contains(now) else { return }
            let target = try made.makeTarget(width: 960, height: 540)
            let commands = try #require(made.makeCommandBuffer())
            // A step of zero draws the same flock again.
            made.encodeFrame(
                into: target, features: DirectorTests.hard(now), dt: 0, headroom: 1, on: commands)
            commands.commit()
            commands.waitUntilCompleted()
            let image = try StillImage.image(
                try made.pixels(of: target), width: 960, height: 540)
            try StillImage.writePNG(
                image, to: out.appendingPathComponent(String(format: "%.0f.png", now)))
            text += String(format: "%.0f s: occupancy %.3f\n", now, occupancy)
        }
        try text.write(
            to: out.appendingPathComponent("occupancy.txt"), atomically: true, encoding: .utf8)
    }
}
