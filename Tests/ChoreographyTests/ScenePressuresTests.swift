import Testing
import simd

@testable import Analysis
@testable import Choreography

/// What a section's change moves, and when it offers a new form (`ScenePressures`, ADR 0645).
@Suite(.largeStack) struct ScenePressuresTests {
    /// The share of 400 tracks a turn of `turn` offers a form, with `owed` turns before it that didn't.
    private static func offered(_ turn: Float, after owed: [Float] = []) -> Float {
        let count = (1...400 as ClosedRange<UInt32>).filter { seed in
            var pressures = ScenePressures()
            for (index, turn) in owed.enumerated() {
                _ = pressures.offers(turn, seed: seed &* 7919, number: 50 + index, lever: 1)
            }
            return pressures.offers(turn, seed: seed &* 7919, number: 3, lever: 1)
        }.count
        return Float(count) / 400
    }

    /// A small turn mostly keeps the form and a large one mostly offers one, and a turn that kept it
    /// makes the next likelier to. Fails if the chance doesn't go by how far the music turned.
    @Test func aSmallTurnKeepsTheFormAndALargeOneOffersOne() {
        #expect(Self.offered(0.15) < 0.15)
        #expect(Self.offered(1) > 0.75)
        #expect(Self.offered(0.4, after: [0.3, 0.3, 0.3, 0.3]) > Self.offered(0.4) + 0.05)
        var none = ScenePressures()
        #expect(none.offers(0, seed: 1, number: 1, lever: 0) && none.owed == 0)
    }

    /// The place moves farther the farther the music turned, a section that returns has the place it had,
    /// and one seed repeats where another doesn't. Fails with the places drawn afresh for each section.
    @Test func aReturningSectionBringsItsPressuresBack() {
        let (low, high) = (
            ScenePressures.Heard(repeating: 0), ScenePressures.Heard(0.8, 0.4, 0, 0, 0, 0, 0, 0)
        )
        let near = ScenePressures.Heard(0.1, 0, 0, 0, 0, 0, 0, 0)
        var (small, large): (Float, Float) = (0, 0)
        for seed in 1...50 as ClosedRange<UInt32> {
            let laid = ScenePressures.lay(
                [low, near, high, low, high], roots: [nil, nil, nil, 0, 2], seed: seed)
            #expect(laid[3].place == laid[0].place && laid[4].place == laid[2].place)
            #expect(laid.allSatisfy { simd_abs($0.place).max() <= 1 })
            small += simd_distance(laid[1].place, laid[0].place)
            large += simd_distance(laid[2].place, laid[1].place)
            #expect(
                laid
                    == ScenePressures.lay(
                        [low, near, high, low, high], roots: [nil, nil, nil, 0, 2], seed: seed))
            #expect(
                laid[2].place
                    != ScenePressures.lay(
                        [low, near, high], roots: [nil, nil, nil], seed: seed + 50)[2]
                    .place)
        }
        #expect(small > 0 && large > 2 * small, "\(small) and \(large)")
    }

    /// The sections of a hard track whose second sounds nearly like its first and whose third returns to
    /// the first: over the seeds, how many of the two change the form, and how far the pressures went.
    private static func played(lever: Double) -> (forms: Int, pressed: Float, back: Bool) {
        var base = TuningValues()
        base[.scenePressures] = lever
        var (forms, pressed, back) = (0, Float(0), true)
        for seed in 1...12 as ClosedRange<UInt32> {
            var director = DirectorPhraseTests.director(
                DirectorRecallTests.map(), seed: seed, at: 0, base: base)
            var form = director.looks.look.formation
            for end in [DirectorRecallTests.second, DirectorRecallTests.third] {
                let from = end - DirectorRecallTests.second
                DirectorRecallTests.playOn(
                    &director, from: from == 0 ? 0 : from + 1, to: end + 1, base: base)
                if director.looks.look.formation != form { forms += 1 }
                form = director.looks.look.formation
                pressed = max(pressed, simd_abs(director.pressures.shown).max())
            }
            if lever > 0, let plan = director.plan {
                let laid = director.pressures.sections(plan, seed: director.trackSeed)
                back = back && director.pressures.aim == laid[0].place
            }
        }
        return (forms, pressed, back)
    }

    /// Where the music hardly turns the director keeps the form and moves the pressures, and brings the
    /// first section's back with it; at 0 the sections change the form and nothing is pressed.
    @Test func theDirectorKeepsTheFormWhereTheMusicHardlyTurns() {
        let (off, on) = (Self.played(lever: 0), Self.played(lever: 1))
        #expect(off.forms > 12 && off.pressed == 0, "\(off)")
        #expect(on.forms < off.forms / 2 && on.pressed > 0.05 && on.back, "\(on) after \(off)")
    }
}
