import TestSupport
import Testing
import simd

@testable import Choreography
@testable import Visualizer

/// The soft speed limits' step (ADR 0294), `softSpeed` run on its own in a probe kernel.
@Suite(.serialized, .largeStack) struct SoftSpeedTests {
    let harness: SwarmHarness

    init() throws { harness = try SwarmHarness() }

    /// The uniforms with Speed Headroom 2 and Speed Knee 0.7.
    func uniforms() -> FlockUniforms {
        var uniforms = harness.uniforms()
        uniforms.limits.x = 2
        uniforms.softSpeed.x = 0.7
        return uniforms
    }

    /// Each particle's velocity after `steps` steps of `dt` from `start` along x, pushed by
    /// `push`, with its top speed and lowest at `limits`.
    func stepped(
        _ particles: [(start: Float, push: SIMD3<Float>, dt: Float, steps: Int)],
        limits: SIMD2<Float>, uniforms: FlockUniforms? = nil
    ) throws -> [SIMD4<Float>] {
        var u = uniforms ?? self.uniforms()
        let starts = try harness.buffer(particles.map { SIMD4($0.start, 0, 0, $0.dt) })
        let pushes = try harness.buffer(particles.map { SIMD4($0.push, Float($0.steps)) })
        let bounds = try harness.buffer(
            particles.map { _ in SIMD4<Float>(limits.x, limits.y, 0, 0) })
        return try harness.vectors(particles.count, kernel: "probeSoftSpeed") { encoder, out in
            encoder.setBytes(&u, length: MemoryLayout<FlockUniforms>.stride, index: 0)
            encoder.setBuffer(starts, offset: 0, index: 1)
            encoder.setBuffer(pushes, offset: 0, index: 2)
            encoder.setBuffer(bounds, offset: 0, index: 3)
            encoder.setBuffer(out, offset: 0, index: 4)
        }
    }

    /// A steady push settles at one speed whatever the frame rate, under the ceiling, faster
    /// for a harder push; below the knee a push passes unchanged. Fails with the decay's
    /// share of the push taken as 1, the plain step.
    @Test func aSteadyPushSettlesAlikeAtAnyFrameRate() throws {
        let pushes: [Float] = [0.5, 2, 10, 100]
        let rates: [Float] = [30, 60, 120]
        let particles = pushes.flatMap { push in
            rates.map { rate in
                (
                    start: Float(0.3), push: SIMD3<Float>(push, 0, 0), dt: 1 / rate,
                    steps: Int(5 * rate)
                )
            }
        }
        let speeds = try stepped(particles, limits: SIMD2(0.45, 0)).map(\.w)
        for (index, push) in pushes.enumerated() {
            let settled = Array(speeds[(index * rates.count)..<((index + 1) * rates.count)])
            let spread = (settled.max()! - settled.min()!) / settled.max()!
            #expect(spread < 1e-3, "push \(push): \(settled)")
            #expect(settled.allSatisfy { $0 <= 2 * 0.45 + 1e-4 }, "push \(push): \(settled)")
        }
        let first = speeds.enumerated().filter { $0.offset % rates.count == 0 }.map(\.element)
        #expect(first == first.sorted() && Set(first).count == first.count, "\(first)")
        // From 0.1, ten steps of 1 u/s² at 60 fps stay under the knee, 0.315.
        let under = try stepped(
            [(start: 0.1, push: SIMD3(1, 0, 0), dt: 1.0 / 60, steps: 10)], limits: SIMD2(0.45, 0))
        #expect(abs(under[0].w - (0.1 + 10.0 / 60)) < 1e-5, "\(under[0].w)")
    }

    /// A particle under the lowest speed eases up to it instead of being lifted at once; one
    /// past the ceiling, after the top speed fell, eases down to it. Fails with either set to
    /// its limit in one step.
    @Test func theLimitsEaseTheSpeedInOverAFewFrames() throws {
        let one = try stepped(
            [
                (start: 0.01, push: .zero, dt: 1.0 / 60, steps: 1),
                (start: 0.9, push: .zero, dt: 1.0 / 60, steps: 1),
            ], limits: SIMD2(0.1, 0.15))
        #expect(one[0].w > 0.01 && one[0].w < 0.14, "\(one[0].w)")
        #expect(one[1].w > 0.25, "\(one[1].w)")
        let second = try stepped(
            [
                (start: 0.01, push: .zero, dt: 1.0 / 60, steps: 60),
                (start: 0.9, push: .zero, dt: 1.0 / 60, steps: 60),
            ], limits: SIMD2(0.1, 0.15))
        #expect(abs(second[0].w - 0.15) < 1e-3, "\(second[0].w)")
        #expect(second[1].w <= 0.2 + 1e-4, "\(second[1].w)")
    }

    /// A force across the velocity turns a particle whole at any top speed; along it, it
    /// speeds the particle up by the top speed over the panel's (0.45 here), up to whole: a
    /// top raised past the panel's doesn't strengthen it. Fails with the scale on the whole
    /// force, or without its cap at 1.
    @Test func aForceTurnsWholeAndSpeedsUpByTheTopSpeed() throws {
        let dt: Float = 1.0 / 60
        func moved(_ push: SIMD3<Float>, top: Float) throws -> SIMD4<Float> {
            try stepped([(start: 0.05, push: push, dt: dt, steps: 1)], limits: SIMD2(top, 0))[0]
        }
        for top: Float in [0.1, 0.45] {
            #expect(try abs(moved(SIMD3(0, 1, 0), top: top).y - dt) < 1e-6, "top \(top)")
        }
        let slow = try moved(SIMD3(1, 0, 0), top: 0.1).x - 0.05
        let fast = try moved(SIMD3(1, 0, 0), top: 0.45).x - 0.05
        let raised = try moved(SIMD3(1, 0, 0), top: 0.9).x - 0.05
        #expect(abs(fast - dt) < 1e-6, "\(fast)")
        #expect(abs(raised - dt) < 1e-6, "\(raised)")
        #expect(abs(slow - dt * 0.1 / 0.45) < 1e-6, "\(slow)")
    }

    /// Under the soft limits most particles stop at their top speed, as under the hard clamp,
    /// and about a quarter may run past it, a few up to Speed Headroom times it (2 here). A
    /// hit's or a scatter's lift raises every top, and a fast particle's room past the unlifted
    /// top counts toward it: lifted 1.5 times, none runs past 2 times the unlifted top; lifted 8
    /// times, past the lifted top. Fails with every particle's ceiling at the headroom, or with
    /// the lift not taken out of a fast particle's room.
    @Test func mostStopAtTheTopAndAFewMayRunToTheHeadroom() throws {
        let count = 4096
        func ceilings(lifted: Float) throws -> [Float] {
            var u = uniforms()
            let lifts = try harness.buffer([Float](repeating: lifted, count: count))
            return try harness.vectors(count, kernel: "probeSoftCeiling") { encoder, out in
                encoder.setBytes(&u, length: MemoryLayout<FlockUniforms>.stride, index: 0)
                encoder.setBuffer(lifts, offset: 0, index: 1)
                encoder.setBuffer(out, offset: 0, index: 2)
            }.map(\.x).sorted()
        }
        let unlifted = try ceilings(lifted: 1)
        let fast = Float(unlifted.filter { $0 > 1 }.count) / Float(count)
        #expect(fast > 0.2 && fast < 0.3, "\(fast)")
        #expect(unlifted[count / 2] == 1, "\(unlifted[count / 2])")
        #expect(unlifted.last! > 1.9 && unlifted.last! <= 2 + 1e-4, "\(unlifted.last!)")
        let scattered = try ceilings(lifted: 1.5)
        #expect(scattered.last! * 1.5 <= 2 + 1e-4 && scattered.last! > 1.2, "\(scattered.last!)")
        let hit = try ceilings(lifted: 8)
        #expect(hit.allSatisfy { $0 == 1 }, "\(hit.last!)")
    }
}
