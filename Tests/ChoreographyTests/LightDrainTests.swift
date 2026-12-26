import Testing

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
}
