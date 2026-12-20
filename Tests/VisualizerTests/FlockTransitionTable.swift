import Foundation
import Testing

@testable import Choreography
@testable import Visualizer

/// Measures `FlockTransition`'s table, opt-in: `VISUALIZER_ORDER_TABLE=1 ./scripts/test --filter
/// FlockTransitionTable`. In the Flock and Noise scene, for each alignment, count and flow,
/// halves the noise's range (on a log scale) six times toward the noise at which the cells
/// score `FlockTransition.order`, one run of 600 frames a step, and prints it. Measures only.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_ORDER_TABLE"] != nil),
    .serialized, .largeStack)
struct FlockTransitionTable {
    @Test(arguments: FlockTransition.counts) func measureTheTransition(_ count: Int) throws {
        for flow in FlockTransition.flows {
            var line = "order table \(count) flow \(flow):"
            for alignment in FlockTransition.alignments {
                var (low, high) = (log(0.01), log(2.0))
                for _ in 0..<6 {
                    let noise = exp((low + high) / 2)
                    let order = try FlockOrderMeasure.order(
                        .flock,
                        [
                            .alignment: Double(alignment), .swarmJitter: noise,
                            .flowStrength: Double(flow),
                        ],
                        particles: count)
                    if order.cells > FlockTransition.order {
                        low = log(noise)
                    } else {
                        high = log(noise)
                    }
                }
                line += String(format: " %.0f: %.3f", alignment, exp((low + high) / 2))
            }
            print(line)
        }
    }
}
