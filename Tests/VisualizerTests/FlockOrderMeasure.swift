import Analysis
import Foundation
import Metal
import Testing
import simd

@testable import Choreography
@testable import Visualizer

/// How ordered a flock is, stepped in a test scene with no director and no audio (plan entry 6).
enum FlockOrderMeasure {
    /// The whole flock's mean heading's length, and over cells a fifth of a unit wide, of 20
    /// particles or more, the mean and the spread of each cell's: about 0.15 to 0.2 is random,
    /// 1 a stream.
    struct Order: CustomStringConvertible {
        var whole: Float
        var cells: Float
        var spread: Float

        var description: String {
            String(format: "whole %.2f cells %.2f spread %.2f", whole, cells, spread)
        }
    }

    /// The order after `frames` steps of `scene` with `set` over it.
    static func order(
        _ scene: TestScene, _ set: [Tune: Double], frames: Int = 600, particles: Int = 32768
    ) throws -> Order {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: particles)
        made.tuning = scene.values(keeping: made.tuning)
        for (tune, value) in set { made.tuning[tune] = value }
        let silence = LiveFeatures(bands: .zero, level: 0, onsets: .zero, isTapped: false)
        var commands = try #require(made.makeCommandBuffer())
        for frame in 0..<frames {
            made.encodeStep(features: silence, dt: 1.0 / 60, on: commands)
            if frame % 100 == 99 {
                commands.commit()
                commands.waitUntilCompleted()
                commands = try #require(made.makeCommandBuffer())
            }
        }
        commands.commit()
        commands.waitUntilCompleted()
        return order(positions: try made.readPositions(), velocities: try made.readVelocities())
    }

    /// The order of particles at `positions` moving at `velocities`.
    static func order(positions: [SIMD4<Float>], velocities: [SIMD4<Float>]) -> Order {
        let headings = velocities.map { velocity -> SIMD3<Float> in
            let v = SIMD3(velocity.x, velocity.y, velocity.z)
            return v / max(simd_length(v), 1e-6)
        }
        let whole = simd_length(headings.reduce(.zero, +)) / Float(headings.count)
        var sums: [SIMD3<Int32>: (SIMD3<Float>, Float)] = [:]
        for (p, heading) in zip(positions, headings) {
            let cell = SIMD3<Int32>(
                Int32((p.x * 5).rounded(.down)), Int32((p.y * 5).rounded(.down)),
                Int32((p.z * 5).rounded(.down)))
            let (sum, count) = sums[cell] ?? (.zero, 0)
            sums[cell] = (sum + heading, count + 1)
        }
        let orders = sums.values.filter { $0.1 >= 20 }.map { simd_length($0.0) / $0.1 }
        let mean = orders.reduce(0, +) / Float(orders.count)
        let variance = orders.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Float(orders.count)
        return Order(whole: whole, cells: mean, spread: variance.squareRoot())
    }
}
