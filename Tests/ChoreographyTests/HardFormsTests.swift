import Testing
import simd

@testable import Choreography

/// When hard forms stand and how they ease (ADR 0514), and that a burst brings in no flat
/// figure.
@Suite(.largeStack) struct HardFormsTests {
    static let dt: Float = 1.0 / 60

    static func moment(
        _ seed: UInt32, suit: Float = 0.7, opens: Bool = true, free: Float = 1,
        drops: Bool = false, kick: Float = 0, lever: Float = 1
    ) -> HardForms.Moment {
        HardForms.Moment(
            seed: seed, suit: suit, opens: opens, free: free, drops: drops, kick: kick,
            barSeconds: 2, lever: lever)
    }

    /// The showings in ten minutes on each of 40 seeds, at 10 steps a second.
    static func showings(suit: Float, opens: Bool = true, lever: Float = 1) -> Int {
        (UInt32(1)...40).reduce(0) { sum, seed in
            var forms = HardForms()
            var count = 0
            for _ in 0..<6000 {
                let before = forms.draw == nil
                forms.step(moment(seed, suit: suit, opens: opens, lever: lever), dt: 0.1)
                if before, forms.draw != nil { count += 1 }
            }
            return sum + count
        }
    }

    /// Now and then: on hard, sparse, dark music held long every minute or three, on calm
    /// music seldom, and none where something else has the frame or at 0.
    @Test func theyStandNowAndThen() {
        let hard = HardForms.suit(
            partHardness: 0.8, onsetRate: 2, highs: 0.3, heldBars: 20, calm: 0.1)
        let calm = HardForms.suit(
            partHardness: 0.1, onsetRate: 1, highs: 0.3, heldBars: 20, calm: 0.9)
        let (often, seldom) = (Self.showings(suit: hard), Self.showings(suit: calm))
        print("hard forms in 400 minutes: hard \(often), calm \(seldom)")
        #expect((400 / 3...400).contains(often))
        #expect(seldom > 0 && seldom < often / 5)
        #expect(Self.showings(suit: hard, opens: false) == 0)
        #expect(Self.showings(suit: hard, lever: 0) == 0)
    }

    /// Every showing differs, none a whole box, and it rises, stands and falls with no step;
    /// a drop lets it go within two seconds.
    @Test func theyEaseInAndOutAndGiveWay() throws {
        for seed in UInt32(1)...20 {
            let draw = try #require(
                HardForms.drawn(Self.moment(seed), count: 1, always: true))
            #expect(draw != HardForms.drawn(Self.moment(seed), count: 2, always: true))
            #expect((2...HardForms.mostFaces).contains(draw.faces.count))
            for face in draw.faces { #expect(abs(simd_dot(face.across, face.along)) < 1e-4) }
            let drop = seed % 2 == 0 ? 15.0 : .infinity
            var forms = HardForms()
            forms.always = true
            var (last, most, ended): (Float, Float, Double?) = (0, 0, nil)
            for step in 0..<(60 * 90) where ended == nil {
                let second = Double(step) / 60
                forms.step(
                    Self.moment(seed, drops: second == drop, kick: step % 30 == 0 ? 1 : 0),
                    dt: Self.dt)
                let now = forms.frame.amount
                #expect(abs(now - last) <= Self.dt / HardForms.yieldSeconds * 1.01)
                if step > 0, now == 0 { ended = second }
                (last, most) = (now, max(most, now))
            }
            let end = try #require(ended)
            #expect(most == 1)
            #expect(drop == .infinity ? end > 20 : end > drop && end < drop + 2)
        }
    }

    /// A burst never cuts to the galaxy, whose arms its light would trace flat, and a section
    /// still may. Fails without the second pick.
    @Test func aBurstBringsInNoFlatFigure() {
        func galaxies(_ reason: LookDirector.Reason) -> Int {
            let traits = TrackCharacter.Traits(hardness: 0.3, pace: 0.5, drops: 0.9, calm: 0.2)
            var random = SeededRandom(seed: 11)
            var looks = LookDirector()
            return (0..<1000).reduce(0) { count, _ in
                looks.step(dt: 10)
                let look = looks.change(
                    reason, traits: traits, fixed: nil, over: 1, random: &random)
                return count + (Formation.flat.contains(look.formation) ? 1 : 0)
            }
        }
        #expect(galaxies(.burst) == 0)
        #expect(galaxies(.section) > 10)
    }
}
