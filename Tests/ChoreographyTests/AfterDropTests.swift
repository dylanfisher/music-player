import Testing

@testable import Analysis
@testable import Choreography

/// The beats after a drop's burst (ADR 0413): the kick's floor, its forces' lift and its wave's
/// shorter hold, on scripted steps at 60 fps and 120 BPM and on `SongPlanTests`' planned drop.
@Suite(.largeStack) struct AfterDropTests {
    static let dt: Float = 1.0 / 60
    static let beat: Float = 0.5

    static func stepped(_ afterDrop: AfterDrop, beats: Float) -> AfterDrop {
        var stepped = afterDrop
        for _ in 0..<Int((beats * Self.beat / Self.dt).rounded()) {
            stepped.step(dt: Self.dt, beat: Self.beat)
        }
        return stepped
    }

    /// A drop's share holds its size for 8 beats, falls to half at 12 and to none at 16, and
    /// the forces' lift with it from `1 + forceLift`. Fails with the old kick's decay over a
    /// beat, which leaves nothing at 8 beats, or with a share falling from the burst.
    @Test func theDropsShareFallsOverSixteenBeats() {
        var afterDrop = AfterDrop()
        #expect(afterDrop.share == 0 && afterDrop.lift == 1)
        afterDrop.burst(0.9)
        #expect(afterDrop.share == 0.9 && afterDrop.kick == 0.9)
        #expect(abs(afterDrop.lift - (1 + AfterDrop.forceLift * 0.9)) < 1e-6)
        let held = Self.stepped(afterDrop, beats: 8)
        #expect(abs(held.share - 0.9) < 0.01, "\(held.share)")
        let half = Self.stepped(afterDrop, beats: 12)
        #expect(abs(half.share - 0.45) < 0.01, "\(half.share)")
        let done = Self.stepped(afterDrop, beats: 16)
        #expect(done.share == 0 && done.lift == 1)
    }

    /// The kick's wave stays out `waveBeats` after a drop's burst, but a burst of another kind
    /// since, an entrance's or a macro-event's, holds it the whole `CameraCuts.afterBurstBeats`
    /// and leaves the drop's share as it was. Fails if any burst starts the share, or a later
    /// burst keeps the drop's short hold.
    @Test func onlyADropsBurstLetsTheWaveBackEarly() {
        var afterDrop = AfterDrop()
        #expect(afterDrop.waveCalmBeats == CameraCuts.afterBurstBeats)
        afterDrop.burst(nil)
        #expect(afterDrop.share == 0)
        afterDrop.burst(1)
        #expect(afterDrop.waveCalmBeats == AfterDrop.waveBeats)
        afterDrop.burst(nil)
        #expect(afterDrop.waveCalmBeats == CameraCuts.afterBurstBeats && afterDrop.share == 1)
    }

    /// The drum waves' step lifts the kick's wave push, the thump and the kick group's shocks
    /// by the drop's share, and leaves the snare's and the rest alone. Fails if
    /// `stepDrumWaves` doesn't call `liftAfterDrop`.
    @Test func theKicksForcesAreLiftedAfterADrop() {
        func step(_ director: inout Director) -> Direction {
            var direction = Direction(base: TuningValues())
            director.stepDrumWaves(
                &direction, kickFires: false, features: HeardKickTests.features(), beat: Self.beat,
                dt: Self.dt, base: TuningValues())
            return direction
        }
        var director = Director()
        let plain = step(&director)
        director.afterDrop.burst(1)
        let lifted = step(&director)
        for tune in AfterDrop.lifted {
            let base = plain.value(of: tune) ?? 0
            #expect(base > 0)
            #expect(
                abs((lifted.value(of: tune) ?? 0) - base * (1 + AfterDrop.forceLift)) < 1e-5,
                "\(tune)")
        }
        #expect(lifted.value(of: .snareTwist) == plain.value(of: .snareTwist))
        #expect(lifted.value(of: .kickSpeedAllowance) == plain.value(of: .kickSpeedAllowance))
    }

    /// On the planned drop at 80 s the kick holds its floor and its wave is back within the
    /// 8 beats after the burst, from 2 beats on, never before. Fails if the wave keeps the
    /// whole `CameraCuts.afterBurstBeats` after a drop, or the director's kick leaves out the
    /// floor.
    @Test func afterAPlannedDropTheKicksWaveComesBackAfterTwoBeats() throws {
        let run = SongPlanTests.run(
            seconds: 90, map: SongPlanTests.dropMap, source: SongPlanTests.lull)
        let burst = try #require(SongPlanTests.bursts(run).first)
        let beat = SongPlanTests.beat
        let after = run.frames.filter { $0.time > burst && $0.time < burst + 8 * beat }
        let waves = after.filter { $0.direction.kickWave > 0 }.map { ($0.time - burst) / beat }
        #expect(!waves.isEmpty, "no kick wave in the 8 beats after the drop")
        #expect(waves.allSatisfy { $0 >= Double(AfterDrop.waveBeats) }, "\(waves)")
        for frame in after {
            let beats = Float((frame.time - burst) / beat)
            let share = 1 - TrackCharacter.smooth(beats, 0...AfterDrop.beats)
            #expect(frame.direction.kick >= 0.99 * run.director.afterDrop.size * share - 0.01)
        }
    }

    /// A swimmers look, which scales the body's drum answers down (ADR 0433), leaves the kick
    /// at the drop's floor: on 34-caspa-bushido one was drawn on the drop's own change of look
    /// and held the kick at half the floor from 2 beats after the burst. Fails if the swimmers'
    /// scale applies to the floor too.
    @Test func aSwimmersLookKeepsTheDropsFloor() {
        var director = Director()
        director.heardSnare.swimmers.pinned = Swimmers.Draw(share: 0.3, drums: 0.4)
        var direction = Direction(base: TuningValues())
        for _ in 0..<Int(4 / Self.dt) {
            direction.kick = 0.3
            director.stepSwimmers(&direction, base: TuningValues(), dt: Self.dt)
        }
        #expect(abs(direction.kick - 0.3 * 0.4) < 0.01, "\(direction.kick)")
        director.afterDrop.burst(0.9)
        director.afterDrop = Self.stepped(director.afterDrop, beats: 4)
        direction.kick = 0.3
        director.stepSwimmers(&direction, base: TuningValues(), dt: Self.dt)
        #expect(director.afterDrop.kick > 0.7)
        #expect(direction.kick == director.afterDrop.kick, "\(direction.kick)")
        // Past the drop's beats the swimmers' scale is whole again.
        director.afterDrop = Self.stepped(director.afterDrop, beats: 16)
        direction.kick = 0.3
        director.stepSwimmers(&direction, base: TuningValues(), dt: Self.dt)
        #expect(abs(direction.kick - 0.3 * 0.4) < 0.01, "\(direction.kick)")
    }
}
