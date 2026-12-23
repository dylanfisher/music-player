import Testing
import simd

@testable import Choreography
@testable import Visualizer

/// A showing's rings as loops of their own and its lattice's cells of another shape (ADR 0535),
/// from the draw to the particles.
@Suite(.largeStack) struct FormShapesTests {
    /// Over 60 showings every way for the rings to lie and every cell comes up, no two draws
    /// are alike, and a showing's loops differ in size and tilt; a formation no showing drew
    /// keeps its stack and its boxes. Fails if the draw ignores the showing's number.
    @Test func eachShowingDrawsItsOwnShapes() {
        let draws = (1...60).map { FormVariety.drawn(seed: Float($0) / 61) }
        #expect(Set(draws.map(\.loops.kind)).count == FormVariety.Loops.Kind.allCases.count)
        #expect(Set(draws.map(\.cells.kind)).count == FormVariety.Cells.Kind.allCases.count)
        for draw in draws {
            let loops = draw.loops.loops
            #expect(loops.count >= 3)
            #expect(loops.map(\.radius).max()! > 1.05 * loops.map(\.radius).min()!)
            #expect(loops.contains { abs(simd_dot($0.normal, loops[0].normal)) < 0.97 })
        }
        #expect(Set(draws.map(\.loops.free)).count == draws.count)
        #expect(FormVariety.drawn(seed: 0).loops.loops.isEmpty)
        #expect(FormVariety.drawn(seed: 0).cells.kind == nil)
    }

    /// The flock on the rings in the director's showing after 6 s of hard music, and how far its
    /// particles lie from the loops their numbers give them, in sphere radii, the median.
    static func median(_ lever: Double) throws -> Float {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 8192)
        made.tuning.silenceSwarm()
        made.tuning[.director] = 1
        made.tuning[.formation] = Double(Formation.allCases.firstIndex(of: .rings)!)
        made.tuning[.formVariety] = lever
        for (held, value) in [(Tune.ikebana, 0.0), (.swimmers, 0), (.macroEvents, 0)] {
            made.tuning[held] = value
        }
        var shaping = AudioShaping()
        let commands = try #require(made.makeCommandBuffer())
        for frame in 0..<360 {
            made.encodeStep(
                features: shaping.features(
                    live: DirectorTests.hard(Double(frame) / 60), mode: .live,
                    smoothingSeconds: 0, dt: 1.0 / 60), dt: 1.0 / 60, on: commands)
        }
        commands.commit()
        commands.waitUntilCompleted()
        let step = try #require(made.lastStep)
        #expect(step.oneBody.w > 0, "no showing drew the rings")
        #expect((made.formVariety.steerKeeps.x < 1) == (lever > 0))
        let lanes = made.formVariety.draw.loops.lanes(
            clock: 0, turned: made.formVariety.turned, even: made.formVariety.draw.rings,
            lopsided: made.formVariety.draw.lopsided, share: 0)
        let body = SIMD3(step.thrown.x, step.thrown.y, step.thrown.z)
        var away: [Float] = []
        for stored in try made.readPositions() {
            let number = stored.w * 613.7
            let pick = number - number.rounded(.down)
            guard let loop = (0..<8).first(where: { pick < lanes[5 * $0 + 1].w }) else { continue }
            func xyz(_ lane: Int) -> SIMD3<Float> {
                let lane = lanes[5 * loop + lane]
                return SIMD3(lane.x, lane.y, lane.z)
            }
            let off = SIMD3(stored.x, stored.y, stored.z) - body - xyz(0)
            // Out from the loop's middle, whatever its sway: between its short and long halves.
            let (radius, oval) = (lanes[5 * loop].w, lanes[5 * loop + 2].w)
            let out = simd_length(off)
            away.append(max(out - radius, radius * oval - out, 0) / radius)
        }
        return away.sorted()[away.count / 2]
    }

    /// At 1 the particles stand on their own loops, from the director's showing to the GPU, and
    /// at 0 they don't. Fails if the loops never reach the pass or the steer keeps its stack.
    @Test func theRingsStandAsLoopsOfTheirOwn() throws {
        let (loops, stack) = (try Self.median(1), try Self.median(0))
        print("off their loops: \(loops) at 1, \(stack) at 0")
        #expect(loops < 0.15 && stack > 2 * loops, "\(loops) against \(stack)")
    }
}
