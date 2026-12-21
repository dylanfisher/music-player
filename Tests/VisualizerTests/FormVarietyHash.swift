import Foundation
import Metal
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// Form Variety (`FormVariety`), opt-in: `VISUALIZER_FORM_VARIETY_HASH=1 ./scripts/test --filter
/// FormVarietyHash`. Prints a hash of every particle's position and light, every 50 frames over
/// 400, of 16k particles on the rings and on the lattice as one body with the flock, so a build
/// with Form Variety at 0 can be held against one without it, bit for bit, on this Mac's GPU.
/// Measures only.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_FORM_VARIETY_HASH"] != nil),
    .serialized, .largeStack)
struct FormVarietyHash {
    @Test(arguments: [Formation.rings, .lattice]) func hashThePositions(_ formation: Formation)
        throws
    {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 16384)
        made.tuning[.director] = 0
        made.tuning[.formVariety] = 0
        made.tuning.silenceSwarm()
        made.tuning[.formation] = Double(Formation.allCases.firstIndex(of: formation)!)
        var line = "form variety hash \(formation):"
        for frame in 0..<400 {
            let commands = try #require(made.makeCommandBuffer())
            made.encodeStep(features: PopulationsHash.features(frame), dt: 1.0 / 60, on: commands)
            commands.commit()
            commands.waitUntilCompleted()
            if frame % 50 == 49 {
                line += String(
                    format: " %016llx/%016llx", PopulationsHash.hash(try made.readPositions()),
                    PopulationsHash.hash(try made.readLights()))
            }
        }
        print(line)
    }
}
