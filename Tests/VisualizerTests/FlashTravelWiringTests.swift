import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The flash that travels (ADR 0460) from the panel's lever through the director to the GPU.
@Suite(.largeStack) struct FlashTravelWiringTests {
    /// 16,384 particles with the director on over `HitTravelTests.features`'s beat, Flash Travel
    /// at `lever` and its flash seeds counted from `seed`, stepped to 12 frames past the
    /// director's first kick wave after frame 300: the lights, the positions, the lanes of each step and that kick's frame.
    static func run(_ lever: Double, seed: UInt32 = 0, until stop: Int? = nil) throws -> (
        lights: [SIMD4<Float>], positions: [SIMD4<Float>], lanes: [SIMD4<Float>], kick: Int?
    ) {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 16384)
        made.tuning.silenceSwarm()
        made.tuning[.director] = 1
        made.tuning[.flashTravel] = lever
        // The beat's own part reads calm, where the flash is off: the track's traits alone.
        made.tuning[.partShare] = 0
        // The budget of answers (ADR 0482) holds the flash back in a part that quiet.
        made.tuning[.answerBudget] = 0
        // The kick's answer here is the flash: Drum Verbs gives some tracks' kicks another verb
        // and takes the light from them.
        made.tuning[.drumVerbs] = 0
        // The flash passes through a dense, connected body (ADR 0460): Edge Patches (ADR 0491)
        // push the body's edge out on each kick and Escape Strands pull strands out of it, which
        // thin it, so the flash reaches fewer particles than the lever alone gives.
        made.tuning[.edgePatches] = 0
        made.tuning[.escapeStrands] = 0
        // The drums' floor makes every kick larger, which loosens the body the same way.
        made.tuning[.drumPresence] = 0
        // A particle of the flocks that part from the body steps by its light (ADR 0629).
        made.tuning[.manyFlocks] = 0
        // One by one, since the light's pass fused with those that move the particles rounds them
        // otherwise (ADR 0569).
        made.afterSteer.isOff = true
        made.swarmGrid.flash.flashes = seed
        var kick: Int?
        var lanes: [SIMD4<Float>] = []
        let commands = try #require(made.makeCommandBuffer())
        for frame in 0..<(stop ?? 900) {
            made.encodeStep(
                features: HitTravelTests.features(frame), dt: HitTravelTests.step, on: commands)
            lanes.append(made.lastStep?.flash ?? .zero)
            if kick == nil, frame > 300, let wave = made.direction?.kickWave, wave > 0 {
                kick = frame
            }
            if stop == nil, let kick, frame >= kick + 12 { break }
        }
        commands.commit()
        commands.waitUntilCompleted()
        return (try made.readLights(), try made.readPositions(), lanes, kick)
    }

    /// The flash seeds the lit count is judged over: one seed's chain lights anywhere from
    /// about 203 to 422 particles, so one draw doesn't say how big a kick's flash is.
    static let seeds: UInt32 = 32

    /// At 1 a kick seeds the flash and, 12 frames on, far more particles are lit brighter than
    /// at 0, every particle where it is at 0; at 0 every lane is 0, so neither the field nor
    /// the light pass runs. Over `seeds` flashes the mean is over 120 and none fizzles under
    /// 80: how many are lit goes by where the flock is at that kick, and eight kicks of one run
    /// average from 135 to 1,330. Fails if the lever doesn't reach the director's frame, the seed isn't found, the
    /// front doesn't spread, the light pass moves a particle or an arm loses its least reach
    /// (mutation: `flashChance` 0.4).
    @Test func aKicksFlashLightsTheBodyAndMovesNothing() throws {
        let on = try Self.run(1)
        let kick = try #require(on.kick, "no kick wave after frame 300")
        let off = try Self.run(0, until: on.lanes.count)
        #expect(off.lanes.allSatisfy { $0 == .zero })
        #expect(on.lanes[kick].x > 0 && on.lanes[kick].z > 0, "\(on.lanes[kick])")
        #expect(on.positions == off.positions)
        func brightest(_ light: SIMD4<Float>) -> Float { max(light.x, light.y, light.z) }
        func lit(_ lights: [SIMD4<Float>]) -> Int {
            zip(lights, off.lights).filter { brightest($0.0) > 1.2 * brightest($0.1) + 0.01 }.count
        }
        var counts = [lit(on.lights)]
        for seed in 1..<Self.seeds {
            counts.append(lit(try Self.run(1, seed: seed).lights))
        }
        let mean = counts.reduce(0, +) / counts.count
        print("lit by a kick: \(counts), mean \(mean)")
        #expect(mean > 120, "\(mean) particles lit on average, \(counts)")
        #expect(counts.allSatisfy { $0 > 80 }, "a flash fizzled, \(counts)")
    }
}
