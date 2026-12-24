import Testing

@testable import Analysis
@testable import Choreography

/// What slows the flock's own time (ADR 0547): a stopped sound may catch a part of the
/// flock, which a hit lets go; at the lever's 0 nothing does.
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

    @Test func itsLeverAtZeroLeavesTheFlockItsTime() {
        func run(_ lever: Double, seed: UInt32 = 5) -> [Direction] {
            var base = TuningValues()
            var director = Director()
            director.startTrack(nil, seed: seed)
            base[.catchRelease] = lever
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
        #expect(run(0).allSatisfy { $0.catching == .init() })
        // Each comes by chance, so on some seed.
        #expect((1...8).contains { run(1, seed: $0).contains { $0.catching.amount > 0.5 } })
    }
}
