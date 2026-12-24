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

    /// A new track's drums hit from its first beats, in a quiet intro its map holds back as a slow
    /// build (ESP 0:14), after another track or first, and with no map while the intensity is
    /// still warming up.
    @Test(arguments: [true, false], [true, false])
    func aNewTracksDrumsHitFromItsFirstBeats(mapped: Bool, after: Bool) {
        let bar = 4 * SongPlanTests.beat
        let map = SongPlanTests.map(
            duration: 60 * bar,
            [
                .init(start: 0, kind: .intro, intensity: 0.05),
                .init(start: 20 * bar, kind: .main, intensity: 0.9, arrivalRank: 1),
            ])
        func intro(_ seconds: Double) -> LiveFeatures {
            var features = LoneKickTests.breakdownKick(
                60
                    + seconds.truncatingRemainder(
                        dividingBy: 16 * SongPlanTests.beat))
            features.level = 0.5
            return features
        }
        var director = Director()
        let base = TuningValues()
        if after {
            director.startTrack(nil, seed: 5)
            for index in 0..<1800 {
                _ = director.step(
                    features: DirectorTests.hard(Double(index) / 60), occupancy: nil, dt: 1 / 60,
                    base: base)
            }
        }
        director.startTrack(nil, seed: 3)
        if mapped { director.useMap(map) }
        var waves: [Float] = []
        for index in 0..<(14 * 60) {
            let seconds = Double(index) / 60
            let direction = director.step(
                features: intro(seconds), occupancy: nil, dt: 1 / 60, base: base,
                position: mapped ? seconds : nil)
            if direction.kickWave > 0, seconds > 1 { waves.append(direction.kickWave) }
        }
        #expect(waves.count >= 8, "\(waves)")
        #expect(waves.allSatisfy { $0 > 0.15 }, "\(waves)")
    }
}
