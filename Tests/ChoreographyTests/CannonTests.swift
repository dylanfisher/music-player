import Testing

@testable import Choreography

/// When the rings are a cannon and how it eases (ADR 0511): the chance leans to hard, driving
/// parts, no two are alike, and its forces and the swimmers handed over move a little a step.
@Suite(.largeStack) struct CannonTests {
    static let dt: Float = 1.0 / 60

    static func moment(
        _ seed: UInt32, isRings: Bool = true, free: Float = 1, suit: Float = 1, kick: Float = 0,
        lever: Float = 1
    ) -> Cannon.Moment {
        Cannon.Moment(
            isRings: isRings, rings: isRings ? 1 : 0, free: free, changes: 1, seed: seed,
            suit: suit, bass: 0.8, lead: 0.4, kick: kick, drops: false, barSeconds: 2,
            lever: lever)
    }

    @Test func hardPartsDrawMoreAndNoTwoAreAlike() {
        func made(suit: Float, lever: Float = 1) -> [Cannon.Draw] {
            (0..<2000).compactMap { Cannon.drawn(Self.moment($0, suit: suit, lever: lever)) }
        }
        let hard = made(suit: Cannon.suit(partHardness: 0.9, pace: 0.9))
        let soft = made(suit: Cannon.suit(partHardness: 0.1, pace: 0.2))
        #expect(hard.count > soft.count + 600 && hard.count < 1400 && soft.count > 100)
        #expect(made(suit: 1, lever: 0).isEmpty)
        #expect(Set(hard.map(\.wall)).count > hard.count * 9 / 10)
        let swum = hard.filter { $0.swimmers > 0 }.count
        #expect((hard.count / 5...hard.count / 2).contains(swum))
    }

    /// Through a takeover midway and the rings' end, nothing steps; a kick's slug runs through
    /// and all is back at none at the end.
    @Test func itEasesInAndOut() {
        for seed in UInt32(1)...6 {
            var cannon = Cannon()
            cannon.always = true
            cannon.pinnedSwimmers = seed % 2 == 0
            var last = cannon.frame
            var (most, slugs) = (Float(0), 0)
            for step in 0..<(60 * 60) {
                let second = Float(step) * Self.dt
                cannon.step(
                    Self.moment(
                        seed, isRings: second > 1 && second < 40,
                        free: second > 15 && second < 20 ? 0 : 1,
                        kick: step % 30 == 0 ? 1 : 0),
                    dt: Self.dt)
                let now = cannon.frame
                #expect(abs(now.amount - last.amount) <= Cannon.easePace * Self.dt * 1.01)
                #expect(abs(now.released - last.released) <= Cannon.releasePace * Self.dt * 1.01)
                #expect(now.slugs.count <= Cannon.mostSlugs)
                most = max(most, now.amount)
                slugs = max(slugs, now.slugs.count)
                last = now
            }
            #expect(most == 1 && slugs > 0, "seed \(seed)")
            #expect(cannon.frame == .init() && cannon.draw == nil, "seed \(seed)")
        }
    }
}
