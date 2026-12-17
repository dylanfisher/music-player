import TestSupport
import Testing

@testable import Analysis
@testable import Choreography

/// The pulse's period (ADR 0429): drawn with each look and only then, on the period's
/// downbeat, slow on most looks and on calm music slower, and the longer the shallower.
@Suite(.largeStack) struct PulsePeriodTests {
    static let fps = 30.0
    /// A run of the director here takes about 2 s alone; this is its ceiling, timed after
    /// `.largeStack`'s gate lets the test in, since a `timeLimit` counts the wait for the gate
    /// too, which reached 300 s in a full run of the target.
    static let ceiling = Duration.seconds(60)

    /// `body`, expected to take no longer than `ceiling`.
    static func timed<T>(_ body: () -> T) -> T {
        var result: T?
        let took = ContinuousClock().measure { result = body() }
        #expect(took < ceiling, "took \(took)")
        return result!
    }

    /// What a run of the director saw at each step.
    struct Step {
        var changes: Int
        var drawn: Int
        var period: Int
        var beats: Int
        var lowOnset: Float?
        var hearing: Bool
    }

    /// The director over `seconds` of `source` from `seed`.
    static func run(_ seconds: Double, seed: UInt32, _ source: (Double) -> LiveFeatures)
        -> [Step]
    {
        timed { steps(seconds, seed: seed, source) }
    }

    private static func steps(
        _ seconds: Double, seed: UInt32, _ source: (Double) -> LiveFeatures
    ) -> [Step] {
        var director = Director()
        director.startTrack(nil, seed: seed)
        let base = TuningValues()
        var shaping = AudioShaping()
        let dt = 1 / fps
        var steps: [Step] = []
        for index in 0..<Int(seconds * fps) {
            let features = shaping.features(
                live: source(Double(index) * dt), mode: .live, smoothingSeconds: 0.3, dt: dt)
            let direction = director.step(
                features: features, occupancy: nil, dt: Float(dt), base: base)
            steps.append(
                Step(
                    changes: director.looks.changes, drawn: director.pulsePeriod.drawn,
                    period: direction.pulsePeriod, beats: director.clock.beats,
                    lowOnset: direction.lowOnset, hearing: director.heardKick.hearing))
        }
        return steps
    }

    /// Hard music whose kick stops for a minute: the music's reading moves within a look, so a
    /// period drawn on every step would change within one.
    static func lulled(_ seconds: Double) -> LiveFeatures {
        DirectorTests.hardWithLull(seconds, lull: 60, low: 0.4)
    }

    /// Over 150 s of hard music with a lull, the drawn period changes only on a step
    /// whose look changed, and the period shown only on a beat that starts both it and the
    /// one before. Mutation: a period drawn on every step, not on a look's change, fails.
    @Test func thePeriodChangesOnlyWithALook() {
        let steps = Self.run(150, seed: 3, Self.lulled)
        var drawnChanges = 0
        for (before, now) in zip(steps, steps.dropFirst()) {
            if now.drawn != before.drawn {
                drawnChanges += 1
                #expect(now.changes != before.changes, "a period drawn mid-look at \(now.beats)")
            }
            if now.period != before.period {
                #expect(now.beats != before.beats, "a period changed mid-beat at \(now.beats)")
                #expect(now.beats % max(now.period, before.period) == 0, "at \(now.beats)")
            }
        }
        #expect(steps.last!.changes >= 4, "\(steps.last!.changes) looks")
        #expect(drawnChanges >= 1)
    }

    /// The director's low pulse on the grid, with no kick heard, rises only on a beat that
    /// starts the pulse's period: on the bar line for a bar, on every other bar line for 2.
    /// Mutation: the grid pulse on every beat whatever the period fails.
    @Test func theGridPulseLandsOnThePeriodsDownbeat() {
        var rises = 0
        var slow = 0
        for seed: UInt32 in [1, 2, 3] {
            let steps = Self.run(64, seed: seed, DirectorTests.pattern)
            for (before, now) in zip(steps, steps.dropFirst()) where !now.hearing {
                // From the clock's lock on: the pulse the director gives, not the analysis's.
                guard let was = before.lowOnset, let onset = now.lowOnset, onset > was + 0.05
                else { continue }
                rises += 1
                if now.period > 1 { slow += 1 }
                #expect(now.beats % now.period == 0, "a pulse at \(now.beats), \(now.period)")
            }
        }
        #expect(slow >= 10, "\(slow) pulses over a period longer than a beat of \(rises)")
    }

    /// The breath's phase is the clock's count over the period: 0 at a beat that starts it,
    /// so a swell over a bar or 4 starts on a bar line, and rising through it. Mutation: the
    /// phase counted over the fold, not the period, fails.
    @Test func theBreathStartsOnThePeriodsDownbeat() {
        for period in [4, 16] {
            var clock = BeatClock()
            let grid: Float = 0.5
            var last: Float = -1
            for frame in 0..<Int(20 / 0.01) {
                let beat = Double(Float(frame) * 0.01 / grid)
                _ = clock.follow(beat: beat, beatSeconds: grid, dt: 0.01)
                let breath = Director.breath(1, clock, period: period)
                let expected = (Float(clock.beats % period) + clock.phase) / Float(period)
                #expect(abs(breath.y - expected) < 1e-6)
                if clock.beats % period == 0, clock.phase < 0.02 {
                    #expect(breath.y < 0.01, "\(breath.y) on beat \(clock.beats)")
                } else if breath.y < last {
                    Issue.record("the phase fell to \(breath.y) mid-period, beat \(clock.beats)")
                }
                last = breath.y
            }
        }
    }

    /// Over seeds, calm music draws a beat on few looks and a bar or longer on most, and hard
    /// music played hard draws a beat on more: each look's draw over 300 seeds, with the music
    /// as the director reads generated calm and hard music at 30, 60 and 90 s. Mutation: the
    /// music not read (the middle weights for all) fails.
    @Test func calmMusicRarelyPulsesEveryBeat() {
        func draws(_ source: (Double) -> LiveFeatures) -> [Int] {
            var director = Director()
            var shaping = AudioShaping()
            var periods: [Int] = []
            let dt = 1 / Self.fps
            for index in 1...Int(90 * Self.fps) {
                let features = shaping.features(
                    live: source(Double(index) * dt), mode: .live, smoothingSeconds: 0.3, dt: dt)
                _ = director.step(
                    features: features, occupancy: nil, dt: Float(dt), base: TuningValues())
                guard index % Int(30 * Self.fps) == 0 else { continue }
                for seed in UInt32(1)...300 {
                    periods.append(
                        PulsePeriod.draw(
                            PulsePeriod.Moment(
                                changes: index, seed: seed, calm: director.shown.calm,
                                hardness: director.shown.hardness, drive: director.drive,
                                lever: 1, locked: true, beats: 0)))
                }
            }
            return periods
        }
        func share(_ periods: [Int], _ test: (Int) -> Bool) -> Float {
            Float(periods.filter(test).count) / Float(periods.count)
        }
        let calm = Self.timed { draws(DirectorTests.ambient) }
        let hard = Self.timed { draws(DirectorTests.hard) }
        let calmBeat = share(calm) { $0 == 1 }
        let hardBeat = share(hard) { $0 == 1 }
        #expect(calmBeat <= 0.1, "calm: a beat on \(calmBeat)")
        #expect(
            share(calm) { $0 >= 4 } >= 0.75, "calm: a bar or longer on \(share(calm) { $0 >= 4 })")
        #expect(
            share(calm) { $0 >= 16 } >= 0.3, "calm: 4 bars or longer on \(share(calm) { $0 >= 16 })"
        )
        #expect(hardBeat >= calmBeat + 0.1, "hard: a beat on \(hardBeat), calm \(calmBeat)")
        #expect(
            share(hard) { $0 >= 4 } >= 0.4, "hard: a bar or longer on \(share(hard) { $0 >= 4 })")
    }

    /// The longer the period, the shallower each pulse and the less light its grid pulse
    /// gives a beat (depth × fade over the period); at a beat every kick pumps, and a period
    /// at the fold is as deep as a beat. The breath's swell is measured in `FlockEventsTests`
    /// (`theLongerThePeriodTheGentlerTheBreath`). Mutation: the depth not falling with the
    /// period (`depthPower` 0) fails.
    @Test func theLongerThePeriodTheShallowerThePulse() {
        #expect(PulsePeriod.depth(1) == 1)
        for (shorter, longer) in zip(PulsePeriod.beats, PulsePeriod.beats.dropFirst()) {
            #expect(PulsePeriod.depth(longer) < PulsePeriod.depth(shorter))
            let light = { (p: Int) in PulsePeriod.depth(p) * PulsePeriod.fade(p) / Float(p) }
            #expect(light(longer) < light(shorter), "the pump's light a beat rose at \(longer)")
        }
        // The fold is the floor: a period at it is as deep as a beat.
        #expect(PulsePeriod.depth(2, floor: 2) == 1)
        var kicks = PulsePeriod()
        kicks.step(
            PulsePeriod.Moment(
                changes: 0, seed: 1, calm: 1, hardness: 0, drive: 0, lever: 0, locked: true,
                beats: 0))
        kicks.heardKick(beats: 1, phase: 0.2)
        #expect(kicks.pumpGate == 1, "a beat's period pumps every kick")
    }

    /// A kick heard off the period's downbeat pumps no light; one within half a beat of it, as
    /// deep as the period. Mutation: the gate left whole off the downbeat fails.
    @Test func aKickOffThePeriodPumpsNoLight() {
        var kicks = PulsePeriod()
        kicks.step(
            PulsePeriod.Moment(
                changes: 0, seed: 1, calm: 1, hardness: 0, drive: 0, lever: 4, locked: false,
                beats: 0))
        let period = kicks.period
        #expect(period >= 4, "\(period)")
        kicks.heardKick(beats: 2, phase: 0)
        #expect(kicks.pumpGate == 0)
        kicks.heardKick(beats: period - 1, phase: 0.7)
        #expect(kicks.pumpGate == PulsePeriod.depth(period))
        kicks.heardKick(beats: 2 * period, phase: 0.1)
        #expect(kicks.pumpGate == PulsePeriod.depth(period))
    }

    /// Pulse Period scales the draw to the nearest of the periods, and at 0 holds a beat.
    @Test func theLeverScalesThePeriod() {
        #expect(PulsePeriod.scaled(8, lever: 0) == 1)
        #expect(PulsePeriod.scaled(8, lever: 1) == 8)
        #expect(PulsePeriod.scaled(8, lever: 0.5) == 4)
        #expect(PulsePeriod.scaled(8, lever: 4) == 32)
        #expect(PulsePeriod.scaled(2, lever: 0.25) == 1)
    }

    /// A breath of one beat on calm music on a grid, at Pulse Period 0: with Breath on the
    /// Beat whole its phase passes the renderer's top (half) a fifth into the beat and its
    /// depth is cut to two fifths; at 0 its phase is the clock's and its depth whole, as
    /// before. Fails if `stepBreath` doesn't pass the lever to `breath`.
    @Test func aBreathOfABeatFollowsBreathOnTheBeat() {
        func run(_ lever: Double) -> SongPlanTests.Run {
            var base = TuningValues()
            base[.pulsePeriod] = 0
            base[.breathOnBeat] = lever
            // `SongPlanTests.theBreathStandsDownWhereThereIsNoMusic`'s map, whose quiet part
            // gives the intensity its range.
            let map = SongPlanTests.map(
                duration: 90,
                [
                    SongPlanTests.Part(start: 0, kind: .main, intensity: 0.6),
                    SongPlanTests.Part(start: 40, kind: .breakdown, intensity: 0),
                    SongPlanTests.Part(start: 70, kind: .main, intensity: 0.6),
                ], calm: 0.8)
            return SongPlanTests.run(
                seconds: 38, map: map, base: base, source: SongPlanTests.calmWithBreakdown)
        }
        let whole = run(1)
        let old = run(0)
        var checked = 0
        for index in Int(20 * SongPlanTests.fps)..<whole.frames.count {
            let phase = whole.phase[index]
            let (on, off) = (
                whole.frames[index].direction.breath, old.frames[index].direction.breath
            )
            guard on.x > 0.9, off.x > 0.9, old.phase[index] == phase else { continue }
            checked += 1
            #expect(abs(off.y - phase) < 1e-6 && abs(off.w - 1) < 1e-6, "\(off) at \(phase)")
            let warped =
                phase < Director.beatRise
                ? 0.5 * phase / Director.beatRise
                : 0.5 + 0.5 * (phase - Director.beatRise) / (1 - Director.beatRise)
            #expect(abs(on.y - warped) < 1e-5, "\(on) at \(phase)")
            #expect(abs(on.w - Director.beatRise / Director.breathSwell) < 1e-6)
        }
        #expect(checked > 300, "\(checked) frames breathing")
    }
}
