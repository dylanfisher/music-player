import Analysis
import Foundation
import Metal
import Testing
import simd

@testable import Choreography
@testable import Visualizer

/// The tuning panel's test scenes, stepped with no director and no audio.
@Suite(.largeStack) struct TestSceneTests {
    /// How ordered the flock is after `frames` steps of `scene` with `set` over it: the whole
    /// flock's mean heading's length, and over cells a fifth of a unit wide the mean and the
    /// spread of each cell's.
    static func order(
        _ scene: TestScene, _ set: [Tune: Double], frames: Int = 600, particles: Int = 32768
    ) throws -> (whole: Float, cells: Float, spread: Float) {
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
        let positions = try made.readPositions()
        let headings = try made.readVelocities().map { velocity -> SIMD3<Float> in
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
        return (whole, mean, variance.squareRoot())
    }

    /// Every scene's settings are values of their parameters, and the director is off in each.
    @Test func everySceneLoads() {
        for scene in TestScene.allCases {
            #expect(!scene.values(keeping: TuningValues()).isOn(.director))
        }
    }

    /// The flock scene sits at its transition, where Local Order decides the side: under 0
    /// the flock's cells agree, over 0 they don't. Fails if the scene's alignment and noise
    /// leave the transition, or the steer pass drops the lever.
    @Test func localOrderTipsTheFlockScene() throws {
        let streams = try Self.order(.flock, [.localOrder: -2], frames: 1200)
        let boil = try Self.order(.flock, [.localOrder: 2], frames: 1200)
        #expect(streams.cells > boil.cells + 0.3, "\(streams) against \(boil)")
    }
}
