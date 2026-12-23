import Foundation
import Testing

@testable import Choreography

/// The beat clock (ADR 0246), fed low onsets the way the analysis gives them: 1 at the frame
/// of an onset, decaying after it.
@Suite struct BeatClockTests {
    static let fps: Float = 120

    /// A seeded jitter of up to `most` seconds either way, the same every run.
    static func jitter(_ index: Int, most: Float) -> Float {
        var x = UInt32(truncatingIfNeeded: index &+ 1) &* 0x9E37_79B9
        x ^= x >> 15
        x &*= 0x85EB_CA6B
        x ^= x >> 13
        return (Float(x) / 4_294_967_296 * 2 - 1) * most
    }

    /// Runs `clock` over `onsets`, times in seconds, until `seconds`, and gives the times at
    /// which beats began.
    static func run(
        _ clock: inout BeatClock, onsets: [Float], until seconds: Float,
        from start: Float = 0, isTapped: Bool = true
    ) -> [Float] {
        var began: [Float] = []
        var next = onsets.firstIndex { $0 >= start } ?? onsets.count
        var pulse: Float = 0
        var frame = Int((start * fps).rounded())
        while Float(frame) / fps < seconds {
            let time = Float(frame) / fps
            pulse *= exp(-1 / (fps * 0.15))
            while next < onsets.count && onsets[next] <= time {
                pulse = 1
                next += 1
            }
            if clock.advance(lowOnset: pulse, isTapped: isTapped, dt: 1 / fps) {
                began.append(time)
            }
            frame += 1
        }
        return began
    }

    /// Onsets at `bpm` for `beats` beats from `start`, jittered by up to 8 ms, with the
    /// beats in `missing` left out.
    static func kicks(bpm: Float, beats: Int, from start: Float = 0, missing: Set<Int> = [])
        -> [Float]
    {
        (0..<beats).filter { !missing.contains($0) }.map {
            start + Float($0) * 60 / bpm + jitter($0, most: 0.008)
        }
    }

    @Test(arguments: [75, 85, 100, 120, 128, 140, 174] as [Float])
    func itFindsTheTempoThroughJitterAndAMissedBeat(_ bpm: Float) {
        var clock = BeatClock()
        let beat = 60 / bpm
        let onsets = Self.kicks(bpm: bpm, beats: 40, missing: [6, 23])
        let began = Self.run(&clock, onsets: onsets, until: 40 * beat)
        #expect(clock.isLocked)
        #expect(abs(clock.bpm - bpm) < bpm * 0.01, "found \(clock.bpm) for \(bpm)")
        // Over the last 16 beats, one began within a tenth of a beat of each kick, the missed
        // one included, and no others.
        let late = began.filter { $0 > 24 * beat - beat / 2 }
        #expect(late.count == 16, "\(late.count) beats began in the last 16")
        for index in 24..<40 {
            let kick = Float(index) * beat
            #expect(late.contains { abs($0 - kick) < beat / 10 }, "no beat at kick \(index)")
        }
    }

    /// Dense onsets, 20 a second, are voted on at most every `voteSeconds`, and the tempo
    /// under them still locks.
    @Test func denseOnsetsAreVotedOnAtMostEveryVoteSeconds() {
        var clock = BeatClock()
        let beat: Float = 60 / 128
        let onsets = Self.kicks(bpm: 128, beats: 40).flatMap { kick in
            (0..<10).map { kick + Float($0) * beat / 10 }
        }.filter { $0 < 40 * beat }
        _ = Self.run(&clock, onsets: onsets.sorted(), until: 40 * beat)
        #expect(
            Float(clock.votesTaken) <= 40 * beat / BeatClock.voteSeconds + 1, "\(clock.votesTaken)")
    }

    @Test func itKeepsCountingThroughABreakdown() {
        var clock = BeatClock()
        let bpm: Float = 128
        let beat = 60 / bpm
        let onsets =
            Self.kicks(bpm: bpm, beats: 16)
            + Self.kicks(bpm: bpm, beats: 16, from: 48 * beat)
        let began = Self.run(&clock, onsets: onsets, until: 64 * beat - beat / 2)
        #expect(clock.isLocked)
        #expect(abs(clock.bpm - bpm) < bpm * 0.01, "\(clock.bpm)")
        // The breakdown's 32 beats counted with no kick, and the drop landed on a beat.
        let breakdown = began.filter { $0 > 16 * beat - beat / 2 && $0 < 48 * beat - beat / 2 }
        #expect(breakdown.count == 32, "\(breakdown.count) beats in the breakdown")
        #expect(began.contains { abs($0 - 48 * beat) < beat / 10 })
    }

    /// A passage with no kick past a whole section lets the lock go.
    @Test func aLongPassageWithNoKickUnlocks() {
        var clock = BeatClock()
        let beat: Float = 60 / 128
        _ = Self.run(&clock, onsets: Self.kicks(bpm: 128, beats: 16), until: 60 * beat)
        #expect(clock.isLocked)
        _ = Self.run(&clock, onsets: [], until: 90 * beat, from: 60 * beat)
        #expect(!clock.isLocked)
    }

    @Test func withNoSteadyTempoEachOnsetIsABeat() {
        var clock = BeatClock()
        var onsets: [Float] = []
        var time: Float = 0.2
        for index in 0..<40 {
            onsets.append(time)
            // Between 0.35 and 1.25 s apart.
            time += 0.8 + Self.jitter(index * 7 + 3, most: 0.45)
        }
        let began = Self.run(&clock, onsets: onsets, until: time)
        let onBeat = onsets.filter { onset in began.contains { abs($0 - onset) < 0.01 } }
        #expect(
            onBeat.count >= 30,
            "\(onBeat.count) of \(onsets.count) onsets began beats, locked \(clock.isLocked)")
    }

    @Test func withNothingTappedItRunsAt120() {
        var clock = BeatClock()
        let began = Self.run(&clock, onsets: [], until: 10, isTapped: false)
        #expect(!clock.isLocked)
        #expect(clock.bpm == 120)
        #expect(began.count == 20 || began.count == 19, "\(began.count)")
    }

    @Test func aDropMovesTheCountToAPhrase() {
        var clock = BeatClock()
        _ = Self.run(&clock, onsets: [], until: 2.6, isTapped: false)
        #expect(clock.beats == 5)
        // Just after a beat began, the beat now becomes the downbeat.
        let becameDownbeat = clock.align(to: 16)
        #expect(becameDownbeat)
        #expect(clock.beats == 16)
        var later = clock
        _ = Self.run(&later, onsets: [], until: 3.4, from: 2.6, isTapped: false)
        // Just before one begins, the one to come does.
        let laterBecameDownbeat = later.align(to: 16)
        #expect(!laterBecameDownbeat)
        #expect(later.beats == 31)
    }

    /// A pulse still decaying when the first tapped step comes isn't a new onset.
    @Test func theFirstTappedStepIsNoOnset() {
        var clock = BeatClock()
        // Free-running at 120, 0.4 s into a beat: an onset here would count as a beat.
        _ = Self.run(&clock, onsets: [], until: 0.9, isTapped: false)
        let beats = clock.beats
        let began = clock.advance(lowOnset: 0.9, isTapped: true, dt: 1 / Self.fps)
        #expect(!began)
        #expect(clock.beats == beats)
    }

    /// A retrigger a few hundredths of a second after each kick is the same hit: the beats
    /// begin on the kicks, as with no retrigger.
    @Test func aRetriggerAfterEachKickIsTheSameHit() {
        var clock = BeatClock()
        let kicks = Self.kicks(bpm: 120, beats: 40)
        let began = Self.run(
            &clock, onsets: (kicks + kicks.map { $0 + 0.06 }).sorted(), until: 20)
        #expect(clock.isLocked)
        let late = began.filter { $0 > 10 }
        #expect(late.count == 20, "\(late.count)")
        for index in 20..<40 {
            let kick = Float(index) * 0.5
            #expect(late.contains { abs($0 - kick) < 0.05 }, "no beat at kick \(index)")
        }
    }

    /// Onsets 0.18 to 0.3 s apart, which agree on no tempo, still give beats, as many as the
    /// onsets allow at the shortest beat.
    @Test func quickOnsetsStillCountBeats() {
        var clock = BeatClock()
        var onsets: [Float] = []
        var time: Float = 0.2
        for index in 0..<80 {
            onsets.append(time)
            time += 0.24 + Self.jitter(index * 5 + 1, most: 0.06)
        }
        let began = Self.run(&clock, onsets: onsets, until: time)
        #expect(began.count >= 20, "\(began.count) beats in \(time) s, locked \(clock.isLocked)")
        #expect(clock.beats >= 20)
    }

    /// Locked on the kicks, onsets on eighths or sixteenths between them fit the grid: it
    /// stays locked, and a beat begins on each kick's time.
    @Test(arguments: [2, 4])
    func onsetsOnPartsOfABeatKeepTheLock(_ perBeat: Int) {
        var clock = BeatClock()
        let beat: Float = 0.5
        let kicks = Self.kicks(bpm: 120, beats: 16)
        let parts = (16 * perBeat..<48 * perBeat).map {
            Float($0) * beat / Float(perBeat) + Self.jitter($0 + 100, most: 0.008)
        }
        let began = Self.run(&clock, onsets: kicks + parts, until: 48 * beat - beat / 2)
        #expect(clock.isLocked)
        #expect(abs(clock.bpm - 120) < 1.2, "\(clock.bpm)")
        let late = began.filter { $0 > 20 * beat }
        // One beat each half second, on the grid.
        #expect(late.count == 27 || late.count == 28, "\(late.count)")
        for (before, after) in zip(late, late.dropFirst()) {
            #expect(abs(after - before - beat) < 0.02, "\(before) to \(after)")
        }
    }

    /// A real hard techno kick, as the analysis hears it (ADR 0248): a third of the kicks
    /// missed, the rest up to 30 ms off the grid, and a rolling bass on the offbeats and
    /// sixteenths between them, as many onsets again, so few intervals in a row agree. The
    /// onsets' pairs still lock it within a few seconds, at the tempo, and it stays locked.
    @Test func aRealKickUnderARollingBassLocksAndStays() {
        var clock = BeatClock()
        let bpm: Float = 127
        let beat = 60 / bpm
        var onsets: [Float] = []
        for index in 0..<200 {
            let start = Float(index) * beat
            if Self.jitter(index * 3, most: 1) > -0.33 {
                onsets.append(start + Self.jitter(index * 3 + 1, most: 0.03))
            }
            let part: Float = Self.jitter(index * 3 + 2, most: 1) > 0 ? 0.5 : 0.75
            onsets.append(start + part * beat + Self.jitter(index * 3 + 5, most: 0.03))
        }
        var lockedAt: Float?
        var lockedFrames = 0
        var frames = 0
        var time: Float = 0
        while time < 200 * beat {
            let next = min(time + 1, 200 * beat)
            _ = Self.run(&clock, onsets: onsets, until: next, from: time)
            time = next
            if clock.isLocked && lockedAt == nil { lockedAt = time }
            if lockedAt != nil {
                frames += 1
                if clock.isLocked { lockedFrames += 1 }
            }
        }
        #expect((lockedAt ?? .infinity) <= 8, "locked at \(String(describing: lockedAt))")
        #expect(Float(lockedFrames) >= 0.9 * Float(frames), "\(lockedFrames) of \(frames)")
        #expect(abs(clock.bpm - bpm) < 1, "\(clock.bpm)")
    }

    /// A slow pulse with two hits in five missing, so four intervals in a row rarely agree and six
    /// seconds never hold the ten onsets of the full vote, locks from the sparse vote, at a
    /// confidence that says so and that the onsets after it make whole. Without that vote these
    /// lock at 15 to 20 s, and 70 BPM not in a minute; with it at 11 to 18 s.
    @Test(
        arguments: [(60, 15.5), (64, 14.5), (70, 18.5), (76, 12.5), (80, 11.8)]
            as [(Float, Float)])
    func aSparsePulseLocksOnLessEvidenceOverLonger(_ bpm: Float, by seconds: Float) {
        var clock = BeatClock()
        let missed: Set<Int> = [2, 3, 6, 7, 10, 13, 14, 17]
        let onsets = (0..<60).filter { !missed.contains($0 % 20) }.map {
            0.2 + Float($0) * 60 / bpm + Self.jitter($0, most: 0.02)
        }
        _ = Self.run(&clock, onsets: onsets, until: seconds)
        #expect(clock.isLocked)
        #expect(clock.confidence >= BeatClock.sparseConfidence && clock.confidence < 1)
        // 60 and 64 BPM are under the clock's range, so it counts their halves.
        let beats = bpm < 70 ? 2 * bpm : bpm
        #expect(abs(clock.bpm - beats) < 0.02 * beats, "\(clock.bpm)")
        _ = Self.run(&clock, onsets: onsets, until: 45, from: seconds)
        #expect(clock.isLocked && clock.confidence == 1, "\(clock.confidence)")
    }

    /// Onsets at random, about one a second over a minute, never lock it on the sparse vote, over
    /// 40 seeds, nor do half an hour of the director's ambient music's, which fall on tenths of a
    /// second, so a beat explains some of them; and a four-on-the-floor locks as it did, on its
    /// fifth kick and whole.
    @Test func randomOnsetsAndADenseBeatNeverTakeTheSparseVote() {
        for seed in 0..<40 {
            var clock = BeatClock()
            var time: Float = 0.2
            for index in 0..<60 {
                let next = time + 1 + Self.jitter(seed * 61 + index * 7 + 3, most: 0.7)
                _ = Self.run(&clock, onsets: [time], until: next, from: time)
                #expect(clock.confidence == (clock.isLocked ? 1 : 0), "seed \(seed) at \(time)")
                time = next
            }
        }
        var ambient = BeatClock()
        var sparse: [Int] = []
        for frame in 0..<(1800 * 60) {
            let low = DirectorTests.ambient(Double(frame) / 60).onsets.x
            _ = ambient.advance(lowOnset: low, isTapped: true, dt: 1 / 60)
            if ambient.isLocked, ambient.confidence < 1 { sparse.append(frame / 60) }
        }
        #expect(sparse.isEmpty, "ambient at \(Set(sparse).sorted()) s")
        var clock = BeatClock()
        let kicks = Self.kicks(bpm: 120, beats: 5)
        _ = Self.run(&clock, onsets: kicks, until: 1.98)
        #expect(!clock.isLocked)
        _ = Self.run(&clock, onsets: kicks, until: 2.02, from: 1.98)
        #expect(clock.isLocked && clock.confidence == 1)
    }

    /// Four intervals that agree on a tempo near the one it has move the tempo and nothing
    /// else: no beat is dropped or doubled.
    @Test func aRelockNearTheTempoKeepsTheCount() {
        var clock = BeatClock()
        let kicks = Self.kicks(bpm: 120, beats: 16)
        // Intervals of 0.225 s are not on the grid, and fold to 0.45 s, 133 BPM.
        let after = (0..<16).map { 8 + Float($0) * 0.225 }
        let began = Self.run(&clock, onsets: kicks + after, until: 11)
        let late = zip(began, began.dropFirst()).filter { $0.0 > 7 }.map { $1 - $0 }
        #expect(late.allSatisfy { $0 > 0.4 && $0 < 0.6 }, "\(late)")
    }

    /// The tempo it follows stays within 70 to 180 BPM.
    @Test func theLockedTempoStaysInRange() {
        var clock = BeatClock()
        _ = Self.run(&clock, onsets: Self.kicks(bpm: 175, beats: 16), until: 16 * 60 / 175)
        #expect(clock.isLocked)
        let start = 16 * 60 / Float(175)
        let faster = Self.kicks(bpm: 195, beats: 60, from: start)
        _ = Self.run(&clock, onsets: faster, until: start + 60 * 60 / 195, from: start)
        #expect(clock.bpm <= 180.001, "\(clock.bpm)")
    }

    /// Running on its own, an onset a little after a beat began doesn't count that beat again.
    @Test func anOnsetAfterAFreeRunBeatCountsNoSecondBeat() {
        var clock = BeatClock()
        // Beats at 0.5 s steps; this one began at 2.5.
        _ = Self.run(&clock, onsets: [], until: 2.84)
        let beats = clock.beats
        _ = Self.run(&clock, onsets: [2.85], until: 2.9, from: 2.84)
        #expect(clock.beats == beats)
    }

    /// Two onsets with no time between them don't hang it.
    @Test func twoOnsetsAtTheSameTimeAreNoTempo() {
        var clock = BeatClock()
        _ = clock.advance(lowOnset: 0, isTapped: true, dt: 1)
        _ = clock.advance(lowOnset: 1, isTapped: true, dt: 1)
        _ = clock.advance(lowOnset: 0, isTapped: true, dt: 1e-30)
        _ = clock.advance(lowOnset: 1, isTapped: true, dt: 1e-30)
        #expect(clock.beatSeconds > 0)
    }

    /// The vote on a fixed history of onsets (ADR 0251): the beat length chosen and the share of
    /// the pairs it explains, pinned, so a change to how the votes are worked out shows.
    @Test func theVoteOnAFixedHistoryIsPinned() throws {
        var clock = BeatClock()
        let onsets = Self.kicks(bpm: 128, beats: 24, missing: [5, 11])
        _ = Self.run(&clock, onsets: onsets, until: 12)
        let vote = try #require(clock.votes())
        // 128 BPM is 0.46875 s; the jitter and the grid of lengths tried put it a hair off.
        #expect(abs(vote.seconds - 0.468_110) < 1e-4, "\(vote.seconds)")
        #expect(abs(vote.share - 0.772_41) < 1e-3, "\(vote.share)")
    }

    /// What a clock showed each frame while following a grid: its phase and beat length, and
    /// whether a beat began.
    struct Followed {
        var phase: [Float] = []
        var seconds: [Float] = []
        var began: [Float] = []
    }

    /// Follows a grid of `grid` seconds a beat whose count is `start` at `from`, frame by frame
    /// until `until`.
    static func follow(
        _ clock: inout BeatClock, grid: Float, start: Double, from: Float, until: Float
    ) -> Followed {
        var followed = Followed()
        var frame = Int((from * fps).rounded())
        while Float(frame) / fps < until {
            let time = Float(frame) / fps
            let beat = start + Double((time - from) / grid)
            if clock.follow(beat: beat, beatSeconds: grid, dt: 1 / fps) {
                followed.began.append(time)
            }
            followed.phase.append(clock.phase)
            followed.seconds.append(clock.beatSeconds)
            frame += 1
        }
        return followed
    }

    /// The most a frame's phase moved past what the beat length before it explains, wrapped,
    /// and the most the beat length moved in a frame, from `phase` and `seconds` before.
    static func steps(_ followed: Followed, phase: Float, seconds: Float) -> (
        phase: Float, seconds: Float
    ) {
        var (lastPhase, lastSeconds) = (phase, seconds)
        var most: (phase: Float, seconds: Float) = (0, 0)
        for (phase, seconds) in zip(followed.phase, followed.seconds) {
            var moved = phase - lastPhase
            moved -= moved.rounded()
            most.phase = max(most.phase, abs(moved - 1 / (fps * lastSeconds)))
            most.seconds = max(most.seconds, abs(seconds - lastSeconds))
            (lastPhase, lastSeconds) = (phase, seconds)
        }
        return most
    }

    /// A grid taken after the clock counted beats of its own, or after another grid, is
    /// handed over (ADR 0299): the phase moves less than a hundredth of a beat a frame past
    /// its beat, the beat length eases, no beat begins twice, and after a bar and a bit the
    /// clock is the grid's. Fails if `follow` takes the grid at once whatever came before
    /// (`handOver` never called): the phase jumps 0.4 of a beat and the tempo 7 ms.
    @Test(arguments: [true, false])
    func aGridTakenOverIsEasedIn(fromLive: Bool) {
        var clock = BeatClock()
        let grid: Float = 60 / 126
        if fromLive {
            _ = Self.run(&clock, onsets: Self.kicks(bpm: 128, beats: 14), until: 6)
            #expect(clock.isLocked)
        } else {
            _ = Self.follow(&clock, grid: 60 / 128, start: 0, from: 0, until: 6)
        }
        let (phase, seconds) = (clock.phase, clock.beatSeconds)
        // The grid's phase is 0.4 of a beat from the clock's.
        let start = 10 + Double((phase + 0.6).truncatingRemainder(dividingBy: 1))
        let followed = Self.follow(&clock, grid: grid, start: start, from: 6, until: 9)
        let most = Self.steps(followed, phase: phase, seconds: seconds)
        #expect(most.phase < 0.01, "\(most.phase)")
        #expect(most.seconds < 0.001, "\(most.seconds)")
        let gaps = zip(followed.began, followed.began.dropFirst()).map { $1 - $0 }
        #expect(gaps.allSatisfy { $0 > grid / 2 }, "\(gaps)")
        let last = start + Double(3 / grid) - Double(1 / (Self.fps * grid))
        #expect(abs(clock.phase - Float(last - last.rounded(.down))) < 1e-3)
        #expect(clock.beatSeconds == grid)
        #expect(clock.beats == Int(last.rounded(.down)))
    }

    /// A seek takes the grid at once, and so does a clock that has begun no beat: neither has
    /// a phase on screen to ease from. Fails if a seek hands over (`sought` left out of the
    /// test for taking the grid at once).
    @Test func aSeekOrAFreshClockTakesTheGridAtOnce() {
        var fresh = BeatClock()
        _ = fresh.follow(beat: 3.7, beatSeconds: 0.45, dt: 1 / Self.fps)
        #expect(abs(fresh.phase - 0.7) < 1e-4 && fresh.beats == 3 && fresh.beatSeconds == 0.45)
        var clock = BeatClock()
        _ = Self.follow(&clock, grid: 0.5, start: 0, from: 0, until: 4)
        let began = clock.follow(beat: 40.2, beatSeconds: 0.45, sought: true, dt: 1 / Self.fps)
        #expect(began)
        #expect(abs(clock.phase - 0.2) < 1e-4 && clock.beats == 40 && clock.beatSeconds == 0.45)
    }

    /// Leaving a grid for its own count, the clock carries the grid's phase and beat length
    /// on. Fails if `advance` starts the beat over (`phase = 0`) when it leaves a grid.
    @Test func leavingAGridCarriesThePhaseAndTheTempoOn() {
        var clock = BeatClock()
        let followed = Self.follow(&clock, grid: 0.45, start: 0, from: 0, until: 4.1)
        let (phase, seconds) = (clock.phase, clock.beatSeconds)
        _ = clock.advance(lowOnset: 0, isTapped: true, dt: 1 / Self.fps)
        #expect(followed.phase.count > 0)
        #expect(abs(clock.phase - phase - 1 / (Self.fps * seconds)) < 1e-4)
        #expect(clock.beatSeconds == seconds)
    }
}
