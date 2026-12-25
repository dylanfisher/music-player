import Testing

/// The count of missed refreshes `TurnsPerfTests` prints.
@Suite struct MissedRefreshTests {
    /// A display that is asleep reports no frame at all, which counted as none missed.
    @Test func aFrameNeverShownIsMissed() {
        let shown = (0..<10).map { 5 + Double($0) / 120 }
        #expect(TurnsPerfTests.missed(shown, of: 10) == 0)
        #expect(
            TurnsPerfTests.missed(
                shown.enumerated().filter { $0.offset != 4 }.map(\.element), of: 9) == 1)
        #expect(TurnsPerfTests.missed([], of: 10) == 10)
        #expect(TurnsPerfTests.missed(shown + [0], of: 11) == 1)
    }
}
