import Foundation
import Metal
import TestSupport
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The snare's spray (ADR 0430) from the director to the steer pass, on this Mac's GPU.
@Suite(.largeStack) struct SnareSprayWiringTests {
    static let step: Float = 1.0 / 60

    /// One heard snare's throw under a spray the director is held to, 16k particles, each
    /// against the same run at Snare Twist 0 (`aHeardSnaresThrowMovesParticlesEachTheirOwnWay`'s
    /// music). The renderer reads each of the spray's values:
    /// - the way: a step of a quarter turn throws the flock along the camera's up, not its
    ///   right (mutation: `snareThrow.start` without `way:` throws it along the right);
    /// - the spread: at the whole spread the mean move is small beside the moves, where along
    ///   one way it is not, and the affine share is no higher (mutations: `start` without
    ///   `spread:`; `snareThrow` in the kernel never taking `sprayWay`);
    /// - the size: at size 0.5 the moves are about half (mutation: the director leaving the
    ///   spray's `scale` out of the sweep's size).
    /// With the spread at 0 the lanes are those of the throw before ADR 0430, bit for bit:
    /// the way the camera's right, signed, and the axis its up with w 0.
    @Test(.timeLimit(.minutes(1))) func theRendererThrowsTheWayTheSizeAndTheSpreadDirected()
        throws
    {
        let snare = DrumReading(
            kick: 0, snare: 0.8, hat: 0, kickConfidence: 0, snareConfidence: 0.5,
            hatConfidence: 0)
        let quietFrames = 180
        func features(_ frame: Int) -> LiveFeatures {
            guard frame >= quietFrames else {
                return LiveFeatures(
                    bands: SIMD16(repeating: 0.05), level: 0.05, onsets: .zero, isTapped: true)
            }
            let beatFrames = 30
            let kick = Float(exp(-Double(frame % beatFrames) * Double(Self.step) / 0.15))
            var bands = SIMD16<Float>(repeating: 0.5)
            for band in 0..<5 { bands[band] = 0.6 + 0.3 * kick }
            var made = LiveFeatures(
                bands: bands, level: 0.8, onsets: SIMD3(kick, 0, 0), isTapped: true)
            if frame % beatFrames == beatFrames / 2 { made.drums = snare }
            return made
        }
        let after = Int((SnareThrow.push / Self.step).rounded(.up)) + 1
        func run(_ spray: SnareSpray.Draw, twist: Double = 1, frames: Int? = nil) throws -> (
            first: Int?, positions: [SIMD3<Float>], step: FlockUniforms
        ) {
            let made = try FlockRenderer(
                device: FlockRenderer.systemDevice(), particleCount: 16384)
            made.tuning.silenceSwarm()
            made.tuning[.director] = 1
            made.tuning[.snareTwist] = twist
            var first: Int?
            let commands = try #require(made.makeCommandBuffer())
            for frame in 0..<(frames ?? 1200) {
                // The renderer makes its director at its first directed frame.
                if frame == 1 { made.director.heardSnare.spray.pinned = spray }
                made.encodeStep(features: features(frame), dt: Self.step, on: commands)
                if first == nil, let started = made.direction?.snareTwist, abs(started) > 0.02 {
                    first = frame
                }
                if frames == nil, let first, frame >= first + after { break }
            }
            commands.commit()
            commands.waitUntilCompleted()
            let positions = try made.readPositions().map { SIMD3($0.x, $0.y, $0.z) }
            return (first, positions, try #require(made.lastStep))
        }
        let sides = try run(.sides)
        let first = try #require(sides.first, "no throw started")
        let frames = first + after + 1
        let still = try run(.sides, twist: 0, frames: frames)
        func moves(_ thrown: [SIMD3<Float>]) -> [SIMD3<Float>] {
            zip(thrown, still.positions).map { $0 - $1 }
        }
        func xyz(_ lane: SIMD4<Float>) -> SIMD3<Float> { SIMD3(lane.x, lane.y, lane.z) }
        func meanMove(_ moves: [SIMD3<Float>]) -> SIMD3<Float> {
            moves.reduce(.zero, +) / Float(moves.count)
        }
        func rms(_ moves: [SIMD3<Float>]) -> Float {
            (moves.reduce(0) { $0 + simd_length_squared($1) } / Float(moves.count)).squareRoot()
        }
        let right = xyz(sides.step.snareWay)
        let up = xyz(sides.step.snareAxis)
        #expect(sides.step.snareAxis.w == 0)
        #expect(abs(abs(simd_dot(right, up))) < 1e-5 && abs(simd_length(right) - 1) < 1e-5)
        let alongSides = meanMove(moves(sides.positions))
        #expect(simd_dot(alongSides, right) > 0.003 * FlockSpace.sphereRadius)

        // A step of a quarter turn from the camera's right, held by the pin at angle 0.
        let quarter = SnareSpray.Draw(scheme: .steps, turn: .pi / 2, size: 1, spread: 0)
        let stepped = try run(quarter, frames: frames)
        #expect(stepped.first == first)
        let way = xyz(stepped.step.snareWay)
        #expect(simd_length(way - up) < 1e-4, "\(way) against the up \(up)")
        let alongStep = meanMove(moves(stepped.positions))
        #expect(
            simd_dot(alongStep, up) > 0.003 * FlockSpace.sphereRadius
                && abs(simd_dot(alongStep, right)) < 0.3 * simd_dot(alongStep, up),
            "a mean move of \(alongStep): \(simd_dot(alongStep, up)) up, \(simd_dot(alongStep, right)) right"
        )

        let around = try run(
            SnareSpray.Draw(scheme: .around, turn: 0, size: 1, spread: 1), frames: frames)
        #expect(around.step.snareAxis.w == 1)
        let aroundMoves = moves(around.positions)
        let sidesMoves = moves(sides.positions)
        let aroundShare = simd_length(meanMove(aroundMoves)) / rms(aroundMoves)
        let sidesShare = simd_length(alongSides) / rms(sidesMoves)
        #expect(
            aroundShare < 0.5 * sidesShare,
            "the mean move over the rms: \(aroundShare) all round, \(sidesShare) to the sides")
        let affine = HitStills.rigidity(aroundMoves, at: still.positions).affine
        let sidesAffine = HitStills.rigidity(sidesMoves, at: still.positions).affine
        #expect(affine <= sidesAffine + 0.02, "affine \(affine) against \(sidesAffine)")

        let half = try run(
            SnareSpray.Draw(scheme: .sides, turn: 0, size: 0.5, spread: 0), frames: frames)
        let ratio = rms(moves(half.positions)) / rms(sidesMoves)
        #expect(ratio > 0.35 && ratio < 0.65, "half the size moves \(ratio) as far")
    }
}
