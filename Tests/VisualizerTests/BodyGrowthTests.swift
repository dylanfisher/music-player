import Foundation
import Metal
import Testing
import simd

@testable import Choreography
@testable import Visualizer

/// A composition's body grows unevenly out of its own edge (ADR 0525), and with no composition
/// the step is as it was.
@Suite(.largeStack) struct BodyGrowthTests {
    static func placement(share: Float) -> Ikebana.Placement {
        var place = Ikebana.Placement()
        place.share = share
        place.growth.lean = 0.25
        place.growth.scale = 1.5
        place.growth.place = SIMD3(31, 17, 53)
        place.growth.length = 1.2
        return place
    }

    /// The flock after 5 s of silence under `place`.
    static func flock(_ place: Ikebana.Placement) throws -> [SIMD4<Float>] {
        let renderer = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: 16_384)
        renderer.tuning[.director] = 0
        renderer.tuning.holdFlockLevers()
        for _ in 0..<300 {
            try autoreleasepool {
                var u = renderer.makeUniforms(
                    .untapped, dt: 1 / 60, headroom: 1, width: 64, height: 64)
                BodyGrowthShaders.encode(&u, place, up: SIMD3(0, 1, 0))
                let commands = try #require(renderer.makeCommandBuffer())
                renderer.encodeStep(&u, on: commands)
                commands.commit()
                commands.waitUntilCompleted()
            }
        }
        return try renderer.readPositions()
    }

    /// How uneven the edge is: the deviation over the mean of how far out nine tenths of the
    /// flock lie, over 26 ways round the middle.
    static func unevenness(_ flock: [SIMD4<Float>]) -> Float {
        var ways: [SIMD3<Float>] = []
        for x in -1...1 {
            for y in -1...1 {
                for z in -1...1 where (x, y, z) != (0, 0, 0) {
                    ways.append(simd_normalize(SIMD3(Float(x), Float(y), Float(z))))
                }
            }
        }
        var out = [[Float]](repeating: [], count: ways.count)
        for point in flock {
            let p = SIMD3(point.x, point.y, point.z)
            let nearest = ways.indices.max { simd_dot(ways[$0], p) < simd_dot(ways[$1], p) }!
            out[nearest].append(simd_length(p))
        }
        let edges = out.map { $0.isEmpty ? 0 : $0.sorted()[$0.count * 9 / 10] }
        let mean = edges.reduce(0, +) / Float(edges.count)
        let square = edges.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Float(edges.count)
        return square.squareRoot() / mean
    }

    /// The share of two flocks that lie in the same places, by cells a third of a reach wide.
    static func shared(_ one: [SIMD4<Float>], _ other: [SIMD4<Float>]) -> Float {
        func counts(_ flock: [SIMD4<Float>]) -> [SIMD3<Int32>: Int] {
            Dictionary(grouping: flock) {
                SIMD3<Int32>((SIMD3($0.x, $0.y, $0.z) * 3).rounded(.down))
            }.mapValues(\.count)
        }
        let (mine, theirs) = (counts(one), counts(other))
        return Float(mine.reduce(0) { $0 + min($1.value, theirs[$1.key] ?? 0) }) / Float(one.count)
    }

    /// Fails if the pass doesn't run, or holds a round body.
    @Test func aCompositionsBodyGrowsUnevenly() throws {
        let plain = try Self.flock(Self.placement(share: 0))
        let grown = try Self.flock(Self.placement(share: 1))
        let (round, uneven) = (Self.unevenness(plain), Self.unevenness(grown))
        print("body growth: unevenness \(round) to \(uneven)")
        #expect(uneven > 2 * round && uneven > 0.15, "\(round) to \(uneven)")
        #expect(grown.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite })
        // Clear of the grid's guard, whose sphere would cut the extensions off in one arc.
        let guarded = grown.filter {
            simd_length(SIMD3($0.x, $0.y, $0.z)) > 0.95 * FlockSpace.gridHalfWidth
        }
        #expect(guarded.count * 100 < grown.count, "\(guarded.count) at the guard")
        // With no share every particle is where it was with no composition, bit for bit.
        #expect(plain == (try Self.flock(Ikebana.Placement())))
    }

    /// A look whose whole flock swims takes the grown shape too, where the pass left every
    /// swimmer to the sphere's hold.
    @Test func swimmersTakeTheGrownShape() throws {
        func flock(_ share: Float) throws -> [SIMD4<Float>] {
            let made = try SwimmersWiringTests.renderer()
            // The body alone: no composition or free growth of the director's.
            made.tuning[.boundOutline] = 0
            made.tuning[.ikebana] = 0
            made.steerUniforms = {
                BodyGrowthShaders.encode(
                    &$0, Self.placement(share: share), up: SIMD3(0, 1, 0))
            }
            for start in stride(from: 0, to: 900, by: 60) {
                try SwimmersWiringTests.steps(made, start..<(start + 60)) { frame in
                    if frame == 1 {
                        made.director.heardSnare.swimmers.pinned = Swimmers.Draw(share: 1)
                    }
                }
            }
            #expect(try #require(made.lastStep).swim.x == 1)
            return try made.readPositions()
        }
        let (plain, grown) = (try flock(0), try flock(1))
        let body = try Self.flock(Self.placement(share: 1))
        let (before, after) = (Self.shared(plain, body), Self.shared(grown, body))
        print("swimmers' growth: \(before) to \(after) of them where the body grows")
        #expect(after > before + 0.1, "\(before) to \(after)")
        #expect(grown.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite })
    }

    /// The grown body's edge takes nothing back from a kick: a kick flings the hardest thrown
    /// twentieth as far in 100 ms with the growth on as with it dropped at the kick, on one
    /// flock, grown alike until then. Fails if the edge holds what a hit flings as it holds the
    /// rest: 0.142 against 0.147 (mutation: `held` 1 in `growthPull`).
    @Test func theEdgeLetsAKickThrough() throws {
        let kick = 660
        func flock(thrown: Bool, grown: Bool) throws -> [SIMD4<Float>] {
            let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 16384)
            made.tuning.silenceSwarm()
            made.tuning[.director] = 1
            // The throw across the whole body, and nothing else that moves it (`HitTravelTests`).
            for lever: Tune in [.edgePatches, .smallFlocks, .bassNotes, .swellStir, .wobbleRock] {
                made.tuning[lever] = 0
            }
            let commands = try #require(made.makeCommandBuffer())
            for frame in 0..<(kick + 6) {
                if frame == kick - 1 {
                    if !thrown { made.tuning[.kickThrow] = 0 }
                    if !grown { made.steerUniforms = { $0.strands.3.w = 0 } }
                }
                made.encodeStep(features: HitTravelTests.features(frame), dt: 1 / 60, on: commands)
                if frame == kick - 2 { #expect(made.lastStep?.strands.3.w ?? 0 > 0.4) }
            }
            commands.commit()
            commands.waitUntilCompleted()
            return try made.readPositions()
        }
        func flung(grown: Bool) throws -> Float {
            let moved = zip(
                try flock(thrown: true, grown: grown), try flock(thrown: false, grown: grown)
            ).map { simd_length($0 - $1) }.sorted(by: >)
            let hardest = moved.prefix(moved.count / 20)
            return hardest.reduce(0, +) / Float(hardest.count)
        }
        let (held, free) = (try flung(grown: true), try flung(grown: false))
        print("growth: a kick flings \(held) held, \(free) free")
        #expect(free > 0.05)
        #expect(held > 0.98 * free, "\(held) of \(free)")
    }

    /// A second mass draws its share of the flock out to its own middle; without one next to
    /// nothing lies there.
    @Test func aSecondMassStandsApart() throws {
        var place = Self.placement(share: 1)
        let at = SIMD3<Float>(1.35, 0, 0)
        func there(_ place: Ikebana.Placement) throws -> Int {
            try Self.flock(place).filter {
                simd_distance(SIMD3($0.x, $0.y, $0.z), at) < 0.5
            }.count
        }
        let without = try there(place)
        place.growth.second.at = at
        place.growth.second.share = 0.15
        place.growth.second.size = 0.48
        let with = try there(place)
        print("second mass: \(without) to \(with)")
        #expect(with > 16_384 / 12 && with > 4 * without, "\(without) to \(with)")
    }
}
