import Foundation
import Metal
import TestSupport
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The part of the body the snare's throw takes (ADR 0442), from the director to the steer
/// pass, on this Mac's GPU: one heard snare under each kind the director is held to, 16k
/// particles, each against the same run at Snare Twist 0 (`SnareSprayWiringTests`'s music).
@Suite(.largeStack) struct SnarePartsWiringTests {
    static let step: Float = 1.0 / 60

    /// A run's moves against the still run, read the frames after the push.
    struct Thrown {
        var first: Int?
        var moves: [SIMD3<Float>]
        var lane: SIMD4<Float>
        var share: Float
    }

    static func features(_ frame: Int) -> LiveFeatures {
        let quietFrames = 180
        guard frame >= quietFrames else {
            return LiveFeatures(
                bands: SIMD16(repeating: 0.05), level: 0.05, onsets: .zero, isTapped: true)
        }
        let beatFrames = 30
        let kick = Float(exp(-Double(frame % beatFrames) * Double(Self.step) / 0.15))
        var bands = SIMD16<Float>(repeating: 0.5)
        for band in 0..<5 { bands[band] = 0.6 + 0.3 * kick }
        var made = LiveFeatures(bands: bands, level: 0.8, onsets: SIMD3(kick, 0, 0), isTapped: true)
        if frame % beatFrames == beatFrames / 2 {
            made.drums = DrumReading(
                kick: 0, snare: 0.8, hat: 0, kickConfidence: 0, snareConfidence: 0.5,
                hatConfidence: 0)
        }
        return made
    }

    /// The positions after `frames` steps, or a few frames past the first throw, with the
    /// director's part held to `kind` (nil for its own draw), and the lane and share it gave.
    static func run(
        _ kind: SnareParts.Kind?, lever: Double = 1, twist: Double = 1, frames: Int? = nil
    ) throws -> (first: Int?, positions: [SIMD3<Float>], lane: SIMD4<Float>, share: Float) {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 16384)
        made.tuning.silenceSwarm()
        made.tuning[.director] = 1
        made.tuning[.snareTwist] = twist
        made.tuning[.snareParts] = lever
        var first: Int?
        var lane = SIMD4<Float>.zero
        var share: Float = 0
        let after = Int((SnareThrow.push / Self.step).rounded(.up)) + 2
        let commands = try #require(made.makeCommandBuffer())
        for frame in 0..<(frames ?? 1200) {
            // The renderer makes its director at its first directed frame.
            if frame == 1 {
                made.director.heardSnare.parts.pinned = kind
                made.director.heardSnare.target.pinned = .body
            }
            made.encodeStep(features: features(frame), dt: Self.step, on: commands)
            if first == nil, let started = made.direction?.snareTwist, abs(started) > 0.02 {
                first = frame
                share = made.direction?.snarePart.share ?? 0
            }
            if first != nil, lane == .zero { lane = made.lastStep?.snarePart ?? .zero }
            if frames == nil, let first, frame >= first + after { break }
        }
        commands.commit()
        commands.waitUntilCompleted()
        let positions = try made.readPositions().map { SIMD3($0.x, $0.y, $0.z) }
        return (first, positions, lane, share)
    }

    /// The share of `moves` past `floor`, and of those the mean share of their neighbours (in
    /// cells a tenth of a radius wide, by `places`) also past it: near the share for a part
    /// picked particle by particle, near 1 for one picked by place.
    static func thrownShares(_ moves: [SIMD3<Float>], at places: [SIMD3<Float>], floor: Float)
        -> (share: Double, together: Double)
    {
        let thrown = moves.map { simd_length($0) > floor }
        let size = 0.1 * FlockSpace.sphereRadius
        var cells: [SIMD3<Int32>: (thrown: Int, all: Int)] = [:]
        for (index, place) in places.enumerated() {
            let cell = SIMD3<Int32>((place / size).rounded(.down))
            cells[cell, default: (0, 0)].all += 1
            if thrown[index] { cells[cell, default: (0, 0)].thrown += 1 }
        }
        var together = 0.0
        var count = 0
        for (index, place) in places.enumerated() where thrown[index] {
            let cell = cells[SIMD3<Int32>((place / size).rounded(.down))]!
            guard cell.all > 1 else { continue }
            together += Double(cell.thrown - 1) / Double(cell.all - 1)
            count += 1
        }
        return (
            Double(thrown.filter { $0 }.count) / Double(moves.count),
            count > 0 ? together / Double(count) : 0
        )
    }

    /// Each kind the director gives the renderer throws a part of the body, each particle of
    /// it its own way:
    /// - the lane holds the kind, and the part's share is the director's (mutation:
    ///   `snareThrow.start` without `part:` leaves the lane 0);
    /// - each part throws a smaller share of the flock than the whole body's throw, near its
    ///   own share of it (mutation: `snareStrength` leaving out `snarePart`);
    /// - a side and pieces take places, their thrown particles' neighbours thrown too, and dust
    ///   takes particles, its thrown particles' neighbours thrown about as often as any
    ///   (mutation: dust picked by the pieces' place);
    /// - among the thrown particles of each part an affine map of where they were explains
    ///   little of their moves (rule 17): no part moves as one sheet.
    /// At Snare Parts 0 the director's own draw gives the whole body, bit for bit the run at 1
    /// held to the whole (`SnareParts.kind`; mutation: the lever left out of the weights).
    @Test func eachPartThrowsItsShareEachParticleItsOwnWay() throws {
        let took = ContinuousClock().measure {
            do { try check() } catch { Issue.record(error) }
        }
        #expect(took < .seconds(60), "took \(took)")
    }

    private func check() throws {
        let whole = try Self.run(.whole)
        let first = try #require(whole.first, "no throw started")
        #expect(whole.lane == .zero)
        let frames = first + Int((SnareThrow.push / Self.step).rounded(.up)) + 3
        let still = try Self.run(.whole, twist: 0, frames: frames)
        func moves(_ thrown: [SIMD3<Float>]) -> [SIMD3<Float>] {
            zip(thrown, still.positions).map { $0 - $1 }
        }
        // The whole run stopped at `frames` too, so its positions are the whole body's throw.
        let wholeMoves = moves(whole.positions)
        let floor = 0.02 * wholeMoves.map(simd_length).max()!
        let wholeShares = Self.thrownShares(wholeMoves, at: still.positions, floor: floor)
        var report = String(
            format: "whole: thrown %.3f, together %.3f\n", wholeShares.share, wholeShares.together)
        let codes: [SnareParts.Kind: Float] = [.side: 1, .pieces: 2, .dust: 3]
        for kind in [SnareParts.Kind.side, .pieces, .dust] {
            let part = try Self.run(kind, frames: frames)
            #expect(part.first == first)
            #expect(part.lane.x == codes[kind] && part.lane.y == part.share, "\(kind) \(part.lane)")
            let partMoves = moves(part.positions)
            let shares = Self.thrownShares(partMoves, at: still.positions, floor: floor)
            let thrown = zip(partMoves, still.positions).filter { simd_length($0.0) > floor }
            let affine = HitStills.rigidity(thrown.map(\.0), at: thrown.map(\.1)).affine
            report += String(
                format: "%@ (share %.2f): thrown %.3f, together %.3f, affine %.3f\n",
                kind.rawValue, part.share, shares.share, shares.together, affine)
            let relative = shares.share / wholeShares.share
            #expect(
                relative < 0.8 && relative > 0.3 * Double(part.share),
                "\(kind): \(relative) of the whole's thrown share, at share \(part.share)")
            if kind == .dust {
                #expect(shares.together < shares.share + 0.15, "\(kind): \(shares)")
            } else {
                #expect(shares.together > shares.share + 0.2, "\(kind): \(shares)")
            }
            #expect(affine < 0.5, "\(kind): affine \(affine)")
        }
        print(report)
        let off = try Self.run(nil, lever: 0, frames: frames)
        #expect(off.lane == .zero)
        #expect(off.positions == whole.positions, "Snare Parts 0 is not the whole body's throw")
    }
}
