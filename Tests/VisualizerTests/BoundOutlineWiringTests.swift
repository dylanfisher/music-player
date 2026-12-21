import Foundation
import Metal
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// Bound Outline (ADR 0462) reaches the pass after the steer: on calm music with the director
/// on, the flock stretches along the outline's long axis, where with the lever at 0 the sphere
/// holds it as round as its forms make it.
@Suite(.serialized, .largeStack) struct BoundOutlineWiringTests {
    struct Run {
        var amount: Float
        var marker: Float
        var axis: SIMD3<Float>
        /// Every particle's place from the flock's centre.
        var points: [SIMD3<Float>]

        /// How much farther the flock reaches along `axis` than across it: the root mean
        /// square of the one over that of the other, each per dimension.
        func stretch(along axis: SIMD3<Float>) -> Float {
            var (along, across): (Float, Float) = (0, 0)
            for point in points {
                let on = simd_dot(point, axis)
                along += on * on
                across += simd_length_squared(point) - on * on
            }
            return (along / (across / 2)).squareRoot()
        }
    }

    static func run(lever: Double) throws -> Run {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 20_000)
        made.tuning[.director] = 1
        made.tuning[.boundOutline] = lever
        // The scene is quiet, where the budget of answers holds the outline back (ADR 0482):
        // Answer Budget 0 measures the outline lever alone.
        made.tuning[.answerBudget] = 0
        var shaping = AudioShaping()
        let dt: Float = 1.0 / 30
        for batch in 0..<24 {
            try autoreleasepool {
                let commands = try #require(made.makeCommandBuffer())
                for step in 0..<30 {
                    let features = shaping.features(
                        live: DirectorTests.ambient(Double(batch * 30 + step) * Double(dt)),
                        mode: .live, smoothingSeconds: made.tuning[.audioSmoothing],
                        dt: Double(dt))
                    made.encodeStep(features: features, dt: dt, on: commands)
                }
                commands.commit()
                commands.waitUntilCompleted()
            }
        }
        let points = try made.readPositions().map { SIMD3($0.x, $0.y, $0.z) }
        let centre = points.reduce(SIMD3<Float>.zero, +) / Float(points.count)
        let outline = made.body.shown.outline
        return Run(
            amount: outline.amount, marker: made.direction?.value(of: .boundOutline) ?? -1,
            axis: outline.axis, points: points.map { $0 - centre })
    }

    @Test func theLeverStretchesTheFlockAlongTheOutline() throws {
        let sphere = try Self.run(lever: 0)
        let outlined = try Self.run(lever: 1)
        let (round, stretched) = (
            sphere.stretch(along: outlined.axis), outlined.stretch(along: outlined.axis)
        )
        print("bound outline: stretch \(round) to \(stretched), amount \(outlined.amount)")
        #expect(sphere.amount == 0 && sphere.marker == 0)
        #expect(outlined.amount > 0.5 && outlined.marker > 0.5, "\(outlined.amount)")
        #expect(stretched > 1.1 * round, "\(round) to \(stretched)")
        #expect(outlined.points.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite })
    }
}
