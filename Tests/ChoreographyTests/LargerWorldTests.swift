import Testing
import simd

@testable import Choreography

/// The world past the old edge as the director leans it (ADR 0573).
struct LargerWorldTests {
    private static func world(
        seed: UInt32, lever: Float = 1, energy: Float = 1, seconds: Float = 20
    ) -> LargerWorld {
        var world = LargerWorld()
        for _ in 0..<Int(seconds * 60) {
            world.step(changes: 0, seed: seed, energy: energy, lever: lever, dt: 1.0 / 60)
        }
        return world
    }

    @Test func aLeverOf0OpensNothing() {
        #expect(Self.world(seed: 7, lever: 0).frame == LargerWorld.Frame())
    }

    /// Some tracks are nearly bare out there and some full, and a quiet part opens it less.
    @Test func eachTrackAndPartHasItsOwn() {
        let shares = (1...24).map { Self.world(seed: $0).frame.share }
        #expect(shares.min()! < 0.3 && shares.max()! > 0.8, "\(shares)")
        #expect(shares.allSatisfy { (0...1).contains($0) })
        for seed in UInt32(1)...8 {
            #expect(
                Self.world(seed: seed, energy: 0).frame.share < Self.world(seed: seed).frame.share)
        }
    }

    /// A new look glides, and a lever turned to 0 closes the world over seconds, not at once.
    @Test func itEases() {
        var world = Self.world(seed: 3)
        var last = world.frame
        world.step(changes: 1, seed: 3, energy: 0.2, lever: 1, dt: 1.0 / 60)
        #expect(abs(world.frame.share - last.share) < 0.02)
        #expect(simd_distance(world.frame.side, last.side) < 0.02)
        for frame in 0..<Int(LargerWorld.openSeconds * 60) + 2 {
            last = world.frame
            world.step(changes: 1, seed: 3, energy: 0.2, lever: 0, dt: 1.0 / 60)
            #expect(last.weight - world.frame.weight < 0.01, "frame \(frame)")
        }
        #expect(world.frame == LargerWorld.Frame())
    }
}
