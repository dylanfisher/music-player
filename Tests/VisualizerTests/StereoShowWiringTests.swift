import Foundation
import Metal
import TestSupport
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The stereo image shown (ADR 0444), from the director to the steer pass, on this Mac's GPU:
/// 4,096 particles over a mix panned hard left and wide, with mid and high onsets on each beat
/// and a snare from the fifth beat (`SnarePartsWiringTests`' music, panned).
@Suite(.largeStack) struct StereoShowWiringTests {
    static let step: Float = 1.0 / 60
    static let quietFrames = 240
    static let beatFrames = 30
    /// The frame the light is read at, three frames after a beat's onsets and before the
    /// first snare, and the frames after the first snare its throw is read at.
    static let lightFrame = quietFrames + 3
    static let snareFrame = quietFrames + beatFrames / 2
    static let thrownFrame = snareFrame + 4

    static func features(_ frame: Int, wide: Bool) -> LiveFeatures {
        var made = heard(frame)
        if wide {
            made.stereo.pan = SIMD3(repeating: -0.9)
            made.stereo.width = 0.7
        }
        return made
    }

    /// The music with no stereo image.
    static func heard(_ frame: Int) -> LiveFeatures {
        guard frame >= quietFrames else {
            return LiveFeatures(
                bands: SIMD16(repeating: 0.05), level: 0.05, onsets: .zero, isTapped: true)
        }
        let beat = Float(exp(-Double(frame % beatFrames) * Double(step) / 0.15))
        var bands = SIMD16<Float>(repeating: 0.5)
        for band in 0..<5 { bands[band] = 0.6 + 0.3 * beat }
        var made = LiveFeatures(
            bands: bands, level: 0.8, onsets: SIMD3(beat, beat, beat), isTapped: true)
        if frame % beatFrames == beatFrames / 2 {
            made.drums = DrumReading(
                kick: 0, snare: 0.8, hat: 0, kickConfidence: 0, snareConfidence: 0.5,
                hatConfidence: 0)
        }
        return made
    }

    struct Run {
        var lit: (positions: [SIMD4<Float>], lights: [SIMD4<Float>])
        var thrown: [SIMD3<Float>]
        var right: SIMD3<Float>
    }

    /// The particles at `lightFrame` and their places at `thrownFrame`, at `lever` on the three
    /// levers and Snare Twist `twist`, the older stereo levers at 0.
    static func run(wide: Bool, lever: Double, twist: Double = 1) throws -> Run {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 4096)
        made.tuning.silenceSwarm()
        made.tuning[.director] = 1
        made.tuning[.snareTwist] = twist
        for tune in [Tune.stereoSpread, .stereoOrbs, .stereoSides] { made.tuning[tune] = 0 }
        for tune in [Tune.stereoLight, .stereoTone, .stereoHits] { made.tuning[tune] = lever }
        var lit: ([SIMD4<Float>], [SIMD4<Float>]) = ([], [])
        var commands = try #require(made.makeCommandBuffer())
        for frame in 0...thrownFrame {
            if frame == 1 { made.director.heardSnare.target.pinned = .body }
            made.encodeStep(features: features(frame, wide: wide), dt: step, on: commands)
            if frame == lightFrame {
                commands.commit()
                commands.waitUntilCompleted()
                lit = (try made.readPositions(), try made.readLights())
                commands = try #require(made.makeCommandBuffer())
            }
        }
        commands.commit()
        commands.waitUntilCompleted()
        return Run(
            lit: lit, thrown: try made.readPositions().map { SIMD3($0.x, $0.y, $0.z) },
            right: made.cameraRight)
    }

    /// Wired through to the frame, on a mix panned hard left and wide:
    /// - the beat's onsets light the left side of the body more than the right, against the
    ///   same frame at the levers' 0 (mutation: `stereoGlow` left out of the steer pass's glow);
    /// - the right side's hue turns one way about the gray and the left's the other
    ///   (mutation: `stereoTone` left out of the light written);
    /// - the snare throws the left side further than the right, against the same run with no
    ///   snare (mutation: `stereoHitSide` left out of `snareThrow`).
    /// At the levers' 0 every particle and its light are where a mono mix puts them, to the
    /// bit (mutation: `StereoShow.step` not reading Stereo Lights Its Side).
    @Test func thePannedSideLightsTurnsAndThrowsAndAt0NothingChanges() throws {
        let took = try ContinuousClock().measure {
            let shown = try Self.run(wide: true, lever: 1)
            let off = try Self.run(wide: true, lever: 0)
            let mono = try Self.run(wide: false, lever: 1)
            #expect(off.lit.positions == mono.lit.positions && off.lit.lights == mono.lit.lights)
            #expect(off.thrown == mono.thrown)
            try check(shown, off: off, still: try Self.run(wide: true, lever: 1, twist: 0))
        }
        #expect(took < .seconds(20), "took \(took)")
    }

    private func check(_ shown: Run, off: Run, still: Run) throws {
        #expect(shown.lit.positions == off.lit.positions)
        let right = shown.right
        func side(_ p: SIMD4<Float>) -> Float {
            simd_dot(SIMD3(p.x, p.y, p.z), right) / FlockSpace.sphereRadius
        }
        // The light's rise and its hue's turn about the gray, by side, a third of a radius out.
        var rise: (left: [Float], right: [Float]) = ([], [])
        var turn: (left: [Float], right: [Float]) = ([], [])
        let gray = simd_normalize(SIMD3<Float>(1, 1, 1))
        for (index, place) in shown.lit.positions.enumerated() {
            let (a, b) = (shown.lit.lights[index], off.lit.lights[index])
            let (lightA, lightB) = (SIMD3(a.x, a.y, a.z), SIMD3(b.x, b.y, b.z))
            let x = side(place)
            guard abs(x) > 0.33, simd_reduce_add(lightB) > 1e-3 else { continue }
            let ratio = simd_reduce_add(lightA) / simd_reduce_add(lightB)
            let (chromaA, chromaB) = (
                lightA - simd_dot(lightA, gray) * gray, lightB - simd_dot(lightB, gray) * gray
            )
            let angle =
                simd_length(chromaB) > 1e-4 && simd_length(chromaA) > 1e-4
                ? atan2(simd_dot(simd_cross(chromaB, chromaA), gray), simd_dot(chromaB, chromaA))
                : 0
            if x < 0 {
                rise.left.append(ratio)
                turn.left.append(angle)
            } else {
                rise.right.append(ratio)
                turn.right.append(angle)
            }
        }
        func mean(_ values: [Float]) -> Float { values.reduce(0, +) / Float(max(values.count, 1)) }
        let (leftRise, rightRise) = (mean(rise.left), mean(rise.right))
        #expect(leftRise > 1.3 * rightRise, "light rise left \(leftRise), right \(rightRise)")
        let (leftTurn, rightTurn) = (mean(turn.left), mean(turn.right))
        #expect(rightTurn - leftTurn > 0.15, "hue turn left \(leftTurn), right \(rightTurn)")
        // The snare's throw by side: the moves against the run with no snare.
        var moves: (left: [Float], right: [Float]) = ([], [])
        for (index, place) in still.thrown.enumerated() {
            let move = simd_length_squared(shown.thrown[index] - place)
            let x = simd_dot(place, right) / FlockSpace.sphereRadius
            guard abs(x) > 0.33 else { continue }
            if x < 0 { moves.left.append(move) } else { moves.right.append(move) }
        }
        let (leftMove, rightMove) = (mean(moves.left).squareRoot(), mean(moves.right).squareRoot())
        #expect(leftMove > 2 * rightMove, "snare's move left \(leftMove), right \(rightMove)")
        print(
            String(
                format: "light rise %.3f left, %.3f right; hue turn %.3f, %.3f; "
                    + "snare's rms move %.4f, %.4f",
                leftRise, rightRise, leftTurn, rightTurn, leftMove, rightMove))
    }
}
