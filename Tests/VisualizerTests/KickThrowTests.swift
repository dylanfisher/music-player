import Foundation
import Metal
import TestSupport
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The kick's throw, each particle its own way: its lane, and from the director's kick wave to
/// the steer pass on this Mac's GPU.
@Suite(.largeStack) struct KickThrowTests {
    static let step: Float = 1.0 / 60

    /// A throw reaches its whole speed out over its push, sized by the wave and Kick Throw,
    /// then brings each particle back as far as it threw it, coming to rest; it gives way to a
    /// field form, refuses a second start while it runs, and ends. Fails if Kick Throw or the
    /// field's share is left out of the lane, a start replaces a running throw, or the throw
    /// gives less way back than out.
    @Test func aThrowGoesOutAndBackOnceAndEnds() {
        var tuning = TuningValues()
        tuning[.kickThrow] = 1
        var thrown = KickThrow()
        #expect(thrown.uniform(dt: Self.step, tuning: tuning) == .zero)
        thrown.start(size: 0.5)
        let most = KickThrow.speed * FlockSpace.sphereRadius * 0.5
        let dt: Float = 1.0 / 1200
        var speed: Float = 0
        var way: Float = 0
        var out: Float = 0
        var fastest: Float = 0
        var number: Float?
        for frame in 0..<Int((KickThrow.seconds / dt).rounded(.up)) + 2 {
            let lane = thrown.uniform(dt: dt, tuning: tuning)
            speed += lane.x * dt
            way += speed * dt
            out = max(out, way)
            fastest = max(fastest, speed)
            number = number ?? lane.w
            if lane != .zero { #expect(lane.w == number) }
            if frame < 100 { thrown.start(size: 1) }
            thrown.advance(dt: dt)
        }
        #expect(abs(fastest - most) < 1e-3 * most, "\(fastest) against \(most)")
        #expect(out > 0.03 * most, "out \(out)")
        #expect(abs(speed) < 1e-4 * most && abs(way) < 0.01 * out, "speed \(speed), way \(way)")
        #expect(thrown.uniform(dt: Self.step, tuning: tuning) == .zero)
        thrown.start(size: 1)
        thrown.advance(dt: KickThrow.push)
        var half = tuning
        half[.kickThrow] = 0.5
        #expect(
            abs(
                thrown.uniform(dt: Self.step, tuning: half).y
                    - 0.5 * thrown.uniform(dt: Self.step, tuning: tuning).y) < 1e-6)
        var off = tuning
        off[.kickThrow] = 0
        #expect(thrown.uniform(dt: Self.step, tuning: off) == .zero)
        // Under a field form it gives way by the field's share.
        #expect(thrown.uniform(dt: Self.step, tuning: tuning, giveWay: 1) == .zero)
        #expect(
            abs(
                thrown.uniform(dt: Self.step, tuning: tuning, giveWay: 0.5).y
                    - 0.5 * thrown.uniform(dt: Self.step, tuning: tuning).y) < 1e-6)
        #expect(thrown.uniform(dt: Self.step, tuning: tuning).w == (number ?? 0) + 1)
        // After a bass return the throw is lifted (ADR 0450); a lift of 1 is the throw as is.
        #expect(
            abs(
                thrown.uniform(dt: Self.step, tuning: tuning, lift: 2).x
                    - 2 * thrown.uniform(dt: Self.step, tuning: tuning).x) < 1e-4)
        #expect(
            thrown.uniform(dt: Self.step, tuning: tuning, lift: 1)
                == thrown.uniform(dt: Self.step, tuning: tuning))
    }

    /// On a beat of heard kicks, the frames after a kick's wave starts, 16k particles, each
    /// against the same run with Kick Throw 0 from the frame before: the throw moves the particles, and moves them
    /// each their own way, the mean move small beside the moves and the affine share low.
    /// Fails if the renderer doesn't start the throw with the wave, or the kernel leaves the
    /// throw's push out.
    @Test func aKicksThrowMovesEachParticleItsOwnWay() throws {
        let kick = DrumReading(
            kick: 0.8, snare: 0, hat: 0, kickConfidence: 0.4, snareConfidence: 0,
            hatConfidence: 0)
        let quietFrames = 180
        let beatFrames = 30
        func features(_ frame: Int) -> LiveFeatures {
            guard frame >= quietFrames else {
                return LiveFeatures(
                    bands: SIMD16(repeating: 0.05), level: 0.05, onsets: .zero, isTapped: true)
            }
            let low = Float(exp(-Double(frame % beatFrames) * Double(Self.step) / 0.15))
            var bands = SIMD16<Float>(repeating: 0.5)
            for band in 0..<5 { bands[band] = 0.6 + 0.3 * low }
            var made = LiveFeatures(
                bands: bands, level: 0.8, onsets: SIMD3(low, 0, 0), isTapped: true)
            if frame % beatFrames == 0 { made.drums = kick }
            return made
        }
        let after = Int((KickThrow.push / Self.step).rounded(.up)) + 2
        func run(_ lever: Double, offFrom: Int? = nil, frames: Int? = nil) throws -> (
            first: Int?, positions: [SIMD3<Float>], lane: SIMD4<Float>
        ) {
            let made = try FlockRenderer(
                device: FlockRenderer.systemDevice(), particleCount: 16384)
            made.tuning.silenceSwarm()
            made.tuning[.director] = 1
            made.tuning[.kickThrow] = lever
            var first: Int?
            var lane = SIMD4<Float>.zero
            let commands = try #require(made.makeCommandBuffer())
            for frame in 0..<(frames ?? 1200) {
                if frame == offFrom { made.tuning[.kickThrow] = 0 }
                made.encodeStep(features: features(frame), dt: Self.step, on: commands)
                if first == nil, frame > 600, let wave = made.direction?.kickWave, wave > 0.2 {
                    first = frame
                }
                if let first, frame == first { lane = made.lastStep?.kickThrow ?? .zero }
                if frames == nil, let first, frame >= first + after { break }
            }
            commands.commit()
            commands.waitUntilCompleted()
            let positions = try made.readPositions().map { SIMD3($0.x, $0.y, $0.z) }
            return (first, positions, lane)
        }
        let thrown = try run(1)
        let first = try #require(thrown.first, "no kick wave over 0.2")
        #expect(thrown.lane.x > 0, "the throw did not start with the wave: \(thrown.lane)")
        // The same run with the throw off from the frame before this one: the throws of the
        // kicks before it have run their time.
        let still = try run(1, offFrom: first - 1, frames: first + after + 1)
        let moves = zip(thrown.positions, still.positions).map { $0 - $1 }
        let rms = (moves.reduce(0) { $0 + simd_length_squared($1) } / Float(moves.count))
            .squareRoot()
        let mean = simd_length(moves.reduce(.zero, +) / Float(moves.count))
        #expect(rms > 0.005 * FlockSpace.sphereRadius, "rms move \(rms)")
        #expect(mean < 0.2 * rms, "mean move \(mean) against rms \(rms)")
        let figure = HitStills.rigidity(moves, at: still.positions)
        #expect(figure.affine < 0.2, "affine share \(figure.affine)")
    }
}
