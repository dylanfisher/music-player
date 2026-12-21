import Testing

@testable import Analysis
@testable import Choreography

/// Mingles held between two looks (`MingleHold`, ADR 0495).
@Suite(.largeStack) struct MingleHoldTests {
    /// The holds drawn for changes 0 to 999 of a 20 s mingle with 2 s bars, in a part
    /// `softness` soft, at Hold Between Looks `lever`.
    static func holds(softness: Float, lever: Float = 1) -> [(hold: MingleHold, seconds: Float)?] {
        (0..<1000).map {
            MingleHold.drawn(
                lever: lever, softness: softness, cuts: 0, seed: 3, change: $0, seconds: 20,
                bar: 2)
        }
    }

    /// About a quarter of mingles hold, more on soft parts, none at the lever's 0 nor where
    /// the track cuts on phrases; each stops between 0.3 and 0.7 for 8 to 32 bars, and some
    /// go back part of the way once.
    @Test func someMinglesHoldForBars() throws {
        let (hard, soft) = (Self.holds(softness: 0), Self.holds(softness: 1))
        let share = { (drawn: [(hold: MingleHold, seconds: Float)?]) in
            Float(drawn.compactMap { $0 }.count) / Float(drawn.count)
        }
        #expect(abs(share(hard) - MingleHold.chance.lowerBound) < 0.05, "\(share(hard))")
        #expect(abs(share(soft) - MingleHold.chance.upperBound) < 0.05, "\(share(soft))")
        #expect(Self.holds(softness: 1, lever: 0).allSatisfy { $0 == nil })
        let cut = MingleHold.drawn(
            lever: 1, softness: 1, cuts: 0.8, seed: 3, change: 1, seconds: 20, bar: 2)
        #expect(cut == nil)
        var backs = 0
        for (hold, seconds) in soft.compactMap({ $0 }) {
            let first = hold.legs[1]
            #expect(first.from == first.to && MingleHold.shares.contains(first.from))
            let bars = (first.until - hold.legs[0].until) * seconds / 2
            #expect(bars >= 7.99 && bars <= 32.01, "\(bars) bars")
            if hold.legs.count == 5 { backs += 1 }
            #expect(hold.legs.last?.to == 1 && hold.legs.last?.until == 1)
        }
        #expect(backs > 0 && backs < soft.compactMap { $0 }.count / 2, "\(backs)")
    }

    /// A held mingle's share is exactly 0 at its start and 1 at its end, eases into and out
    /// of each hold, and never jumps.
    @Test func aHoldEasesAndNeverJumps() throws {
        for (hold, _) in Self.holds(softness: 1).compactMap({ $0 }).prefix(60) {
            #expect(hold.share(at: 0) == 0 && hold.share(at: 1) == 1)
            let steps = 20_000
            var last: Float = 0
            for index in 1...steps {
                let share = hold.share(at: Float(index) / Float(steps))
                // The steepest leg moves its share over a twentieth of the progress at most
                // here, at 1.5 times its mean pace at its middle.
                #expect(abs(share - last) < 0.01, "\(hold) at \(index)")
                last = share
            }
            // Just inside each hold the share has eased to it: still, not arriving at speed.
            for (index, leg) in hold.legs.enumerated() where leg.from == leg.to {
                let start = hold.legs[index - 1].until
                let near = hold.share(at: start - 1e-3)
                #expect(abs(near - leg.from) < 1e-3, "\(near) against \(leg.from)")
            }
        }
    }

    /// The director's held mingle: its share stops part way and holds, both looks still
    /// mingling, and at Hold Between Looks 0 no mingle holds.
    @Test func theDirectorHoldsAMingle() throws {
        var held = 0
        for seed: UInt32 in 1...12 {
            var base = LookMingleTests.base()
            base[.mingleHold] = 1
            var director = DirectorPhraseTests.director(
                LookMingleTests.map(calm: 0.8), seed: seed, at: 6)
            director.changeLook(.hand, over: 10, base: base, mingle: true)
            guard let hold = director.looks.mingleHold else { continue }
            held += 1
            let stop = hold.legs[1].from
            let length = director.looks.seconds
            director.looks.step(dt: length * (hold.legs[0].until + hold.legs[1].until) / 2)
            let mingle = try #require(director.looks.mingle)
            #expect(abs(mingle.share - stop) < 1e-4, "\(mingle.share) against \(stop)")
        }
        #expect(held > 0)
        var base = LookMingleTests.base()
        base[.mingleHold] = 0
        var director = DirectorPhraseTests.director(LookMingleTests.map(calm: 0.8), at: 6)
        director.changeLook(.hand, over: 10, base: base, mingle: true)
        #expect(director.looks.mingles && director.looks.mingleHold == nil)
    }

    /// A boundary that ends a held mingle hands its share on to a plain change from where it
    /// is: the shape doesn't jump.
    @Test func endingAHeldMingleDoesntJump() throws {
        var base = LookMingleTests.base()
        base[.mingleHold] = 1
        for seed: UInt32 in 1...24 {
            var director = DirectorPhraseTests.director(
                LookMingleTests.map(calm: 0.8), seed: seed, at: 6)
            director.changeLook(.hand, over: 10, base: base, mingle: true)
            guard let hold = director.looks.mingleHold else { continue }
            director.looks.step(dt: director.looks.seconds * hold.legs[1].until * 0.9)
            let before = director.looks.shape
            director.looks.unmingle(over: 0.5)
            #expect(director.looks.shape == before)
            #expect(director.looks.mingleHold == nil)
            return
        }
        Issue.record("no seed held")
    }
}
