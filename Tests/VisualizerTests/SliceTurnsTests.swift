import Testing

@testable import Visualizer

/// When a big flock's slices are sorted (ADR 0623).
@Suite struct SliceTurnsTests {
    /// The steps of `strikes` after which a slice is taken, one due every eight.
    private static func taken(_ strikes: [Bool]) -> [Int] {
        var turns = SliceTurns()
        return strikes.indices.filter { turns.takes(every: 8, strikes: strikes[$0]) }
    }

    /// With nothing striking, one is sorted every eight steps.
    @Test func inCalmMusicASliceIsSortedEveryEightSteps() {
        #expect(Self.taken(Array(repeating: false, count: 40)) == [7, 15, 23, 31, 39])
    }

    /// Kicks at 120 a minute, each struck for 17 of 60 steps: no slice is sorted under one, and as
    /// many are sorted as without them.
    @Test func noSliceIsSortedUnderAKick() {
        let kicks = (0..<1200).map { $0 % 60 < 17 }
        let taken = Self.taken(kicks)
        #expect(taken.allSatisfy { !kicks[$0] })
        #expect(taken.count >= 1200 / 8 - 1)
        #expect(zip(taken, taken.dropFirst()).allSatisfy { $1 - $0 >= SliceTurns.apart })
    }

    /// Where hits never stop, the slices are still sorted at their rate, two turns late.
    @Test func hitsWithoutAnEndOnlyPutTheSlicesOff() {
        let taken = Self.taken(Array(repeating: true, count: 80))
        #expect(taken == [23, 31, 39, 47, 55, 63, 71, 79])
    }
}
