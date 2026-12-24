import Testing

@testable import Choreography

@Suite(.largeStack) struct QuickFeelTests {
    /// Hard, busy music counted at half its tempo feels fast; a slow hard track, one counted at
    /// its own tempo and a soft one don't.
    @Test func hardMusicAtHalfItsBeatFeelsFast() {
        #expect(QuickFeel.amount(bpm: 93, hardness: 0.9, onsetRate: 7) > 0.95)
        #expect(QuickFeel.amount(bpm: 72, hardness: 0.9, onsetRate: 7) == 0)
        #expect(QuickFeel.amount(bpm: 128, hardness: 0.9, onsetRate: 7) == 0)
        #expect(QuickFeel.amount(bpm: 93, hardness: 0.4, onsetRate: 7) == 0)
        #expect(QuickFeel.amount(bpm: 93, hardness: 0.9, onsetRate: 2) == 0)
    }

    /// The speed goes up with the music at once and falls over seconds, all the way.
    @Test func theSpeedFallsSlowly() {
        var fall = SpeedFall()
        func after(_ seconds: Float, at drive: Float) -> Float {
            (0..<Int(seconds * 60)).reduce(0) { _, _ in fall.step(drive, dt: 1 / 60) }
        }
        #expect(after(0.1, at: 0.3) == 0.3)
        #expect(after(0.1, at: 1) == 1)
        #expect(after(1, at: 0.3) > 0.75)
        #expect(after(20, at: 0.3) < 0.31)
    }
}
