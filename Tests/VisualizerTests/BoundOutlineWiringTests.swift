import Foundation
import Metal
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// Bound Outline (ADR 0462) reaches the pass after the steer: on calm music with the director
/// on, the flock stretches along the outline's long axis, where with the lever at 0 the sphere
/// holds it as round as its forms make it, and a free look's body grows (ADR 0614).
@Suite(.serialized, .largeStack) struct BoundOutlineWiringTests {
    struct Run {
        var amount: Float
        var marker: Float
        /// How far the last step's body gives up the bound for a growth of its own.
        var grown: Float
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

    static func run(lever: Double, grows: Bool = false) throws -> Run {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 20_000)
        made.tuning[.director] = 1
        made.tuning[.boundOutline] = lever
        // The flocks out of the body (ADR 0629) have no outline.
        made.tuning[.manyFlocks] = 0
        if !grows { made.directing = { $0.body.free = FreeGrowth.Frame() } }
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
            grown: try #require(made.lastStep).strands.3.w,
            axis: outline.axis, points: points.map { $0 - centre })
    }

    /// Form Clarity draws the bound out along the tunnel's walls (ADR 0513): on calm music, whose
    /// free flock stayed in the middle, it runs past the sphere's ends, and none is lost.
    @Test func theTunnelsFlockRunsFartherDownItsWalls() throws {
        func ends(clarity: Double) throws -> (walls: Float, band: Float, past: Float) {
            let made = try FlockRenderer(
                device: FlockRenderer.systemDevice(), particleCount: 20_000)
            made.tuning[.director] = 1
            made.tuning[.formClarity] = clarity
            made.tuning[.manyFlocks] = 0
            made.tuning[.macroEvents] = 0
            made.tuning[.fieldTakeovers] = 0
            made.tuning[.formation] = Double(Formation.allCases.firstIndex(of: .tunnel)!)
            var shaping = AudioShaping()
            let dt: Float = 1.0 / 30
            // The flock streams down the walls and back, so one frame's reach says little.
            var past: [Float] = []
            for batch in 0..<30 {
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
                guard batch >= 15 else { continue }
                let axis = FlockSpace.formationAxis(
                    try #require(made.direction).look.geometry.axis)
                let beyond = try made.readPositions().filter {
                    abs(simd_dot(SIMD3($0.x, $0.y, $0.z), axis)) > FlockRenderer.sphereRadius
                }
                past.append(Float(beyond.count) / 20_000)
            }
            #expect(try made.readPositions().allSatisfy { $0.x.isFinite && $0.y.isFinite })
            let body = made.body.shown
            return (body.outline.walls, body.band, past.reduce(0, +) / Float(past.count))
        }
        let (was, now) = (try ends(clarity: 0), try ends(clarity: 1))
        print("tunnel's ends: \(was) to \(now)")
        #expect(was.walls == 0 && now.walls > 0.9 && now.band < 0.1)
        // Without the outline it is 0.0043 to 0.0068 of the flock, by the Mac and the draw; with it,
        // 0.0145 to 0.0155.
        #expect(now.past > 1.5 * was.past + 0.003, "\(was.past) to \(now.past)")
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
        #expect(stretched > 1.08 * round, "\(round) to \(stretched)")
        let grown = try Self.run(lever: 1, grows: true)
        // The growth's pass runs on the free body alone, in place of the outline's.
        #expect(grown.grown > 0.5 && outlined.grown == 0, "\(grown.grown)")
        for run in [outlined, grown] {
            #expect(run.points.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite })
        }
    }
}
