import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// The score (99v0e, ADR 0312): each section's look from its own stream, on hand-built maps.
@Suite(.largeStack) struct SongScoreTests {
    typealias Part = SongPlanTests.Part
    static let fps = SongPlanTests.fps

    /// Twenty seconds of hard music in three sections, with no drop.
    static let sections = SongPlanTests.map(
        duration: 20,
        [
            Part(start: 0, kind: .main, intensity: 0.8),
            Part(start: 6, kind: .main, intensity: 0.6),
            Part(start: 12, kind: .main, intensity: 0.9),
        ])

    /// The director `seed` names, on `map` from the start, stepped over the hard source up to
    /// (not including) `seconds`.
    static func played(_ map: SongMap, seed: UInt32, to seconds: Double) -> Director {
        var director = Director()
        director.startTrack(nil, seed: seed)
        director.useMap(map)
        for index in 0..<Int(seconds * fps) { step(&director, at: Double(index) / fps) }
        return director
    }

    static func step(_ director: inout Director, at time: Double) {
        _ = director.step(
            features: DirectorTests.hard(time), occupancy: nil, dt: Float(1 / fps),
            base: TuningValues(), position: time)
    }

    /// A section's look comes from its own stream: two directors alike but for the draws
    /// they have made before the section at 6 s change to the same look there, on each of
    /// three seeds. Fails if `changeSectionLook` draws from the director's stream (`stream:`
    /// left out of its `changeLook`).
    @Test func aSectionsLookIsDrawnFromItsOwnStream() {
        for seed in 1...3 as ClosedRange<UInt32> {
            var played = Self.played(Self.sections, seed: seed, to: 5.9)
            let changes = played.looks.changes
            var drawn = played
            drawn.random = SeededRandom(seed: seed &+ 1000)
            var frame = Int(5.9 * Self.fps)
            while played.looks.changes == changes, frame < Int(6.5 * Self.fps) {
                Self.step(&played, at: Double(frame) / Self.fps)
                Self.step(&drawn, at: Double(frame) / Self.fps)
                frame += 1
            }
            #expect(played.looks.changes == changes + 1, "seed \(seed): a section look")
            #expect(played.looks.look == drawn.looks.look, "seed \(seed)")
            #expect(
                played.log.lines.last { $0.contains("look: ") }?.contains("section") == true,
                "\(played.log.lines.suffix(6))")
        }
    }

    /// `DirectorLeadInTests.fakeThenReal(fake: true)`, its fake read where `read`, with its
    /// opening split in two at 5 s where `split`.
    static func fakeThenReal(read: Bool, split: Bool) -> SongMap {
        let real = DirectorLeadInTests.real
        let parts =
            [Part(start: 0, kind: .breakdown, intensity: 0.4)]
            + (split ? [Part(start: 5, kind: .breakdown, intensity: 0.45)] : [])
            + [
                Part(start: 10, kind: .drop, intensity: 0.8, dropRank: 2),
                Part(start: real, kind: .drop, intensity: 0.95, dropRank: 1),
            ]
        var map = DirectorPhraseTests.map(duration: 26, parts) {
            DirectorPhraseTests.deep(
                grid: $0.beats!, phraseFirstBar: 0, downbeat: 0.9, sections: $0.sections)
        }
        let fake = parts.count - 2
        map.deep?.drops =
            read
            ? [
                DeepMap.DropReading(section: fake, seconds: 10, fake: 0.9),
                DeepMap.DropReading(section: fake + 1, seconds: real, fake: 0),
            ] : []
        return map
    }

    /// A plan made again with the deep map says what became of each event still ahead, by its
    /// section's start, though the deep map's sections are others: a drop it reads as a fake
    /// is dropped, the real one kept; a grid moved by a fifth of a second nudges both. Fails
    /// if `outcomes` matches an event by its section's index (`$0.section == event.section`):
    /// the split moves the real drop's index onto the fake's.
    @Test func aPlanMadeAgainSaysWhatBecameOfItsEvents() throws {
        let unread = Self.fakeThenReal(read: false, split: false)
        var old = SongPlan(map: unread, families: [], phraseBeats: 16)
        for frame in Int(8 * Self.fps)..<Int(9 * Self.fps) {
            _ = old.advance(to: Double(frame) / Self.fps, dt: Float(1 / Self.fps), leadBeats: 8)
        }
        let read = SongPlan(
            map: Self.fakeThenReal(read: true, split: true), families: [], phraseBeats: 16,
            following: old)
        let outcomes = read.outcomes(from: old)
        #expect(outcomes.map(\.outcome) == [.dropped, .kept])
        #expect(SongPlan.summary(outcomes) == "drop #2 dropped, 1 kept")
        var moved = unread
        let grid = try #require(unread.beats)
        moved.beats = BeatGrid(
            firstSeconds: grid.firstSeconds + 0.2, beatSeconds: grid.beatSeconds,
            count: grid.count, confidence: grid.confidence)
        let nudged = SongPlan(map: moved, families: [], phraseBeats: 16, following: old)
        let byOutcome = nudged.outcomes(from: old).map(\.outcome)
        #expect(byOutcome.count == 2)
        for outcome in byOutcome {
            guard case .nudged(let by) = outcome else {
                Issue.record("\(outcome)")
                continue
            }
            #expect(abs(by - 0.2) < 1e-6)
        }
    }

    /// The score is a value of its map, reading and seed (ADR 0313): laid twice from one seed it
    /// is the same score; from another, every section draws its look from another stream,
    /// while its times, roots and events stay the map's. Fails if `Score.stream(seed:start:)`
    /// leaves the seed out (the streams alike), or draws its key from
    /// `SystemRandomNumberGenerator` (two scores of one seed differ).
    @Test func aScoreIsLaidTheSameFromTheSameSeed() {
        let map = Self.fakeThenReal(read: true, split: true)
        let reading = TrackReading(map: map, families: [.house])
        let laid = Score.lay(map: map, reading: reading, dropLed: false, seed: 7)
        #expect(laid == Score.lay(map: map, reading: reading, dropLed: false, seed: 7))
        let other = Score.lay(map: map, reading: reading, dropLed: false, seed: 8)
        #expect(zip(laid.streams, other.streams).allSatisfy { $0 != $1 })
        #expect(laid.starts == other.starts && laid.looks == other.looks)
        #expect(laid.roots == other.roots && laid.events == other.events)
        #expect(laid.looks != nil && laid.events.count == 1 && laid.fakes.count == 1)
    }

    /// Intro, build, the largest drop, breakdown, a lesser drop, outro.
    static let arc = SongPlanTests.map(
        duration: 60,
        [
            Part(start: 0, kind: .intro, intensity: 0.3),
            Part(start: 10, kind: .build, intensity: 0.6),
            Part(start: 20, kind: .drop, intensity: 0.95, dropRank: 1),
            Part(start: 30, kind: .breakdown, intensity: 0.2),
            Part(start: 40, kind: .drop, intensity: 0.9, dropRank: 2),
            Part(start: 50, kind: .outro, intensity: 0.3),
        ])

    /// Each section's role is where it stands in the arc and what its kind's row calls it: a
    /// dance track's build, drops and breakdown by the map's kinds, with the outro after the
    /// top its ending; a song's sections that return, or are returned to, its refrains, one
    /// after the first return that doesn't its bridge, the rest verses. Fails if `roles` takes
    /// the row's parts in its order (every song section a verse), or if its arc counts the top
    /// from the first drop rather than the largest event's section (`top` left out).
    @Test func eachSectionHasARoleInTheArcAndItsKindsRow() {
        let sections = Self.arc.sections
        let roots: [Int?] = [nil, nil, nil, nil, 2, nil]
        func roles(_ families: [GenreFamily], top: Int?) -> [String] {
            Score.roles(
                of: sections, roots: roots, top: top,
                reading: TrackReading(map: Self.arc, families: families)
            ).map(\.description)
        }
        #expect(
            roles([.house], top: 2) == [
                "opening", "rising, build", "peak, drop", "after, breakdown", "after, drop",
                "ending",
            ])
        #expect(
            roles([.rock], top: 4) == [
                "opening, verse", "rising, verse", "rising, refrain", "rising, verse",
                "peak, refrain", "ending, bridge",
            ])
    }

    /// Three drops: the map's largest at 10 s, the next at 30 s with a rest before it, which
    /// surprises, and a small one at 50 s.
    static let threeDrops: SongMap = {
        var map = SongPlanTests.map(
            duration: 60,
            [
                Part(start: 0, kind: .main, intensity: 0.5),
                Part(start: 10, kind: .drop, intensity: 0.9, dropRank: 1),
                Part(start: 20, kind: .breakdown, intensity: 0.2),
                Part(start: 30, kind: .drop, intensity: 0.9, dropRank: 2),
                Part(start: 40, kind: .breakdown, intensity: 0.2),
                Part(start: 50, kind: .drop, intensity: 0.8, dropRank: 3),
            ])
        (map.sections[1].rise, map.sections[3].rise, map.sections[5].rise) = (0.6, 0.55, 0.3)
        map.sections[3].preDropRestSeconds = 1
        return map
    }()

    /// The largest gesture goes to the event ranked highest by rise and surprise, here the
    /// drop a rest hides, not the map's largest by rise alone, and the strongest material is
    /// held for it; a dance track gives its next two the lesser size, a song, whose kind
    /// counts no drop as an event, gives them the least. Every drop still fires. Fails if
    /// `weight` leaves the rest out (the first drop the largest), or if `budget` gives every
    /// kind `dropGestures` (the song's lesser drops at 0.6).
    @Test func theLargestGestureGoesToTheHighestRankedMoment() {
        func sizes(_ families: [GenreFamily]) -> [Float] {
            SongPlan(map: Self.threeDrops, families: families, phraseBeats: 16).events.map(\.size)
        }
        let least = Score.leastSize
        #expect(sizes([.house]) == [SongPlan.lesserSize, 1, SongPlan.lesserSize])
        #expect(sizes([.rock]) == [least, 1, least])
        #expect(SongPlan(map: Self.threeDrops, families: [], phraseBeats: 16).topSection == 3)
    }

    /// A breakdown, a build from 20 s and the drop at 30 s, with sure bars, and a riser at 21 s
    /// where `riser`.
    static func built(riser: Bool) -> SongMap {
        var map = DirectorPhraseTests.map(
            duration: 40,
            [
                Part(start: 0, kind: .main, intensity: 0.8),
                Part(start: 10, kind: .breakdown, intensity: 0.2),
                Part(start: 20, kind: .build, intensity: 0.5),
                Part(start: 30, kind: .drop, intensity: 0.95, dropRank: 1),
            ]
        ) {
            DirectorPhraseTests.deep(
                grid: $0.beats!, phraseFirstBar: 0, downbeat: 0.9, sections: $0.sections)
        }
        map.deep?.moments =
            riser
            ? [DeepMap.Moment(kind: .riser, seconds: 21, endSeconds: 29, confidence: 0.8)] : []
        return map
    }

    /// A build is prepared from its riser: the preparation rises from 0 at the riser to the
    /// drop, a little each frame, where without one it waits for the last 8 beats. Fails if
    /// `lead` leaves the cue out (no preparation at 22 s).
    @Test func aBuildRisesFromItsRiser() {
        func prepared(_ map: SongMap) -> [(Double, Float)] {
            var plan = SongPlan(map: map, families: [], phraseBeats: 16)
            return (0..<Int(30 * Self.fps)).map { frame in
                let time = Double(frame) / Self.fps
                return (time, plan.advance(to: time, dt: Float(1 / Self.fps), leadBeats: 8).prepare)
            }
        }
        let cued = prepared(Self.built(riser: true))
        let plain = prepared(Self.built(riser: false))
        #expect(cued.filter { $0.0 <= 21 }.allSatisfy { $0.1 == 0 })
        #expect(cued.first { $0.0 >= 22 }!.1 > 0 && plain.first { $0.0 >= 22 }!.1 == 0)
        #expect(cued.last!.1 > 0.95)
        for (last, next) in zip(cued, cued.dropFirst()) {
            #expect(next.1 >= last.1 && next.1 - last.1 < 0.01, "\(next.0)")
        }
    }

    /// What the score changes eases: across the section change into the build and a plan made
    /// again with the deep map's riser mid-build, which moves the preparation's start to it,
    /// 5.5 s back, no value the panel tunes steps faster than the director's fastest, nor the
    /// preparation more than its beat-long ease allows. Fails if the director takes
    /// `planned.prepare` as its build at once (`build.value = build.target`).
    @Test func whatTheScoreChangesEasesAcrossASectionAndAPlanMadeAgain() {
        var first = Self.built(riser: false)
        first.deep = nil
        var director = Director()
        director.startTrack(nil, seed: 3)
        director.useMap(first)
        var frames: [DirectorTests.Frame] = []
        var preparation: [Float] = []
        for frame in 0..<Int(29 * Self.fps) {
            let time = Double(frame) / Self.fps
            if frame == Int(24 * Self.fps) { director.useMap(Self.built(riser: true)) }
            let direction = director.step(
                features: DirectorTests.hard(time), occupancy: nil, dt: Float(1 / Self.fps),
                base: TuningValues(), position: time)
            guard time >= 18 else { continue }
            frames.append(
                DirectorTests.Frame(
                    time: time, direction: direction, beats: 0, beatBegan: false, phraseBeats: 16))
            preparation.append(director.preparation)
        }
        let dt = Float(1 / Self.fps)
        for tune in Tune.allCases where frames[0].direction.value(of: tune) != nil {
            let steepest = DirectorTests.steepest(tune, frames)
            #expect(
                max(steepest.outside, steepest.within) <= DirectorTests.smoothest * dt, "\(tune)")
        }
        #expect(preparation.last! > 0.3)
        let beat = Float(SongPlanTests.beat)
        for (last, next) in zip(preparation, preparation.dropFirst()) {
            #expect(abs(next - last) <= dt / beat + 1e-4)
        }
    }

    /// Forty seconds of hard music in two sections, with sure bars, and `moments`.
    static func ended(_ moments: [DeepMap.Moment]) -> SongMap {
        var map = DirectorPhraseTests.map(
            duration: 40,
            [
                Part(start: 0, kind: .main, intensity: 0.8),
                Part(start: 20, kind: .main, intensity: 0.8),
            ]
        ) {
            DirectorPhraseTests.deep(
                grid: $0.beats!, phraseFirstBar: 0, downbeat: 0.9, sections: $0.sections)
        }
        map.deep?.moments = moments
        return map
    }

    /// The ending is laid from the deep map: a last chord it is sure of, else the start of a
    /// fade, else a quiet outro's fade over the section, else a cut; the wind-down runs from
    /// its start to the end. Fails if `ending(of:)` reads the fade before the last chord, or
    /// leaves the deep map out (both tracks a cut).
    @Test func theEndingIsLaidFromTheFadeAndTheLastChord() {
        func moment(_ kind: DeepMap.Moment.Kind, _ seconds: Double) -> DeepMap.Moment {
            DeepMap.Moment(kind: kind, seconds: seconds, endSeconds: nil, confidence: 0.8)
        }
        let fade = SongPlan(
            map: Self.ended([moment(.fadeStart, 30)]), families: [], phraseBeats: 16)
        #expect(fade.score.ending == .fade(from: 30))
        #expect(abs(fade.windDown(at: 35) - 0.5) < 1e-6 && fade.windDown(at: 29) == 0)
        let chord = Score.ending(of: Self.ended([moment(.fadeStart, 30), moment(.lastChord, 36)]))
        #expect(chord == .lastChord(at: 36))
        #expect(Score.ending(of: Self.ended([])) == .cut)
        #expect(Score.ending(of: Self.arc) == .fade(from: 50))
    }

    /// A plan made again with a fade that began 8 s ago winds the picture down from where it
    /// is: the wind-down eases over a beat, and no value the panel tunes steps faster than the
    /// director's fastest. Fails if `stepWind` takes the plan's wind-down at once.
    @Test func aFadeFoundLateWindsDownEased() {
        var first = Self.ended([])
        first.deep = nil
        var director = Director()
        director.startTrack(nil, seed: 3)
        director.useMap(first)
        var frames: [DirectorTests.Frame] = []
        var wind: [Float] = []
        for frame in 0..<Int(36 * Self.fps) {
            let time = Double(frame) / Self.fps
            if frame == Int(32 * Self.fps) {
                director.useMap(
                    Self.ended([
                        DeepMap.Moment(
                            kind: .fadeStart, seconds: 24, endSeconds: nil, confidence: 0.8)
                    ]))
            }
            let direction = director.step(
                features: DirectorTests.hard(time), occupancy: nil, dt: Float(1 / Self.fps),
                base: TuningValues(), position: time)
            guard time >= 30 else { continue }
            frames.append(
                DirectorTests.Frame(
                    time: time, direction: direction, beats: 0, beatBegan: false, phraseBeats: 16))
            wind.append(director.scoreFollow.wind.value)
        }
        let dt = Float(1 / Self.fps)
        let beat = Float(SongPlanTests.beat)
        for (last, next) in zip(wind, wind.dropFirst()) {
            #expect(abs(next - last) <= dt / beat + 1e-4)
        }
        for tune in Tune.allCases where frames[0].direction.value(of: tune) != nil {
            let steepest = DirectorTests.steepest(tune, frames)
            #expect(
                max(steepest.outside, steepest.within) <= DirectorTests.smoothest * dt, "\(tune)")
        }
        #expect(director.scoreFollow.wind.value > 0.4)
    }

    /// A seek at 3 s to 9 s, the middle of the second section of `sections`: once the position
    /// has settled, the look eases to that section's, drawn from its stream, so two directors
    /// alike but for their other draws change to the same look, once, before the next
    /// section; and the change eases, no value the panel tunes stepping faster than the
    /// director's fastest. Fails if `followSeek` waits for no seek (`sinceSeek` left nil).
    @Test func aSeekEasesToTheSoughtSectionsLook() {
        for seed in 1...3 as ClosedRange<UInt32> {
            var played = Self.played(Self.sections, seed: seed, to: 3)
            var drawn = played
            drawn.random = SeededRandom(seed: seed &+ 1000)
            let changes = played.looks.changes
            var frames: [DirectorTests.Frame] = []
            for frame in Int(3 * Self.fps)..<Int(5.5 * Self.fps) {
                let time = Double(frame) / Self.fps
                let direction = played.step(
                    features: DirectorTests.hard(time), occupancy: nil, dt: Float(1 / Self.fps),
                    base: TuningValues(), position: time + 6)
                _ = drawn.step(
                    features: DirectorTests.hard(time), occupancy: nil, dt: Float(1 / Self.fps),
                    base: TuningValues(), position: time + 6)
                frames.append(
                    DirectorTests.Frame(
                        time: time, direction: direction, beats: 0, beatBegan: false,
                        phraseBeats: 16))
            }
            #expect(played.looks.changes == changes + 1, "seed \(seed)")
            #expect(played.looks.look == drawn.looks.look, "seed \(seed)")
            #expect(played.log.lines.contains { $0.contains("seek: the look of section 2") })
            let dt = Float(1 / Self.fps)
            for tune in Tune.allCases where frames[0].direction.value(of: tune) != nil {
                let steepest = DirectorTests.steepest(tune, Array(frames.dropFirst()))
                #expect(
                    max(steepest.outside, steepest.within) <= DirectorTests.smoothest * dt,
                    "seed \(seed): \(tune)")
            }
        }
    }

    /// A drop the position crosses while nothing is tapped fires nothing, then or once the
    /// music is back, and the log says it was skipped. Fails if `due` skips it silently (the
    /// note left out).
    @Test func aDropCrossedWhileIdleIsSkipped() {
        let map = SongPlanTests.map(
            duration: 20,
            [
                Part(start: 0, kind: .main, intensity: 0.9),
                Part(start: 6, kind: .breakdown, intensity: 0.15),
                Part(start: 12, kind: .drop, intensity: 0.95, dropRank: 1),
            ])
        let run = SongPlanTests.run(seconds: 14, map: map) { time in
            (10...12.5).contains(time) ? .untapped : DirectorTests.hard(time)
        }
        #expect(SongPlanTests.bursts(run).allSatisfy { $0 < 10 })
        #expect(run.director.log.lines.contains { $0.contains("score: drop #1 skipped, idle") })
    }
}
