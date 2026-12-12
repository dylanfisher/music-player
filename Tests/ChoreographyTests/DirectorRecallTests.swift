import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// A section that returns brings back the look of its first hearing (99v-a, ADR 0249), on the
/// hand-built maps of `SongPlanTests` and `DirectorPhraseTests`.
@Suite struct DirectorRecallTests {
    static let beat = SongPlanTests.beat
    /// Where the second and third sections start.
    static let second = 16 * beat
    static let third = 32 * beat

    /// Hard music in three main parts of 16 beats on sure bars, read by the deep map as A B A
    /// at `confidence`, the last a drop when `drop`, which the deep map reads as a fake when
    /// `fake`.
    static func map(confidence: Float = 0.7, drop: Bool = false, fake: Bool = false) -> SongMap {
        var map = DirectorPhraseTests.map(
            duration: 48 * beat,
            [
                SongPlanTests.Part(start: 0, kind: .main, intensity: 0.9),
                SongPlanTests.Part(start: second, kind: .main, intensity: 0.85),
                SongPlanTests.Part(
                    start: third, kind: drop ? .drop : .main, intensity: 0.9,
                    dropRank: drop ? 1 : nil),
            ]
        ) {
            DirectorPhraseTests.deep(
                grid: $0.beats!, phraseFirstBar: 0, downbeat: 0.9, sections: $0.sections,
                letters: [0, 1, 0], confidence: confidence)
        }
        if fake { map.deep?.drops = [DeepMap.DropReading(section: 2, seconds: third, fake: 0.9)] }
        return map
    }

    /// One change of look as it played.
    struct Change: Equatable {
        var seconds: Double
        var reason: String
        var look: Look
    }

    /// `map` played from its start a second into its third section with `seed`: each change
    /// of look, the look showing as the second section's came due, and the director.
    static func play(_ map: SongMap, seed: UInt32 = 1) -> (
        changes: [Change], first: Look, director: Director
    ) {
        let fps = 20.0
        var director = DirectorPhraseTests.director(map, seed: seed, at: 0)
        var changes: [Change] = []
        var first = director.looks.look
        var count = director.looks.changes
        for index in 1...Int((third + 1) * fps) {
            let time = Double(index) / fps
            if time <= second { first = director.looks.look }
            _ = director.step(
                features: DirectorTests.hard(time), occupancy: nil, dt: Float(1 / fps),
                base: TuningValues(), position: time)
            if director.looks.changes != count {
                changes.append(
                    Change(
                        seconds: time, reason: director.looks.lastReason.rawValue,
                        look: director.looks.look))
            }
            count = director.looks.changes
        }
        return (changes, first, director)
    }

    /// The change at `seconds`, within a frame.
    static func change(at seconds: Double, in changes: [Change]) -> Change? {
        changes.first { abs($0.seconds - seconds) <= 1.0 / 20 + 1e-9 }
    }

    /// A B A: the third section brings back the look the first showed as it ended, its
    /// formation, as a recall; the second, heard first, gets a section's new look, and the
    /// first's look is kept. Fails with `changeSectionLook` always changing for `.section`.
    @Test func aReturningSectionRecallsTheLookOfItsFirstHearing() throws {
        let played = Self.play(Self.map())
        let back = try #require(
            Self.change(at: Self.third, in: played.changes), "\(played.changes)")
        #expect(back.reason == "recall", "\(played.changes)")
        #expect(back.look.formation == played.first.formation, "\(back) after \(played.first)")
        #expect(played.director.recall.looks[0] == played.first)
    }

    /// A first hearing records its look and recalls nothing: the second section's change is a
    /// section's. Fails with a root taken from any earlier section, not one of its letter.
    @Test func aFirstHearingRecordsAndRecallsNothing() throws {
        let played = Self.play(Self.map())
        let first = try #require(
            Self.change(at: Self.second, in: played.changes), "\(played.changes)")
        #expect(first.reason == "section", "\(played.changes)")
        #expect(played.director.recall.looks[1] != nil)
    }

    /// Under `leastReturn`, with no `returnOf` agreeing, the third section gets a new look.
    /// Fails with the gate on `letterConfidence` gone.
    @Test func aSectionUnderTheGateRecallsNothing() {
        let played = Self.play(Self.map(confidence: 0.2))
        #expect(!played.changes.contains { $0.reason == "recall" }, "\(played.changes)")
        #expect(Self.change(at: Self.third, in: played.changes)?.reason == "section")
    }

    /// A drop's section keeps its drop's look, a fake drop's keeps the look it had, and a
    /// takeover is never kept to come back. Fails with `opensWithDrop` gone from the section's
    /// change (the fake recalls), or the takeover's check gone from `LookRecall.step`.
    @Test func aDropATakeoverAndAFakeKeepTheirOwnRules() {
        for map in [Self.map(drop: true), Self.map(drop: true, fake: true)] {
            let played = Self.play(map)
            #expect(!played.changes.contains { $0.reason == "recall" }, "\(played.changes)")
        }
        var recall = LookRecall()
        var takeover = Look.start
        takeover.formation = .takeover
        recall.step(due: nil, sought: true, position: 0, look: .start)
        recall.step(due: 1, sought: false, position: 10, look: takeover)
        #expect(recall.looks[0] == nil)
    }

    /// A new track starts with no looks kept, and a seek's section keeps none. Fails with
    /// `startTrack` keeping `recall`, or a seek leaving the section it left playing.
    @Test func aNewTrackAndASeekForgetTheLooks() {
        var director = Self.play(Self.map()).director
        #expect(!director.recall.looks.isEmpty)
        director.startTrack(nil, seed: 1)
        #expect(director.recall.looks.isEmpty)
        var recall = LookRecall()
        recall.step(due: nil, sought: true, position: 0, look: .start)
        recall.step(due: 1, sought: false, position: 10, look: .start)
        recall.step(due: nil, sought: true, position: 30, look: .start)
        recall.step(due: 4, sought: false, position: 31, look: .start)
        #expect(Array(recall.looks.keys) == [0])
    }

    /// The same seed and map recall the same looks. Fails with the recall's moved axis drawn
    /// from `Float.random` rather than the director's draws.
    @Test func theSameSeedAndMapGiveTheSameRecalls() {
        let map = Self.map()
        let recalls = (0..<2).map { _ in Self.play(map, seed: 3).changes }
        #expect(recalls[0].contains { $0.reason == "recall" }, "\(recalls[0])")
        #expect(recalls[0] == recalls[1])
    }

    /// A recall keeps the recalled look's formation and moves exactly one of its other axes,
    /// off the recalled look's own pick, not the look it leaves; the same seed, the same look.
    /// Fails with the axis picked off the look it leaves (`picks.look` not set).
    @Test func aRecallMovesOneAxisOfTheLookItBringsBack() {
        let traits = TrackCharacter.Traits(hardness: 0.9, pace: 0.7, drops: 0.5, calm: 0.1)
        let recalled = Look(
            formation: .lattice, palette: .tracer, law: .even, camera: .above,
            arrangement: .ring, orbs: 6)
        func recall(_ seed: UInt32) -> Look {
            var looks = LookDirector()
            var random = SeededRandom(seed: seed)
            return looks.change(
                .recall, traits: traits, fixed: nil, over: 1, recalling: recalled, random: &random)
        }
        for seed in UInt32(0)..<50 {
            let look = recall(seed)
            let moved = [
                look.palette != recalled.palette, look.camera != recalled.camera,
                look.law != recalled.law,
                look.arrangement != recalled.arrangement || look.orbs != recalled.orbs,
            ].filter { $0 }.count
            #expect(look.formation == recalled.formation && moved == 1, "seed \(seed): \(look)")
            #expect(recall(seed) == look)
        }
    }

    /// A section's root is the first earlier section of its letter, where the letter differs
    /// from the section's before, is sure from `leastReturn` or agrees with `returnOf`, and isn't
    /// the track's ground; read where the deep map places each section. Fails with any one of
    /// those checks gone, or the deep map's sections read by the plan's index.
    @Test func aRootIsAnEarlierSectionOfTheLetterPastTheGates() {
        let map = SongPlanTests.map(
            duration: 40,
            [0, 10, 20, 30].map { SongPlanTests.Part(start: $0, kind: .main, intensity: 0.8) })
        let starts = map.sections.map(\.startSeconds)
        func roots(
            _ letters: [Int], confidence: Float = 0.7, returnOf: Int? = nil,
            deep sections: [SongSection]? = nil
        ) -> [Int?] {
            var plan = map.sections
            plan[2].returnOf = returnOf
            let deep = DirectorPhraseTests.deep(
                grid: map.beats!, phraseFirstBar: 0, downbeat: 0.9,
                sections: sections ?? map.sections, letters: letters, confidence: confidence)
            return SongPlan.roots(of: plan, at: starts, deep: deep)
        }
        #expect(roots([0, 1, 0, 2]) == [nil, nil, 0, nil])
        #expect(roots([0, 1, 0, 2], confidence: 0.2) == [nil, nil, nil, nil])
        #expect(roots([0, 1, 0, 2], confidence: 0.2, returnOf: 0) == [nil, nil, 0, nil])
        #expect(roots([0, 1, 0, 2], confidence: 0.2, returnOf: 1) == [nil, nil, nil, nil])
        #expect(roots([0, 0, 1, 2]) == [nil, nil, nil, nil])
        #expect(roots([0, 1, 0, 0]) == [nil, nil, nil, nil])
        #expect(SongPlan.roots(of: map.sections, at: starts, deep: nil) == [nil, nil, nil, nil])
        // Three deep sections, the second holding the plan's second and third.
        var deep = Array(map.sections.prefix(3))
        (deep[1].endSeconds, deep[2].startSeconds, deep[2].endSeconds) = (30, 30, 40)
        #expect(roots([0, 1, 0], deep: deep) == [nil, nil, nil, 0])
    }
}
