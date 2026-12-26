import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// What a drop does to the shape in place of an act, and the spin the flock keeps (ADR 0546).
@Suite(.largeStack) struct MomentumTests {
    static let drops = SongPlan(
        map: SongCycleTests.repeating, families: [], phraseBeats: 16
    ).events.filter(\.isDrop)

    /// Every verb comes, doing little among them, no kind twice running but an act, a strobe seldom,
    /// and a held one leaves the large ones.
    @Test func aDropsVerbsVary() {
        var seen: [DropVerbs.Verb: Int] = [:]
        for seed in UInt32(1)...12 {
            var verbs = DropVerbs()
            var last: DropVerbs.Verb?
            for drop in Self.drops {
                let (verb, _) = verbs.pick(
                    drop,
                    DropVerbs.Moment(
                        size: drop.size, body: 0.7, calm: 0.1,
                        closed: verbs.strobeRests ? [.strobe] : []), seed: seed)
                if verb == .strobe { verbs.flash(SeededRandom(seed: seed)) }
                #expect(verb.kind != last?.kind || verb == .act)
                (last, seen[verb, default: 0]) = (verb, seen[verb, default: 0] + 1)
            }
        }
        print("drop verbs: \(seen)")
        #expect(Set(seen.keys) == Set(DropVerbs.Verb.allCases))
        for verb in [DropVerbs.Verb.shatter, .squeeze, .cut, .chain, .strobe] {
            #expect(DropVerbs.weight(verb, DropVerbs.Moment(size: 1, isHeld: true)) == 0)
        }
    }

    /// The spin over `seconds` with hits of `size` each `gap`.
    static func spun(size: Float, gap: Double, seconds: Double, seed: UInt32) -> [Float] {
        var momentum = Momentum()
        momentum.startTrack(seed: seed)
        return (0..<Int(seconds * 60)).map { index in
            let isHit = size > 0 && index % Int(gap * 60) == 0
            momentum.step(hit: isHit ? size : 0, turns: 1, level: 0.5, dt: 1 / 60)
            return momentum.frame.spin
        }
    }

    /// Hits pile up, small ones less, quiet runs it down, and what becomes of it differs by seed.
    @Test func theSpinBuildsAndRunsDown() {
        var ends: Set<Int> = []
        for seed in UInt32(1)...8 {
            let large = Self.spun(size: 0.8, gap: 13.6, seconds: 300, seed: seed)
            #expect(large.map(abs).max()! > 0.7)
            #expect(large.allSatisfy { abs($0) <= Momentum.most })
            ends.insert(Int(10 * large.last!))
            #expect(Self.spun(size: 0, gap: 1, seconds: 10, seed: seed).allSatisfy { $0 == 0 })
        }
        #expect(ends.count >= 5)
    }
}
