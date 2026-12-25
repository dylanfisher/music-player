import Testing

@testable import Analysis
@testable import Choreography

/// What slows the flock's own time (ADRs 0547 and 0548): a stopped sound may catch a part of the
/// flock, which a hit lets go; quiet music lets it settle, differently each time; and at their
/// levers' 0 neither does anything.
@Suite(.largeStack) struct LocalTimeTests {
    static let dt: Float = 1 / 60

    @Test func aHitLetsGoOfWhatAStopCaught() {
        var (caught, freed) = (0, 0)
        for seed in 1...60 as ClosedRange<UInt32> {
            var catching = CatchRelease()
            for _ in 0..<600 {
                _ = catching.step(.init(level: 0.9), seed: seed, dt: Self.dt)
            }
            for _ in 0..<18 { _ = catching.step(.init(level: 0.1), seed: seed, dt: Self.dt) }
            guard catching.cause == .stop else { continue }
            caught += 1
            #expect(catching.frame.amount > 0.5)
            #expect(catching.frame.movers >= CatchRelease.movers.lowerBound)
            _ = catching.step(.init(level: 0.9, kicked: true), seed: seed, dt: Self.dt)
            for _ in 0..<18 { _ = catching.step(.init(level: 0.9), seed: seed, dt: Self.dt) }
            freed += catching.frame.amount < 0.05 ? 1 : 0
        }
        #expect(caught > 15 && caught < 55, "\(caught)")
        #expect(freed == caught)
    }

    @Test func quietSettlesTheFlockEachTimeItsOwnWay() {
        var depths: [Float] = []
        for seed in 1...80 as ClosedRange<UInt32> {
            var resting = QuietRest()
            for _ in 0..<300 {
                resting.step(.init(loud: 0.9, isMapped: true), seed: seed, dt: Self.dt)
            }
            #expect(resting.frame == .init())
            var most: Float = 0
            for _ in 0..<900 {
                resting.step(.init(loud: 0.05, isMapped: true), seed: seed, dt: Self.dt)
                most = max(most, resting.frame.amount)
                #expect(resting.frame.light >= QuietRest.leastLight)
                #expect(resting.frame.reach >= QuietRest.leastReach)
            }
            depths.append(most)
            for _ in 0..<120 {
                resting.step(.init(loud: 0.9, isMapped: true), seed: seed, dt: Self.dt)
            }
            #expect(resting.frame.amount < 0.02)
        }
        #expect(depths.filter { $0 > 0.6 }.count > 12, "\(depths)")
        #expect(depths.filter { $0 < 0.2 }.count > 12, "\(depths)")
    }

    @Test func theirLeversAtZeroLeaveTheFlockItsTime() {
        func run(_ lever: Double, seed: UInt32 = 5) -> [Direction] {
            var base = TuningValues()
            var director = Director()
            director.startTrack(nil, seed: seed)
            (base[.catchRelease], base[.quietRest]) = (lever, lever)
            return DirectorTests.run(
                seconds: 40, base: base, director: director,
                source: { seconds in
                    var features = DirectorTests.hard(seconds)
                    if seconds > 15, seconds < 32 {
                        features.level *= 0.25
                        features.bands *= 0.25
                        (features.onsets, features.drums) = (.zero, .none)
                    }
                    return features
                }
            ).map(\.direction)
        }
        #expect(
            run(0).allSatisfy {
                $0.catching == .init() && $0.freeze == .init() && $0.resting == .init()
            })
        // Each comes by chance, so on some seed.
        #expect(
            (1...8).contains {
                run(1, seed: $0).contains { max($0.catching.amount, $0.freeze.amount) > 0.5 }
            })
        #expect((1...8).contains { run(1, seed: $0).contains { $0.resting.amount > 0.3 } })
    }

    /// Each catch draws its own streaks (ADR 0589), which go once the flock has its speed again, and
    /// at Speed Trails 0 the catches are the same and nothing trails.
    @Test func aCatchLeavesStreaksOfItsOwn() {
        func run(_ lever: Double, seed: UInt32) -> [Direction] {
            var base = TuningValues()
            var director = Director()
            director.startTrack(nil, seed: seed)
            base[.speedTrails] = lever
            return DirectorTests.run(
                seconds: 40, base: base, director: director,
                source: { seconds in
                    var features = DirectorTests.hard(seconds)
                    if seconds.truncatingRemainder(dividingBy: 9) > 7.5 {
                        features.level *= 0.2
                        (features.onsets, features.drums) = (.zero, .none)
                    }
                    return features
                }
            ).map(\.direction)
        }
        var shares: Set<Float> = []
        for seed in 1...6 as ClosedRange<UInt32> {
            let (with, without) = (run(1, seed: seed), run(0, seed: seed))
            #expect(with.map(\.catching) == without.map(\.catching))
            #expect(without.allSatisfy { $0.speedTrails.amount == 0 })
            #expect(with.allSatisfy { $0.catching.amount == 0 || $0.speedTrails.amount > 0 })
            var since: Float = 100
            for direction in with {
                let isCaught = direction.catching.amount > 0 || direction.freeze.amount > 0
                since = isCaught ? 0 : since + Self.dt
                #expect(since < 2.8 || direction.speedTrails.amount == 0)
            }
            shares.formUnion(with.filter { $0.speedTrails.amount > 0 }.map(\.speedTrails.share))
        }
        #expect(shares.count > 3, "\(shares)")
    }

    /// Some catches in a stop spread instead (ADR 0589), and the next kick breaks them; at Spreading
    /// Freeze 0 none does.
    @Test func someCatchesSpreadAndAKickBreaksThem() {
        func run(_ lever: Double, seed: UInt32) -> [Direction] {
            var base = TuningValues()
            var director = Director()
            director.startTrack(nil, seed: seed)
            base[.spreadingFreeze] = lever
            return DirectorTests.run(
                seconds: 60, base: base, director: director,
                source: { seconds in
                    var features = DirectorTests.hard(seconds)
                    if seconds.truncatingRemainder(dividingBy: 10) > 7 {
                        features.level *= 0.2
                        (features.onsets, features.drums) = (.zero, .none)
                    }
                    return features
                }
            ).map(\.direction)
        }
        var (spread, struck) = (0, 0)
        for seed in 1...8 as ClosedRange<UInt32> {
            #expect(run(0, seed: seed).allSatisfy { $0.freeze == .init() })
            let shown = run(1, seed: seed)
            #expect(shown.allSatisfy { $0.freeze.amount == 0 || $0.catching.amount == 0 })
            for (last, now) in zip(shown, shown.dropFirst()) {
                if last.freeze.amount == 0, now.freeze.amount > 0 { spread += 1 }
                if last.freeze.breaking == 0, now.freeze.isStruck { struck += 1 }
            }
        }
        print("freezes: \(spread) in 8 minutes, \(struck) broken by a hit")
        #expect(spread > 2 && spread < 30, "\(spread)")
        #expect(struck > 0)
    }

    /// On slow music, with a long note and no hit, a catch that spreads still ends within
    /// `mostHold`: eight slow beats of it looked stuck.
    @Test func aSpreadingCatchNeverHoldsLong() {
        var longest: Float = 0
        for seed in 1...20 as ClosedRange<UInt32> {
            var (catching, held) = (CatchRelease(), Float(0))
            for frame in 0..<3600 {
                var moment = CatchRelease.Moment()
                (moment.beat, moment.hasNote) = (1, frame % 900 > 100)
                if catching.step(moment, seed: seed, dt: 1 / 60) != nil {
                    catching.hold(longer: SpreadingFreeze.holds, most: SpreadingFreeze.mostHold)
                }
                held = catching.cause == nil ? 0 : held + 1 / 60
                longest = max(longest, held)
            }
        }
        #expect(longest > 2 && longest < SpreadingFreeze.mostHold + 0.1, "\(longest) s")
    }
}
