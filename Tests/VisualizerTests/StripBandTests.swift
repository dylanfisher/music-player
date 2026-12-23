import Foundation
import Testing
import simd

@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// The Möbius strip held through long calm music (ADR 0513): its stream runs one way round, so
/// the flock stays spread along the whole band.
@Suite(.largeStack) struct StripBandTests {
    /// Each eighth of the way round the band's share of the particles near it, 1 for an even
    /// one, and the share of the flock that is loose of it.
    static func band(
        _ step: FlockUniforms, _ positions: [SIMD4<Float>]
    ) -> (eighths: [Float], loose: Float) {
        let space = FieldFormSight.Space(step)
        var counts = [Float](repeating: 0, count: 8)
        for position in positions {
            let q =
                space.local(SIMD3(position.x, position.y, position.z)) / step.shapeWeights.z
            // The strip's center circle, as `organicMobius` has it.
            let out = simd_length(SIMD2(q.y, q.z)) - 0.55 * (1 + step.shapeForm.x)
            guard simd_length(SIMD2(q.x, out)) < 0.35 else { continue }
            counts[min(Int((atan2(q.z, q.y) + .pi) / (2 * .pi) * 8), 7)] += 1
        }
        let near = counts.reduce(0, +)
        return (
            counts.map { $0 / max(near, 1) * 8 }, 1 - near / Float(max(positions.count, 1))
        )
    }

    /// At 40, 60 and 90 s of calm music every eighth of the band keeps particles and none takes
    /// most of them, with some loose round it. Fails with the travel left to roll: an eighth
    /// then holds four to seven times its share and others none.
    @Test(arguments: [UInt32(7), 21]) func theBandStaysPeopledAllRound(seed: UInt32) throws {
        let made = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: 20_000)
        // A composition gathers the flock to one side of the band on purpose (ADR 0525).
        let held: [Tune] = [.macroEvents, .fieldTakeovers, .cannon, .ikebana]
        for tune in held { made.tuning[tune] = 0 }
        made.tuning[.formation] = Double(Formation.allCases.firstIndex(of: .mobius)!)
        made.follow(track: OrganicStills.track("calm"), seed: seed)
        var shaping = AudioShaping()
        let dt = 1.0 / 30
        for second in 1...90 {
            try autoreleasepool {
                let commands = try #require(made.makeCommandBuffer())
                for frame in 0..<30 {
                    let at = Double(second - 1) + Double(frame) * dt
                    let features = shaping.features(
                        live: DirectorTests.ambient(at), mode: .live,
                        smoothingSeconds: made.tuning[.audioSmoothing], dt: dt)
                    made.songPosition = SongPosition(seconds: at, seeks: 0)
                    made.encodeStep(features: features, dt: Float(dt), on: commands)
                }
                commands.commit()
                commands.waitUntilCompleted()
            }
            guard [40, 60, 90].contains(second) else { continue }
            let (eighths, loose) = Self.band(
                try #require(made.lastStep), try made.readPositions())
            print("strip at \(second) s, seed \(seed): \(eighths), loose \(loose)")
            #expect(eighths.min()! > 0.1 && eighths.max()! < 2.5, "\(second) s: \(eighths)")
            #expect(loose > 0.03 && loose < 0.5, "\(second) s: \(loose)")
        }
    }
}
