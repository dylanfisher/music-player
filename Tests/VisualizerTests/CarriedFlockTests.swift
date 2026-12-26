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

    /// Fails if a flock let go by quiet music's rest, a catch or a freeze gets less far in the frames
    /// after, moved half at a time (ADR 0624), than one moved whole, or goes otherwise while held. The half
    /// left takes its late step by the share it has a frame later, so the held go up to 9% farther in
    /// the first frames.
    @Test(arguments: ["rest", "catch", "freeze"])
    func aHeldFlockLetsGoAsFast(_ hold: String) throws {
        let made = try (0..<2).map { _ in try HalfSteerTests.flock() }
        let targets = try made.map { try $0.makeTarget(width: 640, height: 360) }
        made[0].carried.movesAll = true
        for flock in made {
            flock.sortSteps = 0
            guard hold == "freeze" else { continue }
            // The time its stillness takes to spread.
            flock.directing = { FlockPerfLane.catches(&$0, seconds: 0.65, spreads: true) }
            try HalfSteerTests.step(flock, 0..<60)
        }
        // Held to the first of these frames and up to the second, then let go.
        let reads = [15, 23, 26, 30, 39]
        var places = [[[SIMD4<Float>]]](repeating: [], count: 2)
        var left = 0
        for at in 0...39 {
            for index in 0..<2 {
                made[index].directing = {
                    if hold == "rest" {
                        ($0.resting.amount, $0.resting.least) = (at <= 23 ? 1 : 0, 0.1)
                        return
                    }
                    // A catch is still whole at 0.7 s, and a freeze breaks from there on.
                    let spreads = hold == "freeze"
                    let seconds = at <= 23 && spreads ? 0.65 : 0.7 + Float(max(at - 23, 0)) / 120
                    FlockPerfLane.catches(&$0, seconds: seconds, spreads: spreads)
                }
                _ = try Self.frame(made[index], at, into: targets[index])
            }
            left += made[1].carried.behind == nil ? 0 : 1
            guard reads.contains(at) else { continue }
            for index in 0..<2 { places[index].append(try made[index].readPositions()) }
        }
        #expect(left >= 30, "\(left)")
        // The way a frame of the slow particles, the held among them, of the middle one and of the
        // fast ones, in each stretch.
        let ways = places.map { read in
            (1..<reads.count).map { stretch in
                let way = zip(read[stretch - 1], read[stretch]).map { simd_distance($0, $1) }
                    .sorted()
                let frames = Float(reads[stretch] - reads[stretch - 1])
                return [10, 50, 95].map { way[way.count * $0 / 100] / frames }
            }
        }
        for (whole, half) in zip(ways[0].joined(), ways[1].joined()) {
            #expect((0.97...1.1).contains(half / whole), "\(ways)")
        }
        #expect(ways[0][3][0] > 1.5 * ways[0][0][0], "\(ways)")
    }

    /// Fails if a frame that draws half of the flock and leaves the other where it was (ADR 0615)
    /// draws another picture, or takes the flock elsewhere, than one that moves it all: with a kick,
    /// a burst, which changes the parts, slow trails or the slices of a sort on the way, or as quiet
    /// music's rest holds it (ADR 0624), or a catch, with its streaks and slow trails.
    @Test(arguments: ["kick", "burst", "trails", "sorts", "rest", "catch and trails"])
    func theHalfLeftCatchesUp(_ state: String) async throws {
        try await FlockPipelines.accentsBuilt()
        let made = try (0..<2).map { _ in try HalfSteerTests.flock() }
        let targets = try made.map { try $0.makeTarget(width: 640, height: 360) }
        made[0].carried.movesAll = true
        for flock in made {
            if state != "sorts" { flock.sortSteps = 0 }
            let (rests, trails) = (state == "rest", state.hasSuffix("trails"))
            let caught = state.hasPrefix("catch")
            if rests || trails {
                flock.directing = {
                    if caught { FlockPerfLane.catches(&$0, seconds: 0.4, spreads: false) }
                    if rests {
                        ($0.resting.amount, $0.resting.least, $0.resting.movers) = (1, 0.1, 0.1)
                    }
                    guard trails else { return }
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
