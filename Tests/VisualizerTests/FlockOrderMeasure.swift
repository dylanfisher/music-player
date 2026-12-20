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
        let made = try stepped(scene, set, frames: frames, particles: particles)
        return order(positions: try made.readPositions(), velocities: try made.readVelocities())
    }

    /// The flock after `frames` steps of `scene` with `set` over it, `steer` changing the
    /// steer pass's uniforms each step.
    static func stepped(
        _ scene: TestScene, _ set: [Tune: Double], frames: Int = 600, particles: Int = 32768,
        steer: ((inout FlockUniforms) -> Void)? = nil
    ) throws -> FlockRenderer {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: particles)
        made.tuning = scene.values(keeping: made.tuning)
        for (tune, value) in set { made.tuning[tune] = value }
        made.steerUniforms = steer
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
        return made
    }

    /// The mean order of the cells, of 20 particles or more, whose neighbourhood of three
    /// cells a side is the more ordered half, and of the rest: where the flock's current is
    /// coherent and where it isn't (ADR 0480).
    static func current(positions: [SIMD4<Float>], velocities: [SIMD4<Float>]) -> (
        coherent: Float, eddy: Float
    ) {
        let sums = cellSums(positions: positions, velocities: velocities)
        var pairs: [(around: Float, own: Float)] = []
        for (cell, (sum, count)) in sums where count >= 20 {
            var wide = SIMD3<Float>.zero
            var many: Float = 0
            for x in -1...1 {
                for y in -1...1 {
                    for z in -1...1 {
                        let (near, number) =
                            sums[cell &+ SIMD3(Int32(x), Int32(y), Int32(z))] ?? (.zero, 0)
                        wide += near
                        many += number
                    }
                }
            }
            pairs.append((simd_length(wide) / many, simd_length(sum) / count))
        }
        pairs.sort { $0.around < $1.around }
        let half = pairs.count / 2
        func mean(_ part: ArraySlice<(around: Float, own: Float)>) -> Float {
            part.map(\.own).reduce(0, +) / Float(part.count)
        }
        return (mean(pairs[half...]), mean(pairs[..<half]))
    }

    /// Each cell a fifth of a unit wide's sum of headings and count of particles.
    static func cellSums(positions: [SIMD4<Float>], velocities: [SIMD4<Float>]) -> [SIMD3<Int32>:
        (SIMD3<Float>, Float)]
    {
        var sums: [SIMD3<Int32>: (SIMD3<Float>, Float)] = [:]
        for (p, velocity) in zip(positions, velocities) {
            let v = SIMD3(velocity.x, velocity.y, velocity.z)
            let cell = SIMD3<Int32>(
                Int32((p.x * 5).rounded(.down)), Int32((p.y * 5).rounded(.down)),
                Int32((p.z * 5).rounded(.down)))
            let (sum, count) = sums[cell] ?? (.zero, 0)
            sums[cell] = (sum + v / max(simd_length(v), 1e-6), count + 1)
        }
        return sums
    }

    /// The order of particles at `positions` moving at `velocities`.
    static func order(positions: [SIMD4<Float>], velocities: [SIMD4<Float>]) -> Order {
        let headings = velocities.map { velocity -> SIMD3<Float> in
            let v = SIMD3(velocity.x, velocity.y, velocity.z)
            return v / max(simd_length(v), 1e-6)
        }
        let whole = simd_length(headings.reduce(.zero, +)) / Float(headings.count)
        let sums = cellSums(positions: positions, velocities: velocities)
        let orders = sums.values.filter { $0.1 >= 20 }.map { simd_length($0.0) / $0.1 }
        let mean = orders.reduce(0, +) / Float(orders.count)
        let variance = orders.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Float(orders.count)
        return Order(whole: whole, cells: mean, spread: variance.squareRoot())
    }
}
