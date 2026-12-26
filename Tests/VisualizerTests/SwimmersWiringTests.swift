import Foundation
import Metal
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The swimmers (ADR 0433) from the director to the steer pass, on this Mac's GPU: 16k
/// particles under a draw the director is held to, to music with a kick each half second and a
/// snare between.
@Suite(.largeStack) struct SwimmersWiringTests {
    static let step: Float = 1.0 / 60
    static let particles = 16384
    /// Past the quiet start and the draw's ease in.
    static let settled = 480

    static func features(_ frame: Int) -> LiveFeatures {
        guard frame >= 180 else {
            return LiveFeatures(
                bands: SIMD16(repeating: 0.05), level: 0.05, onsets: .zero, isTapped: true)
        }
        let beatFrames = 30
        let kick = Float(exp(-Double(frame % beatFrames) * Double(step) / 0.15))
        var bands = SIMD16<Float>(repeating: 0.5)
        for band in 0..<5 { bands[band] = 0.6 + 0.3 * kick }
        var made = LiveFeatures(
            bands: bands, level: 0.8, onsets: SIMD3(kick, 0, 0), isTapped: true)
        if frame % beatFrames == beatFrames / 2 {
            made.drums = DrumReading(
                kick: 0, snare: 0.8, hat: 0, kickConfidence: 0, snareConfidence: 0.5,
                hatConfidence: 0)
        }
        return made
    }

    static func renderer(lever: Double = 1) throws -> FlockRenderer {
        let made = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: particles)
        made.tuning.silenceSwarm()
        made.tuning[.director] = 1
        made.tuning[.swimmers] = lever
        // What the swimmers did before Swimmers in music (ADR 0497), which tests its own.
        made.tuning[.swimmerMusic] = 0
        // And before a calm look's body grew (ADR 0614), which `BodyGrowthTests` tests.
        made.tuning[.boundOutline] = 0
        return made
    }

    /// Steps `made` through `frames`, `change` called before each.
    static func steps(
        _ made: FlockRenderer, _ frames: Range<Int>, change: (Int) -> Void = { _ in }
    ) throws {
        let commands = try #require(made.makeCommandBuffer())
        for frame in frames {
            change(frame)
            made.encodeStep(features: features(frame), dt: step, on: commands)
        }
        commands.commit()
        commands.waitUntilCompleted()
        #expect(commands.error == nil)
    }

    static func xyz(_ values: [SIMD4<Float>]) -> [SIMD3<Float>] {
        values.map { SIMD3($0.x, $0.y, $0.z) }
    }

    /// At Swimmers 0 a look the director drew swimmers for steps and draws the same bit for bit
    /// as one with none, and its lanes are 0. Mutation: the share not taking the lever fails.
    /// (The drums' scale taking it is `SwimmersTests`': this music's kick is 0.)
    @Test func atSwimmersZeroNothingChanges() throws {
        let drawn = Swimmers.Draw(
            share: 0.4, drums: 0.3, shootChance: 1, shootSize: 1, shootShare: 0.5)
        func run(_ draw: Swimmers.Draw, lever: Double) throws -> (
            positions: [SIMD4<Float>], pixels: [Float], swim: SIMD4<Float>
        ) {
            let made = try Self.renderer(lever: lever)
            // The renderer makes its director at its first directed frame.
            try Self.steps(made, 0..<Self.settled) { frame in
                if frame == 1 { made.director.heardSnare.swimmers.pinned = draw }
            }
            let target = try made.makeTarget(width: 160, height: 90)
            let commands = try #require(made.makeCommandBuffer())
            made.encodeFrame(
                into: target, features: Self.features(Self.settled), dt: Self.step, headroom: 1,
                on: commands)
            commands.commit()
            commands.waitUntilCompleted()
            let swim = try #require(made.lastStep).swim
            return (try made.readPositions(), try made.pixels(of: target), swim)
        }
        let none = try run(.none, lever: 1)
        let off = try run(drawn, lever: 0)
        #expect(off.swim == .zero && none.swim == .zero)
        #expect(off.positions == none.positions)
        #expect(off.pixels == none.pixels)
    }

    /// The released particles feel none of the body's forces: one step from the same flock with
    /// the formation's pull, the centering pull, cohesion, alignment and the orbs' attraction at
    /// 0 moves the held particles and leaves every swimmer where it went with them on, bit for
    /// bit; and the swimmers did step. Mutations: no particle picked to swim fails; the
    /// swimmers' kernel not dispatched fails (they stand still).
    @Test func theReleasedFeelNoFormationPull() throws {
        let share: Float = 0.3
        let body: [Tune] = [.formationPull, .centerPull, .cohesion, .alignment, .orbAttraction]
        func run(bodyOff: Bool) throws -> (before: [SIMD3<Float>], after: [SIMD3<Float>]) {
            let made = try Self.renderer()
            made.tuning[.swimmersFeel] = 0
            made.tuning[.cohesion] = 0.19
            made.tuning[.alignment] = 0.09
            made.tuning[.orbAttraction] = 0.5
            try Self.steps(made, 0..<Self.settled) { frame in
                if frame == 1 {
                    made.director.heardSnare.swimmers.pinned = Swimmers.Draw(share: share)
                }
            }
            if bodyOff { for tune in body { made.tuning[tune] = 0 } }
            let before = Self.xyz(try made.readPositions())
            try Self.steps(made, Self.settled..<(Self.settled + 1))
            #expect(try #require(made.lastStep).swim.x == share)
            return (before, Self.xyz(try made.readPositions()))
        }
        let (before, on) = try run(bodyOff: false)
        let off = try run(bodyOff: true).after
        var swimmers = 0
        var swimmersMoved = 0
        var swimmersStepped = 0
        var heldMoved = 0
        for index in on.indices {
            if Swimmers.released(UInt32(index), share: share) {
                swimmers += 1
                if on[index] != off[index] { swimmersMoved += 1 }
                if on[index] != before[index] { swimmersStepped += 1 }
            } else if on[index] != off[index] {
                heldMoved += 1
            }
        }
        let held = on.count - swimmers
        #expect(abs(Float(swimmers) / Float(on.count) - share) < 0.02, "\(swimmers) swimmers")
        #expect(swimmersMoved == 0, "\(swimmersMoved) of \(swimmers) swimmers moved")
        #expect(swimmersStepped > swimmers * 9 / 10, "\(swimmersStepped) of \(swimmers) stepped")
        #expect(heldMoved > held / 2, "\(heldMoved) of \(held) held particles moved")
    }

    /// A shoot-off pushes the swimmers each along its own way: against the same run with no
    /// shoot-off, a swimmer's move points along its velocity, the moves are a few times a
    /// swimmer's own step, and the best affine map of the flock explains little of them, no
    /// sheet moving as one. Mutations: the push along one axis in place of the particle's own
    /// way fails the headings; the renderer not starting the shoot-off fails.
    @Test func aShootOffPushesSwimmersAlongTheirOwnWays() throws {
        let share: Float = 0.4
        let quiet = Swimmers.Draw(share: share, drums: 0.5)
        let shooting = Swimmers.Draw(
            share: share, drums: 0.5, shootChance: 1, shootSize: 1, shootShare: 0.999)
        var first: Int?
        let after = Int((SwimShoot.pushSeconds / Self.step).rounded(.up)) + 2
        let end = Self.settled + 60
        func run(_ draw: Swimmers.Draw, frames: Int) throws -> FlockRenderer {
            let made = try Self.renderer()
            try Self.steps(made, 0..<frames) { frame in
                if frame == 1 { made.director.heardSnare.swimmers.pinned = quiet }
                if frame == Self.settled { made.director.heardSnare.swimmers.pinned = draw }
                if frame > Self.settled, first == nil,
                    (made.direction?.swimmers.shoot ?? 0) > 0
                {
                    first = frame - 1
                }
            }
            return made
        }
        _ = try run(shooting, frames: end)
        let shot = try #require(first, "no shoot-off by frame \(end)")
        let frames = shot + after
        let pushed = Self.xyz(try run(shooting, frames: frames).readPositions())
        let still = try run(quiet, frames: frames)
        let places = Self.xyz(try still.readPositions())
        let headings = Self.xyz(try still.readVelocities())
        var moves: [SIMD3<Float>] = []
        var at: [SIMD3<Float>] = []
        var along = 0.0
        var steps = 0.0
        for index in places.indices where Swimmers.released(UInt32(index), share: share) {
            let move = pushed[index] - places[index]
            moves.append(move)
            at.append(places[index])
            let speed = simd_length(headings[index])
            if speed > 1e-6, simd_length(move) > 1e-7 {
                along += Double(simd_dot(move, headings[index]) / (speed * simd_length(move)))
            }
            steps += Double(speed * Self.step)
        }
        let count = Double(moves.count)
        let alongMean = along / count
        let rigidity = HitStills.rigidity(moves, at: at)
        let stepMean = steps / count / Double(FlockSpace.sphereRadius)
        #expect(alongMean > 0.6, "the moves' mean cosine with the heading: \(alongMean)")
        #expect(rigidity.rms > 2 * stepMean, "moves \(rigidity.rms) against steps \(stepMean)")
        #expect(rigidity.affine < 0.3, "affine share \(rigidity.affine)")
        print(
            "swimmers shoot-off: cosine \(alongMean), rms \(rigidity.rms), "
                + "affine \(rigidity.affine), translation \(rigidity.translation)")
    }
}
