import Metal
import Testing
import simd

@testable import Analysis
@testable import Visualizer

/// The parts of the flock that take no forces, moved on where they're drawn (ADR 0568).
@Suite(.serialized, .largeStack) struct CarriedFlockTests {
    /// A frame of hard music drawn at 640 by 360, `dt` seconds on.
    private static func frame(
        _ made: FlockRenderer, _ frame: Int, into target: MTLTexture, dt: Float = 1.0 / 120
    ) throws -> [Float] {
        let commands = try #require(made.makeCommandBuffer())
        let features = DirectorTests.hard(Double(frame) / 120)
        made.encodeFrame(into: target, features: features, dt: dt, headroom: 1, on: commands)
        commands.commit()
        commands.waitUntilCompleted()
        #expect(commands.error == nil)
        return try made.pixels(of: target)
    }

    /// Fails if a particle moved on in the lines' kernel goes elsewhere than in its own pass, is
    /// drawn otherwise, there or in a redraw of the same step, or moves twice; or if the splat's
    /// sample leaves the flock's next step far from the one read off the whole flock.
    /// With `trails` the slow trails read where each particle was too.
    @Test(arguments: [false, true]) func theTilesMoveTheFlockAsItsOwnPassDoes(trails: Bool) throws {
        let made = try (0..<2).map { _ in try HalfSteerTests.flock() }
        let targets = try made.map { try $0.makeTarget(width: 640, height: 360) }
        for flock in made {
            flock.carried.isOff = true
            if trails {
                flock.directing = {
                    ($0.ambience.trail, $0.ambience.trailShare, $0.ambience.trailSeconds) = (
                        1, 1, 4
                    )
                }
            }
            // Which particles share a part follows the sort, whose order in a cell isn't fixed.
            flock.sortSteps = 0
        }
        // Steps alone: a drawn frame's counts reach the next frames when the GPU is done.
        for flock in made { try HalfSteerTests.step(flock, 0..<60) }
        #expect(try made[0].readPositions() == made[1].readPositions())
        made[1].carried.isOff = false
        for (at, dt) in [(60, Float(1.0 / 120)), (60, 0)] {
            let drawn = try (0..<2).map { try Self.frame(made[$0], at, into: targets[$0], dt: dt) }
            #expect(made[1].carried.moved == (dt > 0) && !made[0].carried.moved)
            let apart = zip(drawn[0], drawn[1]).reduce(0) { $0 + abs($1.0 - $1.1) }
            #expect(apart <= (dt > 0 ? 0 : 1e-3 * drawn[0].reduce(0, +)), "\(dt) s: \(apart)")
            #expect(try made[0].readPositions() == made[1].readPositions())
            #expect(try made[0].readVelocities() == made[1].readVelocities())
        }
        for at in 61..<65 {
            for index in 0..<2 { _ = try Self.frame(made[index], at, into: targets[index]) }
        }
        let (own, tiles) = (try made[0].readPositions(), try made[1].readPositions())
        let apart = zip(own, tiles).map { simd_distance($0, $1) }.sorted()
        #expect(apart[apart.count * 99 / 100] < 0.001, "\(apart[apart.count * 99 / 100])")
    }

    /// Fails if a coasting particle that a catch holds back, or a freeze, or that trails for its
    /// speed, goes elsewhere than in the passes of its own the kernel stands in for (ADR 0590).
    @Test(arguments: [false, true]) func theTilesHoldTheFlockAsItsOwnPassesDo(spreads: Bool) throws
    {
        let made = try (0..<2).map { _ in try HalfSteerTests.flock() }
        let targets = try made.map { try $0.makeTarget(width: 640, height: 360) }
        for flock in made {
            flock.carried.isOff = true
            flock.sortSteps = 0
            flock.directing = { FlockPerfLane.catches(&$0, seconds: 0.4, spreads: spreads) }
            try HalfSteerTests.step(flock, 0..<60)
        }
        made[1].carried.isOff = false
        for at in 60..<64 {
            for index in 0..<2 { _ = try Self.frame(made[index], at, into: targets[index]) }
            #expect(!made[1].carried.waits)
        }
        let (own, tiles) = (try made[0].readPositions(), try made[1].readPositions())
        let apart = zip(own, tiles).map { simd_distance($0, $1) }.sorted()
        #expect(apart[apart.count * 99 / 100] < 0.001, "\(apart[apart.count * 99 / 100])")
        let light = try (0..<2).map { try made[$0].pixels(of: targets[$0]).reduce(0, +) }
        #expect(abs(light[1] / light[0] - 1) < 0.01, "\(light)")
    }

    /// Fails if a frame that draws half of the flock and leaves the other where it was (ADR 0615)
    /// draws another picture, or takes the flock elsewhere, than one that moves it all: with a kick,
    /// a burst, which changes the parts, slow trails or the slices of a sort on the way.
    @Test(arguments: ["kick", "burst", "trails", "sorts"]) func theHalfLeftCatchesUp(
        _ state: String
    ) async throws {
        try await FlockPipelines.accentsBuilt()
        let made = try (0..<2).map { _ in try HalfSteerTests.flock() }
        let targets = try made.map { try $0.makeTarget(width: 640, height: 360) }
        made[0].carried.movesAll = true
        for flock in made {
            if state != "sorts" { flock.sortSteps = 0 }
            if state == "trails" {
                flock.directing = {
                    ($0.ambience.trail, $0.ambience.trailShare, $0.ambience.trailSeconds) = (
                        1, 1, 4
                    )
                }
            }
        }
        var left = 0
        var (light, off) = (Float(0), Float(0))
        // The fast particles' speed: the most in the kick or the burst, and just before it.
        var (fast, before) = ([Float(0), 0], [Float(0), 0])
        for at in 0..<48 {
            for flock in made where state == "kick" || state == "burst" {
                if state == "burst", at == 16 { flock.fire(.burst) }
                flock.directing = { if state == "kick", at == 16 { $0.kickWave = 1 } }
            }
            let drawn = try (0..<2).map { try Self.frame(made[$0], at, into: targets[$0]) }
            #expect(made[0].carried.behind == nil)
            left += made[1].carried.behind == nil ? 0 : 1
            light += drawn[0].reduce(0, +)
            off += zip(drawn[0], drawn[1]).reduce(0) { $0 + abs($1.0 - $1.1) }
            guard at >= 15, at % 3 == 0 else { continue }
            for index in 0..<2 {
                let speeds = try made[index].readVelocities().map { simd_length($0.lowHalf) }
                let now = speeds.sorted()[speeds.count * 95 / 100]
                if at == 15 { before[index] = now }
                fast[index] = max(fast[index], now)
            }
        }
        #expect(left >= 40, "\(left)")
        #expect(off < 0.03 * light, "\(off / light)")
        #expect(abs(before[1] / before[0] - 1) < 0.01, "\(before)")
        #expect(abs(fast[1] / fast[0] - 1) < 0.02, "\(fast)")
        let places = try made.map { try $0.readPositions() }
        let apart = zip(places[0], places[1]).map { simd_distance($0, $1) }.sorted()
        #expect(apart[apart.count / 2] < 0.003, "\(apart[apart.count / 2])")
    }
}
