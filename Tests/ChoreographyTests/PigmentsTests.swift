import Testing

@testable import Analysis
@testable import Choreography

/// When and how the particles hand color on (ADR 0588).
@Suite struct PigmentsTests {
    /// Sixty seconds of a part, with a hit each half second or none: the last frame and the seconds
    /// and kinds of what gave a pigment.
    private static func play(
        lever: Float = 1, part: Int = 0, calm: Float = 0, hit: Float = 1
    ) -> (last: Pigments.Frame, gives: [(at: Int, by: Pigments.Give)]) {
        var pigments = Pigments()
        var last = Pigments.Frame.none
        var gives: [(at: Int, by: Pigments.Give)] = []
        for frame in 0..<3600 {
            last = pigments.step(
                Pigments.Moment(
                    lever: lever, seed: 7, part: part, calm: calm,
                    hit: frame % 30 == 0 ? hit : 0), dt: 1.0 / 60)
            if let by = last.give { gives.append((frame, by)) }
        }
        return (last, gives)
    }

    /// Hits give new pigments no closer than the part's gap, orbs do with none, calm music's come
    /// slower and spread slower, and at 0 there are none.
    @Test func hitsAndOrbsGivePigmentsAndCalmIsSlower() throws {
        let part = try #require(
            (0..<20).first {
                Pigments.Draw(part: $0, seed: 7).hits && Pigments.Draw(part: $0, seed: 7).shows
            })
        let hard = Self.play(part: part)
        #expect(hard.gives.count > 10 && hard.gives.allSatisfy { $0.by == .flash })
        #expect(hard.last.amount > 0.99)
        let least = Int(Pigments.gaps.lowerBound * 60) - 1
        #expect(zip(hard.gives, hard.gives.dropFirst()).allSatisfy { $1.at - $0.at >= least })
        let alone = Self.play(part: part, hit: 0)
        #expect(alone.gives.count >= 5 && alone.gives.allSatisfy { $0.by == .orb })
        let calm = Self.play(part: part, calm: 1)
        #expect(calm.gives.count < hard.gives.count)
        #expect(calm.last.rate < 0.5 * hard.last.rate && calm.last.ease > hard.last.ease)
        #expect(Self.play(lever: 0).last == .none && Self.play(lever: 0).gives.isEmpty)
    }

    /// A burst nearly stops the spreading for a while, and the parts of a track differ, a few with
    /// no pigments.
    @Test func aBurstScattersAndPartsDiffer() {
        var pigments = Pigments()
        var moment = Pigments.Moment(lever: 1, seed: 7, calm: 0)
        let before = pigments.step(moment, dt: 1.0 / 60).rate
        moment.burst = 1
        #expect(pigments.step(moment, dt: 1.0 / 60).rate < 0.2 * before)
        moment.burst = 0
        var after: Float = 0
        for _ in 0..<240 { after = pigments.step(moment, dt: 1.0 / 60).rate }
        #expect(after == before)
        let draws = (0..<200).map { Pigments.Draw(part: $0, seed: 7) }
        #expect((15...50).contains(draws.filter { !$0.shows }.count))
        #expect(Set(draws.map(\.rate)).count > 150)
    }
}
