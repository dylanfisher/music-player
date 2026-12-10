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
}
