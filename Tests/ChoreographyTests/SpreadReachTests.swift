import Testing

@testable import Choreography

/// Speed Spread's swing to its top (ADR 0464).
@Suite(.largeStack) struct SpreadReachTests {
    /// Over 90 s of hard techno at the panel's defaults the directed Speed Spread reaches near
    /// its top, 1.5, where it was 0.33 to 0.77 in the owner's frames, and spends longer near it
    /// than calm, soft music does at the same swing. The formation is fixed, since a cells look
    /// has a spread of its own (`CellsLook`). Mutation: the reach left out fails.
    @Test func theDirectedSpreadReachesItsTopOnHardMusic() {
        var base = TuningValues()
        base[.formation] = Double(Formation.allCases.firstIndex(of: .sphere)!)
        let run = BodyPaceTests.run(seconds: 90, base: base, source: DirectorTests.hard)
        let spreads = run.directions.map(\.speedSpread)
        #expect(spreads.max()! > 1.4, "\(spreads.min()!) to \(spreads.max()!)")
        let swings = stride(from: Float(0), through: 1, by: 0.01)
        func near(hard: Float) -> Int {
            swings.filter { SpreadReach.reach(swing: $0, hard: hard, body: 0) > 0.8 }.count
        }
        #expect(near(hard: 1) > near(hard: 0))
        #expect(SpreadReach.reach(swing: 1, hard: 0, body: 0) == 1)
    }
}
