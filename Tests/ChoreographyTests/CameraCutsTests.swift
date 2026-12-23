import Foundation
import Testing

@testable import Choreography

/// Rhythmic beat-locked jump sequences and fast eased camera tweens (ADR 0256).
@Suite struct CameraCutsTests {
    /// Drives `cuts` through `beats` beats of hard music, returning `(beat, frame)` for each beat.
    private static func runHardBeats(seed: UInt32, beats: Int, rate: Float = 1) -> (
        pattern: CameraCuts.Pattern, totalBeats: Int, frames: [(beat: Int, frame: CameraCuts.Frame)]
    )? {
        var cuts = CameraCuts(seed: seed)
        let dt: Float = 1 / 60
        let framesPerBeat = 30
        var started: (CameraCuts.Pattern, Int)?
        var out: [(Int, CameraCuts.Frame)] = []
        for beat in 0..<beats {
            for frameIndex in 0..<framesPerBeat {
                let isBeat = frameIndex == 0
                let isDownbeat = isBeat && beat % 16 == 0
                let frame = cuts.step(
                    dt: dt,
                    moment: CameraCuts.Moment(
                        beatBegan: isBeat, barLine: isBeat && beat % 4 == 0,
                        downbeat: isDownbeat, sectionStart: isDownbeat, hardness: 0.9, calm: 0.1),
                    rate: rate)
                if started == nil, let seq = cuts.activeSequence {
                    started = (seq.pattern, seq.totalBeats)
                }
                if isBeat { out.append((beat, frame)) }
            }
        }
        guard let started else { return nil }
        return (started.0, started.1, out)
    }

    /// Nudge-and-flip sequences take a small consistent step on beats 1–3 and jump to the
    /// opposite side (~π radians) on beat 4 across a 16-, 32-, or 64-beat run.
    @Test func nudgeAndFlipStepsThreeBeatsAndJumpsOppositeOnBeatFour() throws {
        let match = try #require(
            (1..<64).lazy.compactMap { seed in
                Self.runHardBeats(seed: UInt32(seed), beats: 16)
            }.first { $0.pattern == .nudgeAndFlip })
        #expect(CameraCuts.sequenceLengths.contains(match.totalBeats))
        // Beats 0, 1, 2 are beats 1–3 (small steps); beat 3 is beat 4 (opposite-side jump).
        let frames = match.frames
        #expect(frames[0].frame.cut && frames[1].frame.cut && frames[2].frame.cut)
        #expect(frames[3].frame.cut)
        let step1 = abs(CameraCuts.wrapAngle(frames[1].frame.angle - frames[0].frame.angle))
        let step2 = abs(CameraCuts.wrapAngle(frames[2].frame.angle - frames[1].frame.angle))
        #expect(step1 >= CameraCuts.nudgeAngleRange.lowerBound - 1e-4)
        #expect(step1 <= CameraCuts.nudgeAngleRange.upperBound + 1e-4)
        #expect(abs(step1 - step2) < 1e-4)
        let beat4Jump = abs(CameraCuts.wrapAngle(frames[3].frame.angle - frames[2].frame.angle))
        #expect(abs(beat4Jump - .pi) < 1e-3, "beat 4 jump was \(beat4Jump) rad, expected π")
    }

    /// Every-four-beats sequences cut on beat 0, 4, 8, 12 and hold steady on beats 1–3.
    @Test func everyFourBeatsCutsOnlyOnBarDownbeats() throws {
        let match = try #require(
            (1..<64).lazy.compactMap { seed in
                Self.runHardBeats(seed: UInt32(seed), beats: 16)
            }.first { $0.pattern == .everyFourBeats })
        #expect(CameraCuts.sequenceLengths.contains(match.totalBeats))
        for index in 0..<16 {
            let cut = match.frames[index].frame.cut
            if index % 4 == 0 {
                #expect(cut, "expected cut on bar downbeat \(index)")
            } else {
                #expect(!cut, "unexpected cut on beat \(index)")
            }
        }
    }

    /// A hard track's quiet stretch lets the push between cuts go (ADR 0513): the camera stands
    /// back out in one slow move, and the stretch's end is answered by no quick one.
    @Test func aQuietStretchLetsThePushGoSlowly() {
        func distances(holds: Bool) -> [Float] {
            var cuts = CameraCuts(seed: 3)
            return (0..<(100 * 60)).map { index in
                let quiet = holds && (30 * 60..<70 * 60).contains(index)
                let moment = CameraCuts.Moment(hardness: 0.9, calm: 0.1, hold: quiet ? 1 : 0)
                return cuts.step(dt: 1 / 60, moment: moment, rate: 1).distance
            }
        }
        let (pushed, held) = (distances(holds: false), distances(holds: true))
        #expect(Array(pushed[..<1800]) == Array(held[..<1800]))
        #expect(pushed[4199] < 0.8 && held[4199] > 0.99, "\(pushed[4199]), \(held[4199])")
        let fastest = zip(held, held.dropFirst()).map { abs($1 - $0) * 60 }.max()!
        #expect(fastest < 0.05, "\(fastest) of the distance a second")
    }

    /// In the director the lens rests with it on a hard track's quiet intro, and a calm track's
    /// frames are the same at Form Clarity 0 and 1.
    @Test(.largeStack) func theLensRestsOnAHardTracksQuietIntroAlone() {
        func directions(_ plan: SongPlan, clarity: Double) -> [Direction] {
            var base = TuningValues()
            base[.formClarity] = clarity
            base[.formation] = Double(Formation.allCases.firstIndex(of: .lattice)!)
            return DirectorTests.run(
                seconds: 40, base: base, director: Director(seed: 7), map: plan.map,
                source: { seconds in
                    var heard = DirectorTests.hard(seconds)
                    heard.bands *= 0.35
                    heard.level *= 0.35
                    heard.onsets = SIMD3(0, 0, heard.onsets.z)
                    return heard
                }
            ).map(\.direction)
        }
        let rest = TuningValues().float(.fieldOfView)
        func strays(_ directions: [Direction]) -> Float {
            directions.suffix(600).map { abs($0.fieldOfView - rest) }.max()!
        }
        let (wandering, resting) = (
            strays(directions(PartTraitsTests.hard, clarity: 0)),
            strays(directions(PartTraitsTests.hard, clarity: 1))
        )
        #expect(wandering > 0.05 && resting < 0.02, "\(wandering) and \(resting) rad")
        #expect(
            directions(PartTraitsTests.calm, clarity: 0)
                == directions(PartTraitsTests.calm, clarity: 1))
    }

    /// Non-hard section changes ease smoothly over 0.35–0.75 s without ever setting `cut = true`,
    /// so trails are not cleared.
    @Test func sectionChangeOnNonHardMusicTweensSmoothlyWithoutClearingTrails() {
        var cuts = CameraCuts(seed: 7)
        let dt: Float = 1 / 60
        let first = cuts.step(
            dt: dt,
            moment: CameraCuts.Moment(
                beatBegan: true, downbeat: true, sectionStart: true, hardness: 0.3, calm: 0.3),
            rate: 1)
        #expect(!first.cut)
        #expect(first.angle != 0, "the tween didn't start")
        var frames = [first]
        var tweenFrames = 1
        for _ in 0..<60 {
            let next = cuts.step(
                dt: dt,
                moment: CameraCuts.Moment(hardness: 0.3, calm: 0.3),
                rate: 1)
            #expect(!next.cut)
            if next.angle != frames.last!.angle { tweenFrames += 1 }
            frames.append(next)
        }
        let duration = Float(tweenFrames) * dt
        #expect(
            duration >= CameraCuts.tweenSeconds.lowerBound - dt
                && duration <= CameraCuts.tweenSeconds.upperBound + dt,
            "tween lasted \(duration) s")
        let totalTurn = abs(CameraCuts.wrapAngle(frames.last!.angle - frames.first!.angle))
        #expect(totalTurn > 0.5, "camera moved only \(totalTurn) rad")
        // No single frame snaps: every step is a small fraction of the total turn.
        for (a, b) in zip(frames, frames.dropFirst()) {
            let delta = abs(CameraCuts.wrapAngle(b.angle - a.angle))
            #expect(delta < 0.25, "abrupt jump of \(delta) rad in one frame during tween")
        }
    }

    /// Calm music never triggers rhythmic hard jumps, and burst cooldown blocks jumps.
    @Test func calmAndBurstCooldownNeverJump() {
        var calm = CameraCuts(seed: 5)
        for beat in 0..<64 {
            let frame = calm.step(
                dt: 0.5,
                moment: CameraCuts.Moment(
                    beatBegan: true, downbeat: beat % 16 == 0, sectionStart: beat % 16 == 0,
                    hardness: 0.9, calm: 0.8),
                rate: 1)
            #expect(!frame.cut)
            #expect(calm.activeSequence == nil)
        }
        var cooled = CameraCuts(seed: 5)
        let blocked = cooled.step(
            dt: 1 / 60,
            moment: CameraCuts.Moment(
                beatBegan: true, downbeat: true, sectionStart: true,
                beatsSinceBurst: CameraCuts.afterBurstBeats - 1, hardness: 0.9, calm: 0.1),
            rate: 1)
        #expect(!blocked.cut)
        #expect(cooled.activeSequence == nil)
    }

    /// Identical seeds produce identical sequences; rate 0 resets and stays neutral.
    @Test func cutsAreDeterministicAndRespectRateZero() {
        let a = Self.runHardBeats(seed: 11, beats: 32)
        let b = Self.runHardBeats(seed: 11, beats: 32)
        #expect(a?.pattern == b?.pattern && a?.totalBeats == b?.totalBeats)
        #expect(a?.frames.map(\.frame) == b?.frames.map(\.frame))
        var off = CameraCuts(seed: 11)
        let frame = off.step(
            dt: 1 / 60,
            moment: CameraCuts.Moment(
                beatBegan: true, downbeat: true, sectionStart: true, hardness: 0.9, calm: 0.1),
            rate: 0)
        #expect(frame == CameraCuts.Frame())
    }

    /// The largest change in azimuth or elevation from one frame to the next in `frames`.
    private static func largestStep(_ frames: [CameraCuts.Frame]) -> Float {
        zip(frames, frames.dropFirst()).map { a, b in
            max(abs(CameraCuts.wrapAngle(b.angle - a.angle)), abs(b.elevation - a.elevation))
        }.max() ?? 0
    }

    /// A calm track's section changes turn the camera slowly, never in a fast whip: the calm
    /// gate stretches the tween and shortens its turn (rule 6), and a track that isn't calm
    /// keeps the fast one.
    @Test func calmSectionChangesTurnSlowly() {
        func run(seed: UInt32, calm: Float) -> [CameraCuts.Frame] {
            var cuts = CameraCuts(seed: seed)
            var frames: [CameraCuts.Frame] = []
            for index in 0..<(60 * 60) {
                let start = index % (60 * 15) == 0
                frames.append(
                    cuts.step(
                        dt: 1 / 60,
                        moment: CameraCuts.Moment(
                            beatBegan: start, downbeat: start, sectionStart: start,
                            hardness: 0.3, calm: calm),
                        rate: 1))
            }
            return frames
        }
        for seed in UInt32(1)...8 {
            let calm = run(seed: seed, calm: 0.9)
            #expect(!calm.contains { $0.cut })
            let turned = calm.map { abs($0.angle) }.max()!
            #expect(turned > 0.2, "seed \(seed): the calm camera never turned (\(turned) rad)")
            let step = Self.largestStep(calm)
            #expect(step < 0.01, "seed \(seed): a calm frame turned \(step) rad")
        }
        let restless = (UInt32(1)...8).map { Self.largestStep(run(seed: $0, calm: 0.3)) }.max()!
        #expect(restless > 0.02, "music that isn't calm lost its fast tween: \(restless) rad")
    }

    /// Hard music at 170 BPM, a sequence drawn at every phrase: each rests by the cuts it made,
    /// longer as the track has cut more, so the cuts settle near 45 a minute, not the 64 to 77
    /// they come to with no rest.
    @Test func aSequenceRestsByTheCutsItMade() {
        let dt: Float = 1 / 60
        let beat: Float = 60 / 170
        func cutsAMinute(_ cuts: inout CameraCuts, minutes: Float) -> Float {
            var count = 0
            var beats = 0
            var sinceBeat: Float = 0
            for _ in 0..<Int(minutes * 60 / dt) {
                sinceBeat += dt
                let began = sinceBeat >= beat
                if began {
                    sinceBeat -= beat
                    beats += 1
                }
                let downbeat = began && beats % 16 == 0
                let frame = cuts.step(
                    dt: dt,
                    moment: CameraCuts.Moment(
                        beatBegan: began, barLine: began && beats % 4 == 0, downbeat: downbeat,
                        sectionStart: downbeat, hardness: 0.9, calm: 0.1),
                    rate: 1)
                if frame.cut { count += 1 }
            }
            return Float(count) / minutes
        }
        for seed in UInt32(1)...4 {
            var cuts = CameraCuts(seed: seed)
            let settled = cutsAMinute(&cuts, minutes: 10)
            #expect(settled > 30 && settled < 60, "seed \(seed): \(settled) cuts a minute")
        }
    }

    /// A new track ends a running sequence the way a burst does: the camera eases back to the
    /// front view instead of holding the sequence's elevation and distance.
    @Test func aNewTrackEasesASequenceBack() throws {
        var cuts = CameraCuts(seed: 1)
        var frames: [CameraCuts.Frame] = []
        var beat = 0
        func step(beatBegan: Bool = false, downbeat: Bool = false) {
            frames.append(
                cuts.step(
                    dt: 1 / 60,
                    moment: CameraCuts.Moment(
                        beatBegan: beatBegan, barLine: beatBegan && beat % 4 == 0,
                        downbeat: downbeat, sectionStart: downbeat,
                        hardness: 0.9, calm: 0.1),
                    rate: 1))
        }
        // Hard beats until a sequence has carried the elevation well off the front view.
        while beat < 512, cuts.activeSequence == nil || abs(frames.last!.elevation) < 0.1 {
            for frameIndex in 0..<30 {
                step(beatBegan: frameIndex == 0, downbeat: frameIndex == 0 && beat % 16 == 0)
            }
            beat += 1
        }
        try #require(cuts.activeSequence != nil && abs(frames.last!.elevation) >= 0.1)
        cuts.reseed(2)
        #expect(cuts.activeSequence == nil)
        let held = frames.count
        for _ in 0..<60 { step() }
        let after = Array(frames[(held - 1)...])
        #expect(abs(after.last!.elevation) < 1e-4, "elevation held at \(after.last!.elevation)")
        #expect(Self.largestStep(after) < 0.25, "a frame snapped \(Self.largestStep(after)) rad")
    }

    /// A burst in the middle of a sequence ends it, and the camera eases back without a snap.
    @Test func aBurstEndsASequenceAndEasesBack() throws {
        var cuts = CameraCuts(seed: 3)
        var frames: [CameraCuts.Frame] = []
        var beat = 0
        func step(beatBegan: Bool = false, downbeat: Bool = false, burst: Bool = false) {
            frames.append(
                cuts.step(
                    dt: 1 / 60,
                    moment: CameraCuts.Moment(
                        beatBegan: beatBegan, barLine: beatBegan && beat % 4 == 0,
                        downbeat: downbeat, sectionStart: downbeat,
                        burst: burst, beatsSinceBurst: burst ? 0 : .infinity,
                        hardness: 0.9, calm: 0.1),
                    rate: 1))
        }
        while beat < 512, cuts.activeSequence == nil || abs(frames.last!.elevation) < 0.1 {
            for frameIndex in 0..<30 {
                step(beatBegan: frameIndex == 0, downbeat: frameIndex == 0 && beat % 16 == 0)
            }
            beat += 1
        }
        try #require(cuts.activeSequence != nil && abs(frames.last!.elevation) >= 0.1)
        let held = frames.count
        step(beatBegan: true, burst: true)
        #expect(cuts.activeSequence == nil)
        for _ in 0..<60 { step() }
        let after = Array(frames[(held - 1)...])
        #expect(!after.contains { $0.cut })
        #expect(abs(after.last!.elevation) < 1e-4, "elevation held at \(after.last!.elevation)")
        #expect(Self.largestStep(after) < 0.25, "a frame snapped \(Self.largestStep(after)) rad")
    }

    /// Inside a sequence a jump fires in the frame that contains the beat the clock expects,
    /// a frame before the beat is heard, and the beat heard doesn't fire it again. Mutation:
    /// the sequence steps on `beatBegan`, fails.
    @Test func aSequencesJumpsFireOnTheBeatExpected() {
        var cuts = CameraCuts(seed: 4)
        var cutFrames: [Int] = []
        for beat in 0..<64 {
            for frameIndex in 0..<30 {
                let heard = frameIndex == 0
                let due = frameIndex == 29
                let frame = cuts.step(
                    dt: 1 / 60,
                    moment: CameraCuts.Moment(
                        beatBegan: heard, barLine: heard && beat % 4 == 0,
                        downbeat: heard && beat % 16 == 0, sectionStart: heard && beat % 16 == 0,
                        hardness: 0.9, calm: 0.1, beatDue: due, barDue: due && beat % 4 == 3),
                    rate: 1)
                if frame.cut { cutFrames.append(frameIndex) }
            }
        }
        // A sequence's first jump comes on the downbeat heard; the rest on the beat expected.
        #expect(cutFrames.filter { $0 == 29 }.count > 4, "\(cutFrames)")
        #expect(cutFrames.allSatisfy { $0 == 29 || $0 == 0 })
        #expect(cutFrames.filter { $0 == 0 }.count < cutFrames.count / 2, "\(cutFrames)")
    }

    /// The elevation's speed a frame, through each frame of `frames`.
    private static func elevationSteps(_ frames: [CameraCuts.Frame]) -> [Float] {
        zip(frames, frames.dropFirst()).map { $1.elevation - $0.elevation }
    }

    /// A view change cut in on another starts at the speed the other left (rule 4): a new
    /// track's return to the front view, then at once a section's tween, moves on without a
    /// jolt. Mutation: `startTween` passes `speeds: .zero`, fails.
    @Test func aTweenCarriesTheSpeedOfTheOneItCutsIn() throws {
        var cuts = CameraCuts(seed: 1)
        var frames: [CameraCuts.Frame] = []
        var beat = 0
        func step(began: Bool, downbeat: Bool, rate: Float = 1) {
            frames.append(
                cuts.step(
                    dt: 1 / 60,
                    moment: CameraCuts.Moment(
                        beatBegan: began, barLine: began && beat % 4 == 0, downbeat: downbeat,
                        sectionStart: downbeat, hardness: 0.9, calm: 0.1),
                    rate: rate))
        }
        while beat < 512, cuts.activeSequence == nil || abs(frames.last!.elevation) < 0.3 {
            for frameIndex in 0..<30 {
                step(began: frameIndex == 0, downbeat: frameIndex == 0 && beat % 16 == 0)
            }
            beat += 1
        }
        try #require(abs(frames.last!.elevation) >= 0.3)
        cuts.reseed(2)
        for _ in 0..<8 { step(began: false, downbeat: false) }
        // A section starts that draws no sequence: a gentle tween cuts in on the return.
        step(began: true, downbeat: true, rate: 1e-6)
        try #require(cuts.isTweening)
        let steps = Self.elevationSteps(Array(frames.suffix(4)))
        let (before, after) = (steps[1], steps[2])
        #expect(abs(before) > 0.01, "the return wasn't moving: \(before)")
        #expect(abs(after - before) < 0.25 * abs(before), "\(before) then \(after)")
    }

    /// A view change turns at most the comfort ceiling over its busiest bar, and with the
    /// clock's beat expected it arrives on a beat. Mutations: `startTween` drops the
    /// ceiling's least length, fails the first; it drops `ShotMove.arriving`, the second.
    @Test func aTweenKeepsUnderTheCeilingAndArrivesOnABeat() {
        let dt: Float = 1 / 60
        let (beat, ceiling, timeToBeat): (Float, Float, Float) = (0.5, 0.4, 0.2)
        for seed in UInt32(1)...6 {
            var cuts = CameraCuts(seed: seed)
            var frames: [CameraCuts.Frame] = []
            var moving = 0
            for index in 0..<(60 * 20) {
                let frame = cuts.step(
                    dt: dt,
                    moment: CameraCuts.Moment(
                        beatBegan: index == 0, downbeat: index == 0, sectionStart: index == 0,
                        hardness: 0.3, calm: 0.3, timeToBeat: timeToBeat, beatSeconds: beat,
                        turnCeiling: ceiling),
                    rate: 1)
                if cuts.isTweening { moving = index + 1 }
                frames.append(frame)
            }
            let barFrames = Int(4 * beat / dt)
            let busiest = (0..<(frames.count - barFrames)).map { start in
                let (a, b) = (frames[start], frames[start + barFrames])
                return hypot(CameraCuts.wrapAngle(b.angle - a.angle), b.elevation - a.elevation)
            }.max()!
            #expect(busiest <= ceiling * 4 * beat + 0.02, "seed \(seed): \(busiest) rad a bar")
            let length = Float(moving) * dt
            let off = (length - timeToBeat).truncatingRemainder(dividingBy: beat)
            #expect(
                min(off, beat - off) <= dt + 1e-4, "seed \(seed): arrived \(off) s off a beat")
        }
    }
}
