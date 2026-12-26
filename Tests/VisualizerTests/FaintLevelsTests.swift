import Testing
import simd

@testable import Choreography
@testable import Visualizer

/// Levels too low to see, taken as 0 (ADR 0625), and the hits' slots, those there first.
@Suite(.serialized, .largeStack) struct FaintLevelsTests {
    /// The lanes dropped, each a little under and over what shows.
    private static var lanes: [(WritableKeyPath<FlockUniforms, Float>, Float)] {
        [
            (\.species.x, FaintLevels.weight), (\.orbit.x, FaintLevels.weight),
            (\.localOrder.x, FaintLevels.weight), (\.fold.x, FaintLevels.weight),
            (\.parts.0.w, FaintLevels.weight), (\.pulse.x, FaintLevels.weight),
            (\.pulse.z, FaintLevels.weight), (\.stereoSide.w, FaintLevels.light),
            (\.stereoLight.x, FaintLevels.light), (\.stereoLight.y, FaintLevels.light),
            (\.stereoLight.z, FaintLevels.lean), (\.stereoLight.w, FaintLevels.lean),
        ]
    }

    /// Fails if a level that shows is dropped, or one that doesn't is kept, which runs its code.
    @Test func onlyWhatIsTooFaintToSeeIsDropped() throws {
        let made = try HalfSteerTests.flock()
        try HalfSteerTests.step(made, 0..<1)
        var u = try #require(made.lastStep)
        (u.hat, u.snare, u.pulse) = (SIMD4(1, 0, 1, 0), SIMD4(1, 1, 1, 0), .zero)
        for (lane, least) in Self.lanes {
            for sign: Float in [-1, 1] {
                u[keyPath: lane] = sign * 1.01 * least
                var kept = u
                kept.dropFaint()
                #expect(kept[keyPath: lane] == sign * 1.01 * least, "\(lane)")
                u[keyPath: lane] = sign * 0.99 * least
                var dropped = u
                dropped.dropFaint()
                #expect(dropped[keyPath: lane] == 0, "\(lane)")
            }
        }
        // A lean with no hit to lean, and a build's turn that shows without its pull.
        (u.stereoLight, u.pulse) = (SIMD4(repeating: 0.5), SIMD4(0, 0.5, 0, 0))
        var leaning = u
        leaning.dropFaint()
        #expect(leaning.stereoLight == u.stereoLight && leaning.pulse == u.pulse)
        (u.hat, u.snare) = (.zero, .zero)
        u.dropFaint()
        #expect(u.stereoLight == SIMD4(0.5, 0.5, 0, 0))
    }

    /// Fails if the levels just too faint to keep move or light the flock enough to see: a step with
    /// all of them in the steer against one with none.
    @Test func whatIsDroppedDoesNotShow() throws {
        let made = try (0..<2).map { _ in try HalfSteerTests.flock() }
        for flock in made {
            flock.halfSteer.isOff = true
            flock.sortSteps = 0
            try HalfSteerTests.step(flock, 0..<60)
        }
        #expect(try made[0].readPositions() == made[1].readPositions())
        for (index, flock) in made.enumerated() {
            flock.steerUniforms = { u in
                (u.hat, u.snare) = (SIMD4(1, 0, 1, 0), .zero)
                for (lane, least) in Self.lanes {
                    u[keyPath: lane] = index == 0 ? 0 : 0.99 * least
                }
                var body = FormBody.Frame()
                (body.apart, body.parts) = (u.parts.0.w, 3)
                let centers = FormBody.centers(body).map { $0 * u.reach.x }
                u.parts = (
                    SIMD4(centers[0], body.apart), SIMD4(centers[1], body.parts),
                    SIMD4(centers[2], FormBody.scale(body))
                )
            }
            try HalfSteerTests.step(flock, 60..<61)
        }
        func apart(_ read: (FlockRenderer) throws -> [SIMD4<Float>]) throws -> Float {
            let (none, faint) = (try read(made[0]), try read(made[1]))
            let size = none.map { simd_length(SIMD3($0.x, $0.y, $0.z)) }.reduce(0, +)
            let off = zip(none, faint).map {
                simd_length(SIMD3($0.x - $1.x, $0.y - $1.y, $0.z - $1.z))
            }
            return off.reduce(0, +) / size
        }
        let (moved, lit) = try (apart { try $0.readVelocities() }, apart { try $0.readLights() })
        #expect(moved < 0.005 && lit < 0.005, "\(moved) \(lit)")
        #expect(moved > 0, "the levels didn't reach the steer")
    }

    /// Fails if a shock or a comet is left past an empty slot, where the kernels stop, or a kick's
    /// wave, which has slots of its own, takes one.
    @Test func theHitsThereAreComeFirst() {
        let shell = Shock(center: .zero, shape: SIMD4(1, 0.1, 0.5, 0))
        let burst = Shock(center: .zero, shape: SIMD4(1, 0.1, 0.5, -3))
        let wave = Shock(center: .zero, shape: SIMD4(1, 0.1, 0.5, 2))
        #expect(
            [.none, wave, shell, .none, burst, .none].shellsFirst
                == [shell, burst, .none, .none, .none, .none])
        var swirling = Comet.none
        swirling.swirl.x = 1
        #expect([Comet.none, swirling].flyingFirst == [swirling, .none])
        #expect([Comet]().flyingFirst == [.none, .none])
    }

    /// Fails if a kick's wave too faint to see keeps a slot, or one that still shows loses it.
    @Test func aFaintWaveLeavesItsSlot() {
        func waves(_ moved: Float, _ light: Float) -> SIMD4<Float> {
            FlockWaveShaders.uniform([Shock(center: .zero, shape: SIMD4(moved, 0.4, light, 2))]).1
        }
        #expect(waves(1e-6, 1e-5) == .zero)
        #expect(waves(1e-3, 1e-5).w == 2 && waves(1e-6, 0.01).w == 2)
    }
}
