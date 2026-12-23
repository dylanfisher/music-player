import Metal
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// A piano note's light as a chain (ADR 0460) on this Mac's GPU, from the director's strike to
/// the particles: with Flash Travel at 1 a struck note's lit particles run as branches, where at
/// 0 they fill a disc on the frame round the note.
@Suite(.serialized, .largeStack) struct NoteChainWiringTests {
    static let dt: Float = 1.0 / 60
    static let strike = 240

    static func features(_ frame: Int, key: Float) -> LiveFeatures {
        var made = RiftPunchWiringTests.features(frame)
        if frame >= strike { made.notes[0] = key }
        return made
    }

    struct Lit {
        var places: [SIMD3<Float>]
        var lights: [Float]
        var look: SIMD3<Float>
    }

    /// The particles' brightest channels `after` frames past a note on `key`, or with the
    /// note's light taken away (`lit` false). Rift Punches is on, so the note pushes nothing
    /// in the steer, and its rifts' pushes are zeroed, so every run's particles are the same.
    static func run(lever: Double, key: Float, lit: Bool = true, after: Int) throws -> Lit {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 32768)
        made.tuning.silenceSwarm()
        made.tuning.holdNewLevers()
        made.tuning[.riftPunch] = 1
        made.tuning[.pianoAnswers] = 0
        made.tuning[.flashTravel] = lever
        made.steerUniforms = {
            ($0.rifts.0.w, $0.rifts.4.w, $0.rifts.8.w, $0.rifts.12.w) = (0, 0, 0, 0)
        }
        made.follow(track: VisualizedTrack(title: "piano", artist: nil, genre: nil), seed: 1)
        for frame in 0...(strike + after) {
            if frame == strike, !lit { made.tuning[.pianoNotes] = 0 }
            let commands = try #require(made.makeCommandBuffer())
            made.encodeStep(features: features(frame, key: key), dt: dt, on: commands)
            commands.commit()
            commands.waitUntilCompleted()
        }
        let look = try #require(made.lastStep).noteShape
        return Lit(
            places: try made.readPositions().map { SIMD3($0.x, $0.y, $0.z) },
            lights: try made.readLights().map { max($0.x, $0.y, $0.z) },
            look: SIMD3(look.x, look.y, look.z))
    }

    /// The particles `run` lights over half as much again as `none`, the share they are of the
    /// flock inside the disc that holds nine in ten of them on the frame, and the light added.
    static func figure(_ run: Lit, over none: Lit) -> (count: Int, fill: Double, added: Float) {
        let lit = run.lights.indices.filter { run.lights[$0] > 1.5 * none.lights[$0] }
        let middle = lit.map { run.places[$0] }.reduce(.zero, +) / Float(max(lit.count, 1))
        func aside(_ index: Int) -> Float {
            let offset = run.places[index] - middle
            return simd_length(offset - simd_dot(offset, run.look) * run.look)
        }
        let distances = lit.map(aside).sorted()
        let edge = distances.isEmpty ? 0 : distances[distances.count * 9 / 10]
        let inside = run.lights.indices.filter { aside($0) <= edge }.count
        let added = zip(run.lights, none.lights).map { $0 - $1 }.reduce(0, +)
        return (lit.count, 0.9 * Double(lit.count) / Double(max(inside, 1)), added)
    }

    /// 12 frames after a note, the pool lights over 0.8 of its disc and the chain about 0.07 of
    /// its own, with under half the pool's light, and no particle moved. Fails if the steer
    /// keeps the pool with the lever up, the note starts no chain, the chain fills in, or it
    /// adds more light than the glint did.
    @Test(arguments: [Float(50), 76]) func aNotesLightRunsAsBranchesNotADisc(_ key: Float) throws {
        let none = try Self.run(lever: 0, key: key, lit: false, after: 12)
        let (poolRun, chainRun) = (
            try Self.run(lever: 0, key: key, after: 12), try Self.run(lever: 1, key: key, after: 12)
        )
        #expect(poolRun.places == chainRun.places)
        let (pool, chain) = (
            Self.figure(poolRun, over: none), Self.figure(chainRun, over: none)
        )
        print("a note's chain \(chain), the pool \(pool)")
        #expect(pool.fill > 0.7, "\(pool)")
        #expect(chain.count > 100, "\(chain)")
        #expect(chain.fill < 0.2, "\(chain)")
        #expect(chain.added > 0 && chain.added < pool.added, "\(chain) against \(pool)")
    }
}
