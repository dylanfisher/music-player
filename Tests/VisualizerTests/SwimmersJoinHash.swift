import Foundation
import Testing

@testable import Choreography
@testable import Visualizer

/// Swimmers Join at 0 (ADR 0464), opt-in: `VISUALIZER_SWIMJOIN_HASH=1 ./scripts/test --filter
/// SwimmersJoinHash`. Prints a hash of every particle's position and light, every 50 frames
/// over 600, of 16k particles under a swimmers draw with shoot-offs, Swimmers feel the body at
/// its default, so a build with the join at 0 can be held against one without it, bit for bit,
/// on this Mac's GPU. Measures only.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_SWIMJOIN_HASH"] != nil),
    .serialized, .largeStack)
struct SwimmersJoinHash {
    @Test func hashThePositions() throws {
        let made = try SwimmersWiringTests.renderer()
        made.tuning[.swimmersJoin] = 0
        let draw = Swimmers.Draw(
            share: 0.4, drums: 0.5, shootChance: 1, shootSize: 1, shootShare: 0.5)
        var line = "swimmers join hash:"
        for frame in 0..<600 {
            if frame == 1 { made.director.heardSnare.swimmers.pinned = draw }
            let commands = try #require(made.makeCommandBuffer())
            made.encodeStep(
                features: SwimmersWiringTests.features(frame), dt: SwimmersWiringTests.step,
                on: commands)
            commands.commit()
            commands.waitUntilCompleted()
            if frame % 50 == 49 {
                line += String(
                    format: " %016llx/%016llx",
                    PopulationsHash.hash(try made.readPositions()),
                    PopulationsHash.hash(try made.readLights()))
            }
        }
        print(line)
    }
}
