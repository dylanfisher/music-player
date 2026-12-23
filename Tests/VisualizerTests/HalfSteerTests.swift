import Foundation
import Metal
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The forces at half a fast display's rate (ADR 0536).
@Suite(.serialized, .largeStack) struct HalfSteerTests {
    static func flock(count: Int = 65536, halves: Bool = true) throws -> FlockRenderer {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: count)
        made.tuning[.director] = 1
        made.halfSteer.least = 1
        made.halfSteer.isOff = !halves
        return made
    }

    static func step(_ made: FlockRenderer, _ frames: Range<Int>, fps: Double = 120) throws {
        var shaping = AudioShaping()
        for frame in frames {
            let commands = try #require(made.makeCommandBuffer())
            let features = shaping.features(
                live: DirectorTests.hard(Double(frame) / fps), mode: .live,
                smoothingSeconds: made.tuning[.audioSmoothing], dt: 1 / fps)
            made.encodeStep(features: features, dt: Float(1 / fps), on: commands)
            commands.commit()
            commands.waitUntilCompleted()
            #expect(commands.error == nil)
        }
    }

    /// Fails if a push's frames fall to one half and not the other: over any two steps each half
    /// takes both steps' share of it.
    @Test func eachHalfTakesTheWholePush() throws {
        let made = try Self.flock()
        try Self.step(made, 0..<1)
        var u = try #require(made.lastStep)
        u.motion.x = 1.0 / 120
        u.hits.x = 0.9
        var steps = [Float(0), 0, 8, 20, 6, 0, 0].map { push -> FlockUniforms in
            var step = u
            (step.snare.x, step.kickThrow.x) = (push, 2 * push)
            return step
        }
        steps[3].motion.x = 1.0 / 60
        let whole = steps.reduce(Float(0)) { $0 + $1.snare.x * $1.motion.x }
        var given = [Float](repeating: 0, count: 2)
        var kicked = given
        var halves = HalfSteer()
        (halves.least, halves.tick) = (1, 1.0 / 120)
        for step in steps {
            let half = try #require(halves.next(step))
            halves.stepped(step, half: true)
            given[Int(half.dense.w) - 1] += half.snare.x * half.motion.x
            kicked[Int(half.dense.w) - 1] += half.kickThrow.x * half.motion.x
            #expect(abs(half.hits.x - 0.81) < 1e-6)
        }
        for half in 0..<2 {
            #expect(abs(given[half] - whole) < 1e-4 * whole, "\(given) of \(whole)")
            #expect(abs(kicked[half] - 2 * whole) < 1e-4 * whole)
        }
    }

    /// Fails if a particle stands still for a step, or takes its forces every step or never.
    @Test func everyParticleMovesEachStepAndTurnsEverySecond() async throws {
        try await FlockPipelines.accentsBuilt()
        let made = try Self.flock()
        try Self.step(made, 0..<120)
        let deadline = Date() + 60
        var frame = 120
        var steered: [Set<Int>] = []
        while steered.count < 2, Date() < deadline {
            let (at, v) = (try made.readPositions(), try made.readVelocities())
            try Self.step(made, frame..<(frame + 1))
            frame += 1
            let (then, now) = (try made.readPositions(), try made.readVelocities())
            let turned = Set(v.indices.filter { v[$0] != now[$0] })
            guard turned.count < v.count * 3 / 5 else { continue }
            steered.append(turned)
            let moving = v.indices.filter { simd_length(v[$0].lowHalf) > 0.05 }
            let still = moving.filter { at[$0].lowHalf == then[$0].lowHalf }
            #expect(still.count < v.count / 1000, "\(still.count) stood still")
        }
        let (first, second) = (try #require(steered.first), try #require(steered.last))
        #expect(steered.count == 2 && first.isDisjoint(with: second))
        #expect(first.union(second).count > 65536 * 98 / 100)
    }

    /// Fails if halves loosen, tighten, slow or speed the flock: over 3 s of hard music it is as
    /// wide and as fast as stepped whole.
    @Test func halvesKeepTheFlocksShapeAndPace() async throws {
        try await FlockPipelines.accentsBuilt()
        var wide: [Float] = []
        var fast: [Float] = []
        for halves in [false, true] {
            let made = try Self.flock(halves: halves)
            var (radius, speed) = (Float(0), Float(0))
            for part in 0..<12 {
                try Self.step(made, (part * 30)..<(part * 30 + 30))
                let (at, v) = (try made.readPositions(), try made.readVelocities())
                let count = Float(at.count)
                radius += at.reduce(0) { $0 + simd_length(SIMD3($1.x, $1.y, $1.z)) } / count
                speed += v.reduce(0) { $0 + simd_length(SIMD3($1.x, $1.y, $1.z)) } / count
            }
            wide.append(radius / 12)
            fast.append(speed / 12)
        }
        print("half steer: mean radius \(wide), mean speed \(fast), whole then halves")
        #expect(abs(wide[1] / wide[0] - 1) < 0.05 && abs(fast[1] / fast[0] - 1) < 0.05)
    }

    /// Fails if a 60 Hz display or a small flock is stepped by halves.
    @Test func slowDisplaysAndSmallFlocksStepWhole() throws {
        let made = try Self.flock()
        try Self.step(made, 0..<1)
        let u = try #require(made.lastStep)
        var halves = HalfSteer()
        halves.tick = 1.0 / 120
        #expect(halves.next(u) == nil)
        halves.least = 1
        #expect(halves.next(u) != nil)
        halves.tick = 1.0 / 60
        #expect(halves.next(u) == nil)
    }
}
