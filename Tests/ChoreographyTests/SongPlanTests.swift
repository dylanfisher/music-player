import Foundation
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography

/// The director planning from a song's map (ADR 0249), on hand-built maps and the generated
/// stand-ins, with the played position given each frame.
@Suite(.largeStack) struct SongPlanTests {
    static let fps = DirectorTests.fps
    static let beat = 60.0 / 138

    /// One part of a hand-built map.
    struct Part {
        var start: Double
        var kind: SongSection.Kind
        var intensity: Float
        var dropRank: Int?
        var arrivalRank: Int?
    }

    /// A map of `duration` seconds in `parts`, each frame at its part's intensity, with a
    /// grid at 138 BPM from 0 when `grid`, and the character `calm`.
    static func map(
        duration: Double, _ parts: [Part], grid: Bool = true, calm: Float = 0.1
    ) -> SongMap {
        let count = SongMap.frameCount(durationSeconds: duration)
        let frames = (0..<count).map { index in
            let seconds = Double(index) / SongMap.framesPerSecond
            let part = parts.last { $0.start <= seconds }!
            let x = part.intensity
            return SongMap.Frame(
                intensity: x, level: 0.6 + 0.35 * x, low: 0.3 + 0.55 * x, onsetRate: 12 * x)
        }
        let sections = parts.indices.map { index in
            SongSection(
                startSeconds: parts[index].start,
                endSeconds: index + 1 < parts.count ? parts[index + 1].start : duration,
                kind: parts[index].kind, intensity: parts[index].intensity, rise: 0.5,
                dropRank: parts[index].dropRank, arrivalRank: parts[index].arrivalRank)
        }
        let beats =
            grid
            ? BeatGrid(
                firstSeconds: 0, beatSeconds: beat, count: Int(duration / beat), confidence: 0.8)
            : nil
        let hasDrops = parts.contains { $0.dropRank != nil }
        return SongMap(
            durationSeconds: duration, frames: frames, beats: beats, sections: sections,
            character: SongCharacter(
                calm: calm, hardness: 1 - calm, drops: hasDrops ? 1 : 0, pace: 0.7))
    }

    /// Hard techno that stops its kick from 60 s to 80 s, and its map: a breakdown, then the
    /// largest drop at 80 s.
    static let dropMap = map(
        duration: 120,
        [
            Part(start: 0, kind: .main, intensity: 0.9),
            Part(start: 60, kind: .breakdown, intensity: 0.15),
            Part(start: 80, kind: .drop, intensity: 0.95, dropRank: 1),
        ])
    static func lull(_ seconds: Double) -> LiveFeatures {
        DirectorTests.hardWithLull(seconds, lull: 20)
    }

    struct Run {
        var frames: [DirectorTests.Frame] = []
        var looks: [Look] = []
        var preparation: [Float] = []
        var locked: [Bool] = []
        /// The beat clock's phase and beat length each frame.
        var phase: [Float] = []
        var beatSeconds: [Float] = []
        var director: Director
    }

    /// The director over `source` for `seconds`, handed `map` at `mapAt`, playing at
    /// `position` of each time.
    static func run(
        seconds: Double, map: SongMap?, mapAt: Double = 0, base: TuningValues = TuningValues(),
        track: VisualizedTrack? = nil, seed: UInt32 = 1, position: (Double) -> Double = { $0 },
        occupancy: Float? = nil, source: (Double) -> LiveFeatures
    ) -> Run {
        var director = Director()
        director.startTrack(track, seed: seed)
        var shaping = AudioShaping()
        var run = Run(director: director)
        var beats = director.clock.beats
        for index in 0..<Int(seconds * fps) {
            let time = Double(index) / fps
            if let map, index == Int(mapAt * fps) { director.useMap(map) }
            let features = shaping.features(
                live: source(time), mode: .live, smoothingSeconds: base[.audioSmoothing],
                dt: 1 / fps)
            let direction = director.step(
                features: features, occupancy: occupancy, dt: Float(1 / fps), base: base,
                position: position(time))
            let now = director.clock.beats
            run.frames.append(
                DirectorTests.Frame(
                    time: time, direction: direction, beats: now, beatBegan: now != beats,
                    phraseBeats: director.phraseBeats))
            run.looks.append(director.looks.look)
            run.preparation.append(director.preparation)
            run.locked.append(director.clock.isLocked)
            run.phase.append(director.clock.phase)
            run.beatSeconds.append(director.clock.beatSeconds)
            beats = now
        }
        run.director = director
        return run
    }

    static func bursts(_ run: Run) -> [Double] {
        run.frames.filter { $0.direction.burst > 0 }.map(\.time)
    }

    @Test func aPlannedDropBurstsOnceOnItsFirstBeatPreparedAndThenLooksDifferent() throws {
        let run = Self.run(seconds: 110, map: Self.dropMap, source: Self.lull)
        let bursts = Self.bursts(run)
        try #require(bursts.count == 1, "\(bursts)")
        #expect(abs(bursts[0] - 80) <= 1 / Self.fps, "\(bursts)")
        let at = Int(bursts[0] * Self.fps)
        // The 8 beats before it gather, dim and slow the flock, rising to it.
        let lead = 8 * Self.beat
        #expect(run.preparation[at - Int(lead * Self.fps) - 30] == 0)
        #expect(run.preparation[at - 2] > 0.6, "\(run.preparation[at - 2])")
        #expect(run.looks[at + Int(Self.fps)].formation != run.looks[at - 1].formation)
        #expect(run.director.log.lines.contains { $0.contains("drop #1 in 8 beats") })
        #expect(run.director.log.lines.contains { $0.contains("map: 138 BPM, 3 sections, 1 drop") })
    }

    /// The same music live bursts at the kick's return; a calm map with no drops vouches for
    /// none.
    @Test func aCalmMapBurstsNothing() {
        #expect(Self.bursts(Self.run(seconds: 110, map: nil, source: Self.lull)).count == 1)
        let calm = Self.map(
            duration: 120,
            [
                Part(start: 0, kind: .main, intensity: 0.6),
                Part(start: 60, kind: .main, intensity: 0.3),
                Part(start: 80, kind: .main, intensity: 0.7),
            ], grid: false, calm: 0.85)
        let run = Self.run(seconds: 110, map: calm, source: Self.lull)
        #expect(Self.bursts(run).isEmpty, "\(Self.bursts(run))")
    }

    /// A map with no steady beat whose loud part after a lull at 40 s it names a drop, and an
    /// arrival at 70 s that rose less.
    static func crashMap(grid: Bool) -> SongMap {
        var map = Self.map(
            duration: 100,
            [
                Part(start: 0, kind: .main, intensity: 0.5),
                Part(start: 30, kind: .breakdown, intensity: 0.1),
                Part(start: 40, kind: .drop, intensity: 0.9, dropRank: 1),
                Part(start: 60, kind: .breakdown, intensity: 0.2),
                Part(start: 70, kind: .main, intensity: 0.8, arrivalRank: 1),
            ], grid: grid, calm: 0.3)
        map.sections[2].rise = 0.8
        map.sections[4].rise = 0.6
        return map
    }

    /// A section the map names a drop is a drop only where the map has a beat grid or the
    /// track's drops lead (ADR 0414); on a track with no steady beat it is an arrival, ranked
    /// with the map's own by its rise. Fails if `Score.events(of:dropLed:)` takes every ranked
    /// section as a drop.
    @Test func aLoudPartWithNoBeatIsAnArrivalUnlessDropsLead() {
        func kinds(_ map: SongMap, dropLed: Bool) -> [String] {
            Score.events(of: map, dropLed: dropLed).events.map {
                "\($0.kind) \(Int($0.seconds))"
            }
        }
        let beatless = Self.crashMap(grid: false)
        #expect(
            kinds(beatless, dropLed: false) == ["arrival(rank: 1) 40", "arrival(rank: 2) 70"],
            "\(kinds(beatless, dropLed: false))")
        #expect(kinds(beatless, dropLed: true) == ["drop(rank: 1) 40"])
        #expect(kinds(Self.crashMap(grid: true), dropLed: false) == ["drop(rank: 1) 40"])
        // Played, the beatless map's loud part swells and doesn't burst.
        let run = Self.run(seconds: 50, map: beatless, source: DirectorTests.ambient)
        #expect(Self.bursts(run).isEmpty, "\(Self.bursts(run))")
        #expect(run.frames.contains { $0.direction.event == .swell && abs($0.time - 40) < 0.1 })
    }

    static let arrivalMap = map(
        duration: 120,
        [
            Part(start: 0, kind: .main, intensity: 0.5),
            Part(start: 60, kind: .breakdown, intensity: 0.1),
            Part(start: 80, kind: .main, intensity: 0.9, arrivalRank: 1),
        ], grid: false, calm: 0.8)

    @Test func anArrivalSwellsAndDoesntBurst() {
        var none = TuningValues()
        none[.arrivalSwell] = 0
        let swelled = Self.run(seconds: 85, map: Self.arrivalMap, source: DirectorTests.ambient)
        let flat = Self.run(
            seconds: 85, map: Self.arrivalMap, base: none, source: DirectorTests.ambient)
        #expect(Self.bursts(swelled).isEmpty)
        let swells = swelled.frames.filter { $0.direction.event == .swell }.map(\.time)
        #expect(swells.count == 1 && abs(swells[0] - 80) <= 1 / Self.fps, "\(swells)")
        // Its section starts in another look.
        #expect(
            swelled.looks[Int(81 * Self.fps)].formation
                != swelled.looks[Int(79.9 * Self.fps)].formation)
        let after = Int(82 * Self.fps)
        #expect(swelled.frames[after].direction.light > 1.3 * flat.frames[after].direction.light)
        #expect(
            swelled.frames[after].direction.topSpeed > flat.frames[after].direction.topSpeed)
    }

    /// Calm music with no kick on a planned grid, which falls to a near silent breakdown from
    /// 40 s to 70 s: the low and mid bands quiet, no onsets.
    static func calmWithBreakdown(_ seconds: Double) -> LiveFeatures {
        var features = DirectorTests.ambient(seconds)
        features.onsets[0] = 0
        guard seconds >= 40, seconds < 70 else { return features }
        features.bands *= 0.3
        features.level = 0.3
        features.onsets = .zero
        return features
    }

    /// The breath stands down where the grid keeps the clock locked through a breakdown with
    /// no music (ADR 0412) and is whole on the calm music around it. Fails if the breath's
    /// target isn't scaled by the intensity: the locked clock breathes through the breakdown.
    @Test func theBreathStandsDownWhereThereIsNoMusic() {
        let map = Self.map(
            duration: 90,
            [
                Part(start: 0, kind: .main, intensity: 0.6),
                Part(start: 40, kind: .breakdown, intensity: 0),
                Part(start: 70, kind: .main, intensity: 0.6),
            ], calm: 0.8)
        let run = Self.run(seconds: 90, map: map, source: Self.calmWithBreakdown)
        func breath(_ seconds: ClosedRange<Double>) -> [Float] {
            run.frames.filter { seconds.contains($0.time) }.map(\.direction.breath.x)
        }
        #expect(run.locked[Int(55 * Self.fps)])
        #expect(breath(30...40).allSatisfy { $0 > 0.95 }, "\(breath(30...40).min() ?? 0)")
        #expect(breath(50...70).allSatisfy { $0 < 0.01 }, "\(breath(50...70).max() ?? 0)")
        #expect(breath(85...90).allSatisfy { $0 > 0.95 }, "\(breath(85...90).min() ?? 0)")
    }

    /// A map handed over 30 s in moves no directed value faster than the director's own limit.
    @Test func aMapArrivingMidSongMovesNothingInAFrame() {
        let run = Self.run(seconds: 36, map: Self.dropMap, mapAt: 30, source: DirectorTests.hard)
        let window = Array(run.frames[Int(29 * Self.fps)...])
        let dt = Float(1 / Self.fps)
        for tune in Tune.allCases where window[0].direction.value(of: tune) != nil {
            let steepest = DirectorTests.steepest(tune, window)
            #expect(
                max(steepest.outside, steepest.within) <= DirectorTests.smoothest * dt,
                "\(tune.rawValue) stepped \(max(steepest.outside, steepest.within) / dt) spans a second"
            )
        }
        // A bar's downbeat flashes the light, map or none.
        for (last, frame) in zip(window, window.dropFirst()) where frame.direction.event != .bar {
            #expect(
                abs(log2(frame.direction.light / last.direction.light)) < 0.05,
                "the light jumped at \(frame.time), \(String(describing: frame.direction.event))")
        }
    }

    /// A stored map that comes into an untagged hard track while its first look still eases
    /// aims that look at the map's character (ADR 0300): still one change, on most seeds
    /// another formation than the neutral guess's, and the same whether the map comes 0.1 s
    /// or 0.25 s in, since it is the opening made again. Fails if `openTrack` keeps no
    /// `opening` (the look stays the guess's), or if `reaimOpening` makes a change of its own
    /// (`changeLook(.track, …)` for `looks.reaim`: two changes).
    @Test func aMapInTheFirstLooksEaseAimsIt() {
        var (same, moved) = (0, 0)
        let seeds = 1...4 as ClosedRange<UInt32>
        for seed in seeds {
            let early = Self.run(
                seconds: 0.3, map: Self.dropMap, mapAt: 0.1, seed: seed,
                source: DirectorTests.hard)
            let late = Self.run(
                seconds: 0.3, map: Self.dropMap, mapAt: 0.25, seed: seed,
                source: DirectorTests.hard)
            #expect(early.director.looks.changes == 1 && late.director.looks.changes == 1)
            let (guessed, aimed) = (early.looks[0], early.looks.last!)
            if aimed.formation != guessed.formation { moved += 1 }
            if aimed == late.looks.last! { same += 1 }
        }
        #expect(same >= 3, "\(same) of \(seeds.count)")
        #expect(moved >= 2, "\(moved) of \(seeds.count)")
    }

    /// The map comes 1.5 s in, well into the first look's ease, and aims it elsewhere: no
    /// directed value moves faster in a frame than the director's own limit, nor any share of
    /// the look's shape faster than a smoothstep over a beat. Fails if `LookDirector.reaim`
    /// eases from the change's start (`fromShape = shape` left out): a share steps 0.28 in a
    /// frame, back to where the change began.
    @Test func aimingTheFirstLookMovesNothingInAFrame() {
        let run = Self.run(
            seconds: 1.7, map: Self.dropMap, mapAt: 1.5, source: DirectorTests.hard)
        let at = Int(1.5 * Self.fps)
        #expect(run.looks[at - 1].formation != run.looks.last!.formation)
        #expect(run.director.looks.changes == 1)
        let window = Array(run.frames[(at - 2)...])
        let dt = Float(1 / Self.fps)
        for tune in Tune.allCases where window[0].direction.value(of: tune) != nil {
            let steepest = DirectorTests.steepest(tune, window)
            #expect(
                max(steepest.outside, steepest.within) <= DirectorTests.smoothest * dt,
                "\(tune.rawValue) stepped \(max(steepest.outside, steepest.within) / dt) spans a second"
            )
        }
        // Nor does the look's shape: no formation's or camera's share steps further in a frame
        // than a smoothstep over a beat would.
        let shares: [KeyPath<LookShape, Float>] = [
            \.sheets, \.lattice, \.rings, \.columns, \.mirror, \.takeover, \.inside, \.within,
            \.push, \.above, \.cells,
        ]
        var steepest: Float = 0
        for (last, frame) in zip(window, window.dropFirst()) {
            for share in shares {
                let (now, was) = (frame.direction.look.shape, last.direction.look.shape)
                steepest = max(steepest, abs(now[keyPath: share] - was[keyPath: share]))
            }
        }
        #expect(steepest <= 1.5 * dt / Float(Self.beat), "\(steepest)")
    }

    /// A map that comes once the first look has eased changes nothing at once: the look is
    /// the one before it, and no change is noted. Fails if `reaimOpening` aims the look
    /// whenever it is the first change (`looks.progress < 1` left out of its guard).
    @Test func aMapAfterTheFirstLooksEaseChangesNothingAtOnce() {
        let run = Self.run(
            seconds: 5.7, map: Self.dropMap, mapAt: 5.5, source: DirectorTests.hard)
        let at = Int(5.5 * Self.fps)
        #expect(run.looks[at - 1] == run.looks.last!)
        #expect(!run.director.log.lines.contains { $0.contains("first look aimed") })
    }

    /// With no map a track's first look is picked as before ADR 0300: these are the picks of
    /// six seeds made at 9a46a4fd, a quarter of a second in, re-recorded when A cast for each
    /// track went off by default and again when a free look opened a track at a quarter weight
    /// while the character is unmeasured (ADR 0426, amended). Fails if the opening draws more
    /// of the director's draws than before (one `random.next()` in `openTrack` before the
    /// change).
    @Test func withNoMapTheFirstLookIsPickedAsBefore() {
        var picked: [String] = []
        for seed in 1...6 as ClosedRange<UInt32> {
            let run = Self.run(seconds: 0.25, map: nil, seed: seed, source: DirectorTests.hard)
            picked.append(run.looks.last!.description)
        }
        #expect(picked == Self.unmappedOpenings)
    }

    static let unmappedOpenings = [
        "sphere, mono, power, push, 5 orbs solid", "sheets, triad, power, push, 4 orbs ring",
        "torus, shadows, even, push, 3 orbs line", "sheets, mono, even, inside, 3 orbs line",
        "mobius, mono, power, inside, 3 orbs line", "galaxy, mono, even, push, 4 orbs ring",
    ]

    /// A map whose grid sits 0.4 of a beat from the live clock's, handed over 6 s in, eases
    /// the clock to it (ADR 0299): its phase moves less than a hundredth of a beat a frame past
    /// its beat, and by two bars on its beat is the grid's. Fails if the plan's first step is
    /// a seek to the clock (`!planned.first` left out), or if `BeatClock.follow` takes the
    /// grid at once (`handOver` never called): the phase jumps 0.08 of a beat in a frame.
    @Test func aMapArrivingMidSongEasesTheBeatIn() {
        let run = Self.run(
            seconds: 10, map: Self.dropMap, mapAt: 6, position: { $0 + 0.4 * Self.beat },
            source: DirectorTests.hard)
        let at = Int(6 * Self.fps)
        #expect(run.locked[at - 1])
        var most: Float = 0
        for index in at..<run.phase.count {
            var moved = run.phase[index] - run.phase[index - 1]
            moved -= moved.rounded()
            most = max(most, abs(moved - Float(1 / Self.fps) / run.beatSeconds[index - 1]))
        }
        #expect(most < 0.01, "\(most)")
        #expect(run.beatSeconds[at - 1] != Float(Self.beat))
        #expect(run.beatSeconds.last == Float(Self.beat))
    }

    /// A map with no grid of its own but a stored span of Music Understanding's beats
    /// (ADR 0301): inside the span the clock follows it, at its beat; before it the clock
    /// counts on its own. Fails if `SongPlan.grid(at:)` gives the map's grid only.
    @Test func aStoredSpanIsTheGridWhereTheMapHasNone() {
        var map = Self.map(
            duration: 60, [Part(start: 0, kind: .main, intensity: 0.8)], grid: false)
        map.beatSpans = BeatSpans(
            spans: [.init(firstSeconds: 23 * Self.beat, beatSeconds: Self.beat, count: 64)],
            confidence: 0.8)
        let run = Self.run(seconds: 40, map: map, source: DirectorTests.hard)
        #expect(run.director.plan?.grid(at: 5) == nil)
        #expect(run.beatSeconds[Int(30 * Self.fps)] == Float(Self.beat))
        #expect(run.locked[Int(30 * Self.fps)])
    }

    /// Played to 85 s, sought back to 70 s and played through the drop again: one burst each
    /// time it is reached.
    @Test func seekingBackPastADropFiresItAgainOnce() {
        func played(_ time: Double) -> Double { time < 85 ? time : time - 15 }
        let run = Self.run(
            seconds: 100, map: Self.dropMap, position: played, source: { Self.lull(played($0)) })
        let bursts = Self.bursts(run)
        #expect(bursts.count == 2, "\(bursts)")
        #expect(bursts.last.map { abs($0 - 95) <= 1 / Self.fps } == true, "\(bursts)")
    }

    /// The app's position, reported four times a second 30 ms either side of the truth: one
    /// burst for the drop, and no beat begun twice.
    @Test func aNoisyPositionFiresTheDropOnceAndNoBeatTwice() {
        var position = PlayPosition()
        var random = SeededRandom(seed: 3)
        func played(_ time: Double) -> Double {
            if Int((time * Self.fps).rounded()) % 30 == 0 {
                position.report(
                    time + Double(random.next() * 0.06 - 0.03), playing: true, at: time)
            }
            return position.seconds(at: time) ?? 0
        }
        let run = Self.run(seconds: 100, map: Self.dropMap, position: played, source: Self.lull)
        #expect(Self.bursts(run).count == 1, "\(Self.bursts(run))")
        var counts: [Int] = []
        for (last, frame) in zip(run.frames, run.frames.dropFirst()) where frame.beats != last.beats
        {
            counts.append(frame.beats)
        }
        #expect(counts == Array(Set(counts)).sorted(), "a beat began twice")
    }

    /// A map with no drop may have missed one: a return near the top, in an intense part of a
    /// track it doesn't call calm, still bursts; one in a calm track, or a weaker one, doesn't.
    @Test func aMapWithNoDropStillLetsAVeryStrongReturnBurst() {
        let parts = [
            Part(start: 0, kind: .main, intensity: 0.9),
            Part(start: 60, kind: .breakdown, intensity: 0.15),
            Part(start: 80, kind: .main, intensity: 0.95),
        ]
        let plan = SongPlan(map: Self.map(duration: 120, parts), families: [], phraseBeats: 16)
        #expect(plan.allowsLiveBurst(at: 85, fast: 0.95))
        #expect(!plan.allowsLiveBurst(at: 85, fast: 0.7))
        #expect(!plan.allowsLiveBurst(at: 70, fast: 0.95))
        let calm = SongPlan(
            map: Self.map(duration: 120, parts, calm: 0.8), families: [], phraseBeats: 16)
        #expect(!calm.allowsLiveBurst(at: 85, fast: 0.95))
    }

    /// A drop on the fourth beat, inside the lead from the track's start, still bursts on it;
    /// two drops closer together than the lead each burst once.
    @Test func anEarlyDropAndTwoCloseDropsEachBurst() throws {
        let early = Self.map(
            duration: 60,
            [
                Part(start: 0, kind: .intro, intensity: 0.1),
                Part(start: 4 * Self.beat, kind: .drop, intensity: 0.95, dropRank: 1),
            ])
        let first = Self.run(seconds: 30, map: early, source: DirectorTests.hard)
        let firstBursts = Self.bursts(first)
        #expect(firstBursts.count == 1, "\(firstBursts)")
        #expect(
            firstBursts.first.map { abs($0 - 4 * Self.beat) <= 2 / Self.fps } == true,
            "\(firstBursts)")
        let close = Self.map(
            duration: 120,
            [
                Part(start: 0, kind: .main, intensity: 0.9),
                Part(start: 40, kind: .breakdown, intensity: 0.15),
                Part(start: 60, kind: .drop, intensity: 0.95, dropRank: 2),
                Part(start: 60 + 4 * Self.beat, kind: .breakdown, intensity: 0.2),
                Part(start: 60 + 8 * Self.beat, kind: .drop, intensity: 0.97, dropRank: 1),
            ])
        let second = Self.run(seconds: 90, map: close, source: Self.lull)
        let secondBursts = Self.bursts(second)
        #expect(secondBursts.count == 2, "\(secondBursts)")
    }

    /// Kicks 60 ms after the map's grid, as when the map's beats sit off the sound: within
    /// half a minute the beats begin within a frame or two of the kicks.
    @Test func theGridIsNudgedTowardTheKicks() {
        let late = 0.06
        let run = Self.run(
            seconds: 40, map: Self.dropMap, source: { DirectorTests.hard($0 - late) })
        let began = run.frames.indices.dropFirst().filter {
            run.frames[$0].beats != run.frames[$0 - 1].beats && run.frames[$0].time > 30
        }.map { run.frames[$0].time }
        #expect(!began.isEmpty)
        for time in began {
            let sinceKick = (time - late).truncatingRemainder(dividingBy: Self.beat)
            let off = min(sinceKick, Self.beat - sinceKick)
            #expect(off <= 2.5 / Self.fps, "a beat began \(off) s off its kick at \(time)")
        }
    }

    /// A seek lands somewhere the nudge learned elsewhere says nothing of, so it starts over.
    @Test func aSeekStartsTheNudgeOver() {
        let run = Self.run(
            seconds: 20, map: Self.dropMap, source: { DirectorTests.hard($0 - 0.06) })
        var director = run.director
        #expect(director.gridNudge != 0)
        _ = director.step(
            features: DirectorTests.hard(60), occupancy: nil, dt: Float(1 / Self.fps),
            base: TuningValues(), position: 60, seeks: 1)
        #expect(director.gridNudge == 0)
    }

    /// With the grid, the kick stops showing on the beat within about a beat of the last kick
    /// heard, not two.
    @Test func theGridsBeatsStopShowingTheKickSoonAfterItStops() {
        let run = Self.run(seconds: 70, map: Self.dropMap, source: Self.lull)
        let shown = run.frames.filter {
            $0.time > 60 + 0.3 * Self.beat && $0.time < 70 && $0.direction.lowOnset == 1
        }
        #expect(shown.isEmpty, "\(shown.map(\.time))")
    }

    /// With the map, hard music's comets land on the first phrase of a section, and on few
    /// of them, where the levers of the impacts picked beside them are at 0 (ADR 0563).
    @Test func cometsLandOnTheFirstPhraseOfASection() {
        let map = Self.map(
            duration: 240,
            [
                Part(start: 0, kind: .main, intensity: 0.9),
                Part(start: 100, kind: .main, intensity: 0.92),
                Part(start: 180, kind: .main, intensity: 0.95),
            ])
        var base = TuningValues()
        for lever in [Tune.slam, .chainDetonation, .collision, .snap, .flyby] { base[lever] = 0 }
        let run = Self.run(seconds: 240, map: map, base: base, source: DirectorTests.hard)
        let comets = run.frames.filter { $0.direction.comet > 0 }.map(\.time)
        let phrase = 16 * Self.beat
        #expect(!comets.isEmpty)
        for time in comets {
            #expect(
                [0.0, 100, 180].contains { time >= $0 && time - $0 < phrase + 1 / Self.fps },
                "a comet at \(time)")
        }
    }

    @Test func withTheSwitchOffTheDirectorIsTheLiveOne() {
        var off = TuningValues()
        off[.planFromMap] = 0
        let live = Self.run(seconds: 100, map: nil, base: off, source: Self.lull)
        let mapped = Self.run(seconds: 100, map: Self.dropMap, base: off, source: Self.lull)
        #expect(live.frames.map(\.direction) == mapped.frames.map(\.direction))
    }

    /// Evolving Style and Kept Looks at their defaults read the map's sections and roots only
    /// while the map plans: with the switch off a director given a map steps as one given none.
    @Test func withTheSwitchOffTheEvolvingStyleReadsNoMap() {
        var off = TuningValues()
        off[.planFromMap] = 0
        let live = Self.run(seconds: 150, map: nil, base: off, source: Self.lull)
        let mapped = Self.run(seconds: 150, map: Self.dropMap, base: off, source: Self.lull)
        #expect(!live.director.style.recent.isEmpty)
        #expect(live.frames.map(\.direction) == mapped.frames.map(\.direction))
        #expect(live.director.style.recent == mapped.director.style.recent)
        #expect(live.director.style.opened == mapped.director.style.opened)
    }

    /// With a grid the beat is locked from its first beat, and each beat begins on its frame;
    /// live, the kick takes seconds to lock.
    @Test func aGridLocksTheBeatFromTheFirstBeat() {
        let run = Self.run(seconds: 10, map: Self.dropMap, source: DirectorTests.hard)
        let live = Self.run(seconds: 10, map: nil, source: DirectorTests.hard)
        #expect(run.locked.allSatisfy { $0 })
        #expect(!live.locked[Int(Self.fps)])
        let began = run.frames.filter(\.beatBegan).map(\.time)
        #expect(began.count >= Int(10 / Self.beat), "\(began.count) beats")
        for (index, time) in began.enumerated() {
            #expect(
                abs(time - Double(index) * Self.beat) <= 1 / Self.fps, "beat \(index) at \(time)")
        }
    }

    /// A genre known for its drops gets a larger burst for the same drop.
    @Test func aDropGenreBurstsHarder() {
        let plain = Self.run(seconds: 85, map: Self.dropMap, source: Self.lull)
        let dubstep = Self.run(
            seconds: 85, map: Self.dropMap,
            track: VisualizedTrack(title: "t", artist: nil, genre: "Dubstep"), source: Self.lull)
        let sizes = [plain, dubstep].map { $0.frames.map(\.direction.burst).max() ?? 0 }
        #expect(sizes[0] > 0 && sizes[1] > sizes[0] * 1.2, "\(sizes)")
    }

    /// A drop whose section starts between two beats fires on the first beat on or after the
    /// section start, never rounded backward ahead of the change.
    @Test func aDropBetweenBeatsFiresOnOrAfterTheSectionStartNeverEarly() throws {
        let boundary = 80.0 + 0.4 * Self.beat
        let expectedBeat = 80.0 + Self.beat
        let map = Self.map(
            duration: 120,
            [
                Part(start: 0, kind: .main, intensity: 0.9),
                Part(start: 60, kind: .breakdown, intensity: 0.15),
                Part(start: boundary, kind: .drop, intensity: 0.95, dropRank: 1),
            ])
        let run = Self.run(seconds: 90, map: map, source: Self.lull)
        let bursts = Self.bursts(run)
        try #require(bursts.count == 1, "\(bursts)")
        #expect(bursts[0] >= boundary - 1e-6, "drop fired early at \(bursts[0]) before \(boundary)")
        #expect(abs(bursts[0] - expectedBeat) <= 1.5 / Self.fps, "\(bursts[0]) vs \(expectedBeat)")
    }

    /// A non-drop section boundary between beats waits for the next beat on or after it before
    /// firing its section look change or camera cut, so transitions land on the beat.
    @Test func aSectionLookAndCutWaitForTheFirstBeatOnOrAfterTheBoundary() throws {
        let boundary = 40.0 + 0.4 * Self.beat
        let expectedBeat = 40.0 + Self.beat
        let map = Self.map(
            duration: 60,
            [
                Part(start: 0, kind: .main, intensity: 0.9),
                Part(start: boundary, kind: .main, intensity: 0.92),
            ])
        var plan = SongPlan(map: map, families: [], phraseBeats: 16)
        var enteredAt: Double?
        let fps = Self.fps
        for index in 0..<Int(50 * fps) {
            let t = Double(index) / fps
            let step = plan.advance(to: t, dt: Float(1 / fps), leadBeats: 8)
            if step.entered == 1 { enteredAt = t }
        }
        let entered = try #require(enteredAt)
        #expect(
            entered >= expectedBeat - 1 / fps,
            "section entered early at \(entered), before beat \(expectedBeat)")
        #expect(
            abs(entered - expectedBeat) <= 1.5 / fps,
            "section entered at \(entered) instead of \(expectedBeat)")
    }

    /// When live kicks arrive after the map's grid (output latency), the learned grid nudge
    /// shifts planned drops too so they land on the audible hit instead of early.
    @Test func aPlannedDropFollowsTheLiveKickNudgeInsteadOfFiringEarly() throws {
        let late = 0.06
        let run = Self.run(
            seconds: 90, map: Self.dropMap, source: { Self.lull($0 - late) })
        let bursts = Self.bursts(run)
        try #require(bursts.count == 1, "\(bursts)")
        #expect(
            bursts[0] >= 80 + late - 2 / Self.fps,
            "drop fired early at \(bursts[0]) against audible drop at \(80 + late)")
        #expect(
            abs(bursts[0] - (80 + late)) <= 2.5 / Self.fps,
            "drop fired at \(bursts[0]) against audible drop at \(80 + late)")
    }
}

extension SongPlanTests {
    /// The log names an older revision's map and then this revision's (ADR 0436). Fails if
    /// `news` doesn't look at `stale`: this revision's deep map reads as the names.
    @Test func theLogNamesAnOlderMapAndThenThisRevisions() {
        let deep = SongFollowerTests.deepened(Self.dropMap)
        var older = deep
        older.stale = true
        let plan = SongPlan(map: older, families: [], phraseBeats: 16)
        #expect(SongPlan.news(older, after: nil) == "map of an older analysis: ")
        #expect(SongPlan.news(deep, after: plan) == "map of this analysis: ")
    }
}
