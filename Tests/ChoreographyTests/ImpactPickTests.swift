import Foundation
import Testing

@testable import Choreography

/// Which big impact a moment gets (ADR 0563): by the music, the look, the track's leaning and what
/// was used lately; small and to one side at first; and runs of them that no count sets.
@Suite(.largeStack) struct ImpactPickTests {
    static func moment(
        sharp: Float = 0.4, drums: Float = 0.5, peak: Float = 1, open: Set<ImpactPicks.Kind>
    ) -> ImpactPicks.Moment {
        ImpactPicks.Moment(
            sharp: sharp, drums: drums, drive: 0.8, peak: peak, body: 0.5,
            open: Dictionary(uniqueKeysWithValues: open.map { ($0, 1) }))
    }

    /// The impacts of `minutes` of intense music at a bar of 2 s, with their bar.
    static func played(_ seed: UInt32, intense: Float = 1, minutes: Int = 6)
        -> [(bar: Int, call: ImpactPicks.Call)]
    {
        var picks = ImpactPicks()
        picks.start(seed: seed)
        var made: [(bar: Int, call: ImpactPicks.Call)] = []
        for bar in 0..<(minutes * 30) {
            picks.step(intense: intense, bar: 2, dt: 2)
            guard picks.strikes(isBar: true),
                let call = picks.pick(moment(open: Set(ImpactPicks.Kind.allCases)))
            else { continue }
            made.append((bar, call))
        }
        return made
    }

    @Test func theyVaryAndRunsHaveNoSetLength() {
        let plays = (UInt32(1)...40).map { Self.played($0) }
        #expect(Self.played(3).map(\.call) == plays[2].map(\.call))
        #expect(Self.played(1, intense: 0).isEmpty)
        let all = plays.flatMap { $0 }
        // About one or two a minute of the most intense music there is.
        let perMinute = Float(all.count) / Float(6 * plays.count)
        var (repeats, runs) = (0, [Int: Int]())
        for play in plays {
            var run = 1
            for (one, next) in zip(play, play.dropFirst()) {
                if one.call.kind == next.call.kind { repeats += 1 }
                if next.bar - one.bar <= 4 {
                    run += 1
                } else {
                    runs[run, default: 0] += 1
                    run = 1
                }
            }
        }
        let first = plays.compactMap(\.first?.call)
        let firsts = first.reduce(0) { $0 + $1.size } / Float(first.count)
        let mean = all.reduce(0) { $0 + $1.call.size } / Float(all.count)
        let aside = first.filter { $0.aside != nil }.count
        print(
            "picks: \(perMinute) a minute, runs \(runs.sorted { $0.key < $1.key }), repeats \(repeats)"
                + " of \(all.count), first \(firsts) of \(mean), \(aside) of \(first.count) aside")
        // A snap needs a riser or a build (ADR 0566).
        #expect(!all.contains { $0.call.kind == .snap })
        for kind in ImpactPicks.Kind.allCases where kind != .snap && kind != .flyby {
            #expect(all.filter { $0.call.kind == kind }.count > all.count / 12, "\(kind)")
        }
        #expect((0.4...2.5).contains(perMinute))
        #expect(repeats < all.count / 3)
        // Alone more often than not, and runs of at least three lengths.
        #expect(runs[1, default: 0] > runs[2, default: 0] && runs.count >= 4)
        #expect(firsts < mean - 0.08)
        // A collision is the whole body's at any size.
        #expect(aside > first.count * 2 / 5)
    }

    /// One hard hit leans to the slam, thick drums to the chain, and one whose lever is at 0 never
    /// runs.
    @Test func theMusicWeighsThem() {
        typealias Kind = ImpactPicks.Kind
        let all = Set(Kind.allCases)
        let (hit, roll) = (
            Self.moment(sharp: 1, drums: 0, open: all), Self.moment(sharp: 0, drums: 1, open: all)
        )
        #expect(ImpactPicks.weight(.slam, hit) > 2 * ImpactPicks.weight(.slam, roll))
        #expect(ImpactPicks.weight(.chain, roll) > 4 * ImpactPicks.weight(.chain, hit))
        for seed in UInt32(1)...30 {
            var picks = ImpactPicks()
            picks.start(seed: seed)
            for _ in 0..<5 { #expect(picks.pick(Self.moment(open: [.comet]))?.kind == .comet) }
            #expect(picks.pick(Self.moment(open: [])) == nil)
        }
    }

    /// The track's hardest hit leans to a slam and takes the whole body, but not every play gives
    /// it the same one (ADR 0592).
    @Test func theHardestHitDiffersFromPlayToPlay() {
        let calls = (UInt32(1)...40).compactMap { seed in
            var picks = ImpactPicks()
            picks.start(seed: seed)
            var moment = Self.moment(sharp: 1, open: [.comet, .slam, .chain])
            (moment.near, moment.least) = (1, 0.8)
            return picks.pick(moment)
        }
        let slams = calls.filter { $0.kind == .slam }.count
        #expect(calls.allSatisfy { $0.aside == nil && $0.size >= 0.8 })
        #expect(slams > 16 && slams < 36, "\(slams)")
    }
}
