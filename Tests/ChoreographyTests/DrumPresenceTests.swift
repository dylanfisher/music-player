import Testing

@testable import Analysis
@testable import Choreography

/// Drums heard in a part that reads quiet hit at a size of their own (round 13's most repeated
/// note).
@Suite(.largeStack) struct DrumPresenceTests {
    /// Whole from the first drum, held for a bar with none, then gone in a few beats.
    @Test func theFloorIsWholeFromTheFirstDrum() {
        var presence = DrumPresence()
        let kick = DrumReading(
            kick: 0.5, snare: 0, hat: 0, kickConfidence: 0.4, snareConfidence: 0,
            hatConfidence: 0)
        presence.step(drums: .none, beat: 0.5, dt: 1 / 60)
        #expect(presence.heard == 0)
        presence.step(drums: kick, beat: 0.5, dt: 1 / 60)
        #expect(presence.heard == 1)
        for _ in 0..<115 { presence.step(drums: .none, beat: 0.5, dt: 1 / 60) }
        #expect(presence.heard == 1)
        for _ in 0..<360 { presence.step(drums: .none, beat: 0.5, dt: 1 / 60) }
        #expect(presence.heard < 0.02)
    }

    /// On a planned breakdown with only a kick, its waves are several times those at Drum presence
    /// 0 and the part before, with no drums heard, is as it was. Fails if the floor is set after the wave
    /// is sized.
    @Test func drumsInAQuietPartHitAsDrums() {
        func waves(_ lever: Double, _ span: ClosedRange<Double>) -> Float {
            var base = TuningValues()
            base[.drumPresence] = lever
            base[.loneKick] = 0
            let run = SongPlanTests.run(
                seconds: 67, map: SongPlanTests.dropMap, base: base,
                source: LoneKickTests.breakdownKick)
            let sizes = run.frames
                .filter { span.contains($0.time) && $0.direction.kickWave > 0 }
                .map(\.direction.kickWave)
            return sizes.reduce(0, +) / Float(max(sizes.count, 1))
        }
        let (quiet, before) = (waves(1, 62...66.5), waves(0, 62...66.5))
        #expect(quiet > 0.2 && quiet > 3 * before, "\(quiet) \(before)")
        // Music with no drum heard is as before.
        #expect(waves(1, 30...58) == waves(0, 30...58))
    }
}
