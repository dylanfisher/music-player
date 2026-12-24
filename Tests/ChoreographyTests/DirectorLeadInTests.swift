import Foundation
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography

/// A drop the deep map reads as a fake fires nothing, and a real drop's build and stop reach
/// the renderer (99v-a), on the hand-built maps of `DirectorDropTests`.
@Suite(.largeStack) struct DirectorLeadInTests {
    static let beat = SongPlanTests.beat
    static let bar = 4 * beat
    /// The real drop, four bars after the fake at 10 s.
    static let real = 10 + 4 * bar

    /// A breakdown, a drop at 10 s the deep map reads as a fake when `fake`, else a main part,
    /// and the largest drop four bars on.
    static func fakeThenReal(fake: Bool) -> SongMap {
        var map = DirectorPhraseTests.map(
            duration: 26,
            [
                SongPlanTests.Part(start: 0, kind: .breakdown, intensity: 0.4),
                SongPlanTests.Part(
                    start: 10, kind: fake ? .drop : .main, intensity: 0.8,
                    dropRank: fake ? 2 : nil),
                SongPlanTests.Part(start: real, kind: .drop, intensity: 0.95, dropRank: 1),
            ]
        ) {
            DirectorPhraseTests.deep(
                grid: $0.beats!, phraseFirstBar: 0, downbeat: 0.9, sections: $0.sections)
        }
        map.deep?.drops =
            (fake ? [DeepMap.DropReading(section: 1, seconds: 10, fake: 0.9)] : [])
            + [DeepMap.DropReading(section: 2, seconds: real, fake: 0)]
        return map
    }

    /// The seconds of each burst and the last drop's move, playing `map` from 8 s to a beat
    /// after the real drop with `seed`, every drop playing `forced` if given; and the seconds
    /// before the real drop at which a macro-event held the flock or the look changed.
    static func play(_ map: SongMap, seed: UInt32 = 1, forced: DropMove? = nil) -> (
        bursts: [Double], move: DropMove?, director: Director, early: [Double]
    ) {
        let fps = 20.0
        var director = DirectorPhraseTests.director(map, seed: seed, at: 8)
        director.dropMoves.forced = forced
        var (bursts, early): ([Double], [Double]) = ([], [])
        var changes = director.looks.changes
        for index in 1...Int((real + beat - 8) * fps) {
            let time = 8 + Double(index) / fps
            let direction = director.step(
                features: DirectorTests.hard(time), occupancy: nil, dt: Float(1 / fps),
                base: TuningValues.dropMoves, position: time)
            if direction.burst > 0 { bursts.append(time) }
            let changed = director.looks.changes != changes
            changes = director.looks.changes
            if time < real - 0.2, direction.macro.weight > 0 || changed || !direction.burstShock {
                early.append(time)
            }
        }
        return (bursts, director.dropMoves.last, director, early)
    }

    /// The fake at 10 s fires no burst and no move; the real drop four bars on bursts and
    /// takes over with its move, built up to from the breakdown before the fake.
    @Test func aFakeDropFiresNothingAndTheRealOneItsMove() {
        let played = Self.play(Self.fakeThenReal(fake: true))
        #expect(played.bursts.count == 1, "\(played.bursts)")
        #expect(played.bursts.allSatisfy { abs($0 - Self.real) <= 2 / 20 }, "\(played.bursts)")
        #expect(played.move != nil && played.director.dropMoves.count == 1)
        #expect(played.director.log.lines.contains { $0.contains("a fake, sure 0.90") })
    }

    /// A fake plays neither the morph nor the shockwave: from 10 s to the real drop no look
    /// changes, nothing holds the flock and no burst is withheld; the real drop plays it.
    @Test(arguments: [DropMove.morph, .shockwave])
    func aFakeDropPlaysNoMorphOrShockwave(_ move: DropMove) {
        let played = Self.play(Self.fakeThenReal(fake: true), forced: move)
        #expect(played.early.allSatisfy { $0 < 9.9 }, "\(played.early)")
        #expect(played.move == move && played.director.dropMoves.count == 1)
    }

    /// A drop's move is its own: each section draws its own (two sections of a seed differ
    /// on some seed), and a drop asked alone picks the same move whatever order the drops
    /// come in, so a fake that picks nothing, or a drop a seek passed, moves no other's.
    @Test func aDropsDrawIsItsOwn() {
        func drop(_ section: Int) -> SongPlan.Event {
            SongPlan.Event(
                kind: .drop(rank: 1), seconds: Double(section), section: section, size: 1)
        }
        let moment = DropMoves.Moment(size: 1, formation: .sphere, fieldActive: false)
        var differ = false
        for seed: UInt32 in 1...8 {
            var moves = DropMoves(seed: seed)
            differ = differ || moves.draw(0) != moves.draw(1)
            func picks(_ order: [Int]) -> [Int: DropMove] {
                var picked: [Int: DropMove] = [:]
                for section in order {
                    // Each drop asked as the first, so no last move rules one out.
                    moves.startTrack(seed: nil)
                    picked[section] = moves.pick(for: drop(section), at: moment)
                }
                return picked
            }
            #expect(picks([0, 1, 2, 3]) == picks([3, 1, 0, 2]), "seed \(seed)")
        }
        #expect(differ)
    }

    /// A main part, a breakdown, and a drop at 80 s the deep map reads as a fake, its only
    /// drop, when `fake`, else a main part, with the largest arrival at 100 s.
    static func onlyFake(_ fake: Bool = true) -> SongMap {
        var map = DirectorPhraseTests.map(
            duration: 120,
            [
                SongPlanTests.Part(start: 0, kind: .main, intensity: 0.9),
                SongPlanTests.Part(start: 60, kind: .breakdown, intensity: 0.15),
                SongPlanTests.Part(
                    start: 80, kind: fake ? .drop : .main, intensity: 0.95,
                    dropRank: fake ? 1 : nil),
                SongPlanTests.Part(start: 100, kind: .main, intensity: 0.9, arrivalRank: 1),
            ]
        ) {
            DirectorPhraseTests.deep(
                grid: $0.beats!, phraseFirstBar: 0, downbeat: 0.9, sections: $0.sections)
        }
        map.deep?.drops = fake ? [DeepMap.DropReading(section: 2, seconds: 80, fake: 0.9)] : []
        return map
    }

    /// A live drop cue at a fake's hit, with no real drop within 32 beats, is no burst the
    /// map vouches for, however strong; the same track with a main part there in place of
    /// the fake vouches for it.
    @Test func aLiveDropCueAtAFakeFiresNoBurst() {
        let fake = SongPlan(map: Self.onlyFake(), families: [], phraseBeats: 16)
        #expect(!fake.allowsLiveBurst(at: 80.5, fast: 1))
        let plain = SongPlan(map: Self.onlyFake(false), families: [], phraseBeats: 16)
        #expect(plain.allowsLiveBurst(at: 80.5, fast: 1))
    }

    /// The real drop announced before the deep map reads the drop before it as a fake isn't
    /// announced again by the plan made with the reading, though the fake leaving the events
    /// moves the real drop's place among them.
    @Test func aDropAnnouncedBeforeAFakeIsReadIsAnnouncedOnce() {
        var unread = Self.fakeThenReal(fake: true)
        unread.deep?.drops = []
        var plan = SongPlan(map: unread, families: [], phraseBeats: 16)
        var announced: [Int] = []
        func play(from: Double, to: Double) {
            for frame in Int(from * 60)..<Int(to * 60) {
                let step = plan.advance(to: Double(frame) / 60, dt: 1 / 60, leadBeats: 8)
                if let event = step.announced { announced.append(event.section) }
            }
        }
        play(from: 9, to: Self.real - 1)
        plan = SongPlan(
            map: Self.fakeThenReal(fake: true), families: [], phraseBeats: 16, following: plan)
        play(from: Self.real - 1, to: Self.real)
        #expect(announced == [1, 2], "\(announced)")
    }

    /// A track whose only drop is a fake plans its largest arrival's swell, as a track with no
    /// drop does, and keeps the fake apart.
    @Test func aTrackOfFakesSwellsAsOneWithNoDrop() {
        let plan = SongPlan(map: Self.onlyFake(), families: [], phraseBeats: 16)
        #expect(plan.events.map(\.section) == [3], "\(plan.events)")
        #expect(plan.fakes.map(\.section) == [2])
    }

    /// `DirectorDropTests`' drop at 10 s after a breakdown, read with a build from 3 s and a
    /// stop of two beats when `leadIn`, else with neither.
    static func leadIn(_ leadIn: Bool) -> SongMap {
        var map = DirectorDropTests.map(before: .breakdown)
        map.deep?.drops = [
            leadIn
                ? DeepMap.DropReading(
                    section: 1, seconds: 10, fake: 0, buildStart: 3, tension: 0.8,
                    stopStart: 10 - 2 * beat, stopBeats: 2)
                : DeepMap.DropReading(section: 1, seconds: 10, fake: 0)
        ]
        return map
    }

    /// The values the renderer reads, `tunes`, at each of `times`, playing `map` from `from`.
    static func read(
        _ map: SongMap, from: Double, at times: [Double], _ tunes: [Tune]
    ) -> [[Float]] {
        let fps = 20.0
        var director = DirectorPhraseTests.director(map, at: from)
        var read: [[Float]] = []
        for index in 1...Int((times.max()! - from) * fps + 0.5) {
            let time = from + Double(index) / fps
            let direction = director.step(
                features: DirectorTests.hard(time), occupancy: nil, dt: Float(1 / fps),
                base: TuningValues.dropMoves, position: time)
            if times.contains(where: { abs($0 - time) < 0.5 / fps }) {
                let tuning = DirectedTuning(base: TuningValues.dropMoves, direction: direction)
                read.append(tunes.map { tuning.float($0) })
            }
        }
        return read
    }

    /// A build's last bar reaches the renderer more ordered, with longer streaks, than the
    /// same moment with no build, played through or sought into a beat before.
    @Test func aBuildReachesTheRenderer() {
        let end = 10 - 2 * Self.beat - 0.1
        for from in [2, end - 2 * Self.beat] {
            let built = Self.read(
                Self.leadIn(true), from: from, at: [end], [.swarmJitter, .streakFrames])
            let plain = Self.read(
                Self.leadIn(false), from: from, at: [end], [.swarmJitter, .streakFrames])
            #expect(
                built[0][0] < plain[0][0] && built[0][1] > plain[0][1], "\(from): \(built) \(plain)"
            )
        }
    }

    /// A stop's middle reaches the renderer stiller, its streaks shorter, than the same moment with no
    /// stop.
    @Test func aStopReachesTheRenderer() {
        let middle = 10 - Self.beat
        let stopped = Self.read(
            Self.leadIn(true), from: 6, at: [middle], [.streakFrames, .swarmJitter])
        let plain = Self.read(
            Self.leadIn(false), from: 6, at: [middle], [.streakFrames, .swarmJitter])
        #expect(stopped[0][0] < plain[0][0] && stopped[0][1] < plain[0][1], "\(stopped) \(plain)")
    }
}
