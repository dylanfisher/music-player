import Foundation
import Metal
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// Spike 28 (populations), opt-in: `VISUALIZER_POPULATIONS_HASH=1 ./scripts/test --filter
/// PopulationsHash`. Prints a hash of every particle's position and light, every 25 frames over 400, of
/// 16k particles with the species on, so a build with the spike at Populations 0 can be held
/// against one without it, bit for bit, on this Mac's GPU. Measures only.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_POPULATIONS_HASH"] != nil),
    .serialized, .largeStack)
struct PopulationsHash {
    static let step: Float = 1.0 / 60

    static func features(_ frame: Int) -> LiveFeatures {
        let kick = Float(exp(-Double(frame % 30) * Double(step) / 0.15))
        var bands = SIMD16<Float>(repeating: 0.3)
        for band in 0..<5 { bands[band] = 0.5 + 0.4 * kick }
        for band in 6..<10 { bands[band] = 0.4 + 0.3 * Float(sin(Double(frame) * 0.05)) }
        return LiveFeatures(bands: bands, level: 0.8, onsets: SIMD3(kick, 0, 0), isTapped: true)
    }

    static func hash(_ values: [SIMD4<Float>]) -> UInt64 {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for value in values {
            for lane in [value.x, value.y, value.z] {
                hash = (hash ^ UInt64(lane.bitPattern)) &* 0x100_0000_01b3
            }
        }
        return hash
    }

    @Test(arguments: ["director-off", "director-on"]) func hashThePositions(_ name: String) throws {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 16384)
        made.tuning[.director] = name == "director-on" ? 1 : 0
        made.tuning[.speciesLife] = 1
        var line = "populations hash \(name):"
        for frame in 0..<400 {
            let commands = try #require(made.makeCommandBuffer())
            made.encodeStep(features: Self.features(frame), dt: Self.step, on: commands)
            commands.commit()
            commands.waitUntilCompleted()
            if frame % 25 == 24 {
                line += String(
                    format: " %016llx/%016llx", Self.hash(try made.readPositions()),
                    Self.hash(try made.readLights()))
            }
        }
        print(line)
    }
}
