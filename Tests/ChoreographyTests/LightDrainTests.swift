import Testing
import simd

@testable import Choreography

/// The dark a hard kick leaves in the body (ADR 0607).
@Suite struct LightDrainTests {
    /// The drains of a minute of kicks on the beat.
    private static func run(depth: Float, lever: Float = 1) -> [Float] {
        var drain = LightDrain()
        return (0..<3600).map {
            drain.step(
                struck: $0 % 30 == 0, depth: depth, lever: lever, seed: 5, beat: 0.5, dt: 1 / 60)
        }
    }

    /// Hard music's kicks drain by varied depths and some not at all, and none does on softer or
    /// calm music, for a light kick or at lever 0.
    @Test func hardKicksDrainAndVary() {
        let hard = LightDrain.depth(kick: 1, hardness: 0.95, calm: 0)
        #expect(hard > 0.95)
        #expect(LightDrain.depth(kick: 1, hardness: 0.55, calm: 0) == 0)
        #expect(LightDrain.depth(kick: 0.5, hardness: 0.95, calm: 0) == 0)
        #expect(LightDrain.depth(kick: 0.5, lead: 1, hardness: 0.95, calm: 0) > 0.95)
        #expect(LightDrain.depth(kick: 1, lead: 1, hardness: 0.95, calm: 0.5) == 0)
        let drains = Self.run(depth: hard)
        let some = drains.filter { $0 > 0 }
        #expect(some.count > 50 && some.count < 118, "\(some.count) of 120")
        #expect(some.max()! > 0.9 && some.min()! < 0.5)
        #expect(Self.run(depth: hard, lever: 0).allSatisfy { $0 == 0 })
    }

    /// A drop's strobe starts a dark in each of its flashes, at another place and depth, in place
    /// of the whole body's; at lever 0 the body's light goes down as it did.
    @Test func aStrobeDrainsAndTheBodyStaysLit() {
        func strobe(_ drain: Float) -> (lights: [Float], darks: [(frame: Int, dark: SIMD4<Float>)])
        {
            var verbs = DropVerbs()
            verbs.flash(SeededRandom(seed: 5))
            var (lights, darks): ([Float], [(frame: Int, dark: SIMD4<Float>)]) = ([], [])
            for frame in 0..<90 {
                var direction = Direction(base: TuningValues())
                direction.light = 1
                verbs.step(&direction, drain: drain, dt: 1 / 60)
                lights.append(direction.light)
                if direction.strobeDrain.w > 0 { darks.append((frame, direction.strobeDrain)) }
            }
            return (lights, darks)
        }
        let (whole, spread) = (strobe(0), strobe(1))
        #expect(whole.darks.isEmpty && whole.lights.min()! < DropVerbs.strobeLight.low + 0.02)
        #expect(spread.lights.min()! >= 1)
        #expect(abs(spread.lights.max()! - whole.lights.max()!) < 0.01)
        let darks = spread.darks
        #expect(darks.count == Int(DropVerbs.strobeFlashes))
        for (one, next) in zip(darks, darks.dropFirst()) {
            #expect(abs(Float(next.frame - one.frame) - 60 / DropVerbs.strobeRate) <= 1)
            #expect(simd_dot(one.dark, SIMD4(SIMD3(next.dark.x, next.dark.y, next.dark.z), 0)) <= 0)
            #expect(one.dark.w != next.dark.w)
        }
        #expect(darks.map(\.dark.w).max() == 1)
    }

    /// The strobe's darks leave out one within a flash of a kick's, and no kick drains within a
    /// flash of them.
    @Test func aStrobeAndAKickKeepApart() {
        var drain = LightDrain()
        func kick(_ dt: Float) -> Float {
            drain.step(struck: true, depth: 1, lever: 1, seed: 5, beat: 0.5, dt: dt)
        }
        var struck = false
        for _ in 0..<20 where !struck { struck = kick(0.5) > 0 }
        #expect(struck)
        var dark = SIMD4<Float>(0, 0, 0, 1)
        drain.giveWay(to: &dark)
        #expect(dark.w == 0)
        _ = kick(0.2)
        while kick(0.1) > 0 {}
        for _ in 0..<5 {
            _ = drain.step(struck: false, depth: 1, lever: 1, seed: 5, beat: 0.5, dt: 0.1)
        }
        dark.w = 1
        drain.giveWay(to: &dark)
        #expect(dark.w == 1)
        #expect(kick(0.1) == 0)
    }
}
