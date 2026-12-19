import Testing

@testable import Choreography

/// How much of the body the snare's throw takes (ADR 0442), as the director directs it.
@Suite struct SnarePartsTests {
    /// Over 4,000 look numbers every kind comes about, each as often as its weight at Snare
    /// Parts 1. Mutation: a weight of 0 for the pieces fails.
    @Test func eachKindComesAboutAsOftenAsItsWeight() {
        var random = SeededRandom(seed: 7)
        var counts: [SnareParts.Kind: Int] = [:]
        let draws = 4000
        for _ in 0..<draws { counts[SnareParts.kind(random.next(), lever: 1), default: 0] += 1 }
        #expect(Set(counts.keys) == Set(SnareParts.Kind.allCases), "\(counts)")
        let total = SnareParts.weights.reduce(0) { $0 + $1.1 }
        for (kind, weight) in SnareParts.weights {
            let share = Float(counts[kind] ?? 0) / Float(draws)
            #expect(abs(share - weight / total) < 0.03, "\(kind): \(share)")
        }
    }

    /// At Snare Parts 0 every number gives the whole body, and at 0.5 the parts come about
    /// half as often against the whole. Mutation: the lever left out of the weights fails.
    @Test func theLeverScalesThePartsAndZeroIsTheWholeBody() {
        let numbers = (0..<1000).map { (Float($0) + 0.5) / 1000 }
        #expect(numbers.allSatisfy { SnareParts.kind($0, lever: 0) == .whole })
        let parts = SnareParts()
        #expect(parts.part(level: 0.9, lever: 0) == .whole)
        let half = numbers.filter { SnareParts.kind($0, lever: 0.5) != .whole }.count
        let whole = numbers.filter { SnareParts.kind($0, lever: 1) != .whole }.count
        // Parts 0.6 of the weights at 1, 0.3 against 0.4 of the whole at 0.5.
        #expect(abs(Float(whole) / 1000 - 0.6) < 0.01, "\(whole)")
        #expect(abs(Float(half) / 1000 - 0.3 / 0.7) < 0.01, "\(half)")
    }

    /// A part's share follows the passage's level, from the least on a soft passage to the most
    /// on a loud one, and the whole body takes all of it. Mutation: a share that ignores the
    /// level fails.
    @Test func thePartsShareFollowsThePassagesLevel() {
        var parts = SnareParts()
        parts.pinned = .side
        let soft = parts.part(level: 0, lever: 1)
        let middle = parts.part(level: 0.25, lever: 1)
        let loud = parts.part(level: 1, lever: 1)
        #expect(soft == SnareParts.Part(kind: .side, share: SnareParts.shares.lowerBound))
        #expect(loud.share == SnareParts.shares.upperBound)
        #expect(middle.share > soft.share && middle.share < loud.share)
        parts.pinned = .whole
        #expect(parts.part(level: 0.25, lever: 1) == .whole)
    }

    /// The look's number moves only with a change of look, and a new seed starts the stream
    /// over. Mutation: drawing on every `follow` moves it with no change of look.
    @Test func theDrawChangesOnlyWithTheLook() {
        var parts = SnareParts()
        parts.follow(seed: 3, changes: 1)
        let first = parts.drawn
        parts.follow(seed: 3, changes: 1)
        #expect(parts.drawn == first)
        parts.follow(seed: 3, changes: 2)
        let second = parts.drawn
        #expect(second != first)
        var again = SnareParts()
        again.follow(seed: 3, changes: 1)
        again.follow(seed: 3, changes: 2)
        #expect(again.drawn == second)
        again.follow(seed: 4, changes: 3)
        var other = SnareParts()
        other.follow(seed: 4, changes: 1)
        #expect(again.drawn == other.drawn)
    }

    /// On a soft passage the top half of the whole body's numbers light its edges in place of
    /// the throw, at the parts' share; on a loud passage, or at Snare Parts 0, none do, and a
    /// part's numbers never do. Mutations: the highlights taken whatever the level fails the
    /// loud count; taken from the parts' numbers fails the side's.
    @Test func aSoftPassageLightsTheEdgesInPlaceOfTheWholeThrow() {
        let numbers = (0..<1000).map { (Float($0) + 0.5) / 1000 }
        func edges(level: Float, lever: Float) -> [Float] {
            numbers.filter { SnareParts.highlights($0, lever: lever, level: level) }
        }
        let soft = edges(level: 0, lever: 1)
        // The whole is 0.4 of the draws at Snare Parts 1; half of it, the top half, lights.
        #expect(soft.count == 200, "\(soft.count)")
        #expect(soft.allSatisfy { $0 >= 0.2 && $0 < 0.4 })
        #expect(soft.allSatisfy { SnareParts.kind($0, lever: 1) == .whole })
        #expect(edges(level: 1, lever: 1).isEmpty)
        #expect(edges(level: 0, lever: 0).isEmpty)
        let middle = edges(level: 0.25, lever: 1).count
        #expect(middle > 0 && middle < soft.count, "\(middle)")
        var parts = SnareParts()
        parts.pinnedEdges = true
        #expect(
            parts.part(level: 0, lever: 1)
                == SnareParts.Part(kind: .whole, share: SnareParts.shares.lowerBound, edges: true))
        parts.pinnedEdges = false
        parts.pinned = .side
        #expect(!parts.part(level: 0, lever: 1).edges)
    }
}
