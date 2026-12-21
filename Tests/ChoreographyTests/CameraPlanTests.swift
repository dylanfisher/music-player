import Foundation
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography

/// The camera's score (99v2e, ADR 0343): each section's pattern and sizes from its role,
/// laid with the score.
@Suite struct CameraPlanTests {
    typealias Role = Score.Role

    /// A score of sections starting at `starts`, in `roles`, returning to `roots`, its streams
    /// from `seed`, ending `ending`.
    static func score(
        starts: [Double], roles: [Role], roots: [Int?]? = nil, seed: UInt32 = 1,
        ending: Score.Ending = .cut
    ) -> Score {
        Score(
            starts: starts, looks: nil, roots: roots ?? roles.map { _ in nil },
            streams: starts.map { Score.stream(seed: seed, start: $0) }, events: [], fakes: [],
            bassReturns: [],
            roles: roles, ending: ending, leads: roles.map { _ in LeadVoice.Picks() })
    }

    /// An arc of six sections 30 s apart: an opening, a rise, a breakdown, the top, one after
    /// it and an outro.
    static let arc: [Role] = [
        Role(arc: .opening), Role(arc: .rising), Role(arc: .rising, part: .breakdown),
        Role(arc: .peak), Role(arc: .after), Role(arc: .ending),
    ]
    static let starts: [Double] = [0, 30, 60, 90, 120, 150]

    /// Held back, then opened: before the top section the cuts land on the full and close
    /// sizes, never far, which on a shape's look is haze; the opening takes every four beats,
    /// the breakdown holds; the top opens to far as well and draws among the busiest, and the
    /// section after it never takes the top's pattern, over 40 seeds. Mutations: no sizes held back
    /// fails; far and full held back fails; the section after drawing from its whole family
    /// fails.
    @Test func theArcHoldsBackThenOpens() {
        var afterTook: Set<String> = []
        for seed in UInt32(1)...40 {
            let plan = CameraPlan.lay(
                score: Self.score(starts: Self.starts, roles: Self.arc, seed: seed),
                beatSeconds: 0.5)
            let sections = plan.sections
            #expect(sections[0].pattern == .everyFourBeats)
            #expect(sections[2].pattern == nil, "the breakdown holds")
            // Full and close, never far (ADR 0502); before it, full alone.
            for index in 0..<3 { #expect(sections[index].sizes == [.full, .close], "\(index)") }
            #expect(sections[3].sizes.contains(.close))
            #expect(CameraPlan.families[.peak]!.contains(sections[3].pattern!))
            #expect(sections[4].pattern != sections[3].pattern, "seed \(seed): \(sections)")
            afterTook.insert("\(sections[4].pattern!)")
        }
        #expect(afterTook.count >= 2, "the section after drew \(afterTook)")
    }

    /// A section that returns to an earlier one takes its first showing's pattern, its sizes a
    /// step closer, over 20 seeds. Mutation: a return drawn as a new section fails.
    @Test func aReturnBringsItsFirstShowingBackACloser() {
        let roles = [
            Role(arc: .opening), Role(arc: .rising, part: .refrain), Role(arc: .peak),
            Role(arc: .after, part: .refrain),
        ]
        for seed in UInt32(1)...20 {
            let plan = CameraPlan.lay(
                score: Self.score(
                    starts: [0, 30, 60, 90], roles: roles, roots: [nil, nil, nil, 1], seed: seed),
                beatSeconds: 0.5)
            #expect(plan.sections[3].pattern == plan.sections[1].pattern, "seed \(seed)")
            #expect(plan.sections[3].sizes == [.close], "seed \(seed)")
        }
    }

    /// A section of 16 bars or more whose next changes pattern ends on a fill, read only in
    /// its last phrase; a short one doesn't. Mutation: the fill without the length's bound
    /// fails the short section.
    @Test func aLongSectionEndsOnAFillBeforeAChange() {
        // At 0.5 s a beat a bar is 2 s: the opening lasts 32 s, 16 bars; the rise 10 s.
        let roles = [Role(arc: .opening), Role(arc: .rising), Role(arc: .peak)]
        for seed in UInt32(1)...20 {
            let plan = CameraPlan.lay(
                score: Self.score(starts: [0, 32, 42], roles: roles, seed: seed),
                beatSeconds: 0.5)
            let changes = plan.sections[1].pattern != plan.sections[0].pattern
            #expect(plan.sections[0].fills == changes, "seed \(seed): \(plan.sections)")
            #expect(!plan.sections[1].fills, "seed \(seed): a short section filled")
            #expect(!plan.pick(at: 20, phraseSeconds: 8).fills)
            #expect(plan.pick(at: 25, phraseSeconds: 8).fills == changes)
        }
    }

    /// A fade pulls the camera out to far with the wind-down; after a last chord the camera
    /// holds; a cut does neither. Mutations: the pull on every ending fails the cut; no hold
    /// after the chord fails.
    @Test func theEndingPullsOutOrHolds() {
        func plan(_ ending: Score.Ending) -> CameraPlan {
            CameraPlan.lay(
                score: Self.score(starts: Self.starts, roles: Self.arc, ending: ending),
                beatSeconds: 0.5)
        }
        #expect(plan(.fade(from: 150)).pull(wind: 0.5) == 0.5)
        #expect(plan(.cut).pull(wind: 0.5) == 0)
        let chord = plan(.lastChord(at: 170))
        #expect(chord.pick(at: 165, phraseSeconds: 8).pattern != nil)
        #expect(chord.pick(at: 171, phraseSeconds: 8).pattern == nil)
    }

    /// The plan laid from a generated map's score: the same seed lays the same plan, and
    /// another seed lays another somewhere over 10 seeds. Mutation: the sections' streams from
    /// the salt alone, not the score's, fails.
    @Test func theSameSeedLaysTheSamePlan() {
        typealias Part = SongPlanTests.Part
        let map = SongPlanTests.map(
            duration: 240,
            (0..<8).map {
                Part(start: Double($0) * 30, kind: .main, intensity: 0.5 + 0.05 * Float($0))
            })
        let reading = TrackReading(map: map, families: [.house])
        func plan(_ seed: UInt32) -> CameraPlan {
            CameraPlan.lay(
                score: Score.lay(map: map, reading: reading, dropLed: false, seed: seed),
                beatSeconds: 0.5)
        }
        #expect(plan(7) == plan(7))
        #expect((1...10 as ClosedRange<UInt32>).contains { plan($0) != plan(7) })
    }

    /// Wired into the cuts: with a plan's pick each sequence takes its pattern and each cut
    /// lands on its sizes, while a shape shows; a pick that holds starts none. Mutation: the
    /// cuts ignoring the pick fails.
    @Test func theCutsTakeThePlansPick() {
        for pattern in [CameraCuts.Pattern.creep, .stutterSnap] {
            var cuts = CameraCuts(seed: 5)
            var started = 0
            for index in 0..<(128 * CameraTierTests.framesPerBeat) {
                var moment = CameraTierTests.moment(
                    index, hardness: 0.9, calm: 0.1, sectionBeats: 16, formation: .torus)
                moment.planned = CameraPlan.Pick(
                    pattern: pattern, sizes: [.far, .full], fills: false)
                let frame = cuts.step(dt: CameraTierTests.dt, moment: moment, rate: 1)
                if let sequence = cuts.activeSequence {
                    #expect(sequence.pattern == pattern)
                    started += 1
                }
                if frame.cut { #expect([.far, .full].contains(cuts.shot.size)) }
            }
            #expect(started > 0, "no sequence started")
        }
        var cuts = CameraCuts(seed: 5)
        for index in 0..<(128 * CameraTierTests.framesPerBeat) {
            var moment = CameraTierTests.moment(index, hardness: 0.9, calm: 0.1, sectionBeats: 16)
            moment.planned = CameraPlan.Pick(pattern: nil, sizes: [.full], fills: false)
            _ = cuts.step(dt: CameraTierTests.dt, moment: moment, rate: 1)
            #expect(cuts.activeSequence == nil)
        }
    }

    /// The rise may take the nudge and flip (ADR 0466): over 40 seeds some rising sections
    /// draw it and some don't, and with the plan's pick on it hard music plays it while medium
    /// and calm music start no sequence (its steps: `CameraCutsTests`). Mutation: the rise's
    /// family without it fails.
    @Test func theRiseMayTakeTheNudgeAndFlip() {
        var drawn = 0
        for seed in UInt32(1)...40 {
            let plan = CameraPlan.lay(
                score: Self.score(starts: Self.starts, roles: Self.arc, seed: seed),
                beatSeconds: 0.5)
            if plan.sections[1].pattern == .nudgeAndFlip { drawn += 1 }
        }
        #expect(drawn > 0 && drawn < 40, "the rise drew it on \(drawn) of 40 seeds")
        for (hardness, calm, plays) in [
            (Float(0.9), Float(0.1), true), (0.45, 0.1, false),
            (0.2, 0.8, false),
        ] {
            var cuts = CameraCuts(seed: 5)
            var played = 0
            for index in 0..<(128 * CameraTierTests.framesPerBeat) {
                var moment = CameraTierTests.moment(
                    index, hardness: hardness, calm: calm, sectionBeats: 16, formation: .torus)
                moment.planned = CameraPlan.Pick(
                    pattern: .nudgeAndFlip, sizes: CameraShot.cutSizes, fills: false)
                _ = cuts.step(dt: CameraTierTests.dt, moment: moment, rate: 1)
                if let sequence = cuts.activeSequence {
                    #expect(sequence.pattern == .nudgeAndFlip)
                    played += 1
                }
            }
            #expect((played > 0) == plays, "hardness \(hardness), calm \(calm): \(played)")
        }
    }

    /// Under Praised Leanings (ADR 0502) the rise and the section after the top draw the
    /// nudge and flip more often than without, over 200 seeds. Fails with it once in each.
    @Test func theNudgeAndFlipComesMoreOften() {
        func drawn(leanings: Bool) -> Int {
            (UInt32(1)...200).reduce(0) { count, seed in
                let plan = CameraPlan.lay(
                    score: Self.score(starts: Self.starts, roles: Self.arc, seed: seed),
                    beatSeconds: 0.5, leanings: leanings)
                return count + [1, 4].filter { plan.sections[$0].pattern == .nudgeAndFlip }.count
            }
        }
        let (before, after) = (drawn(leanings: false), drawn(leanings: true))
        #expect(Float(after) > 1.3 * Float(before) && before > 0, "\(before) to \(after)")
    }

    /// Through the director: on a map of hard music, every sequence the cuts start takes the
    /// pattern the plan laid for where the track is, or the fill in a section's last phrase.
    /// Mutation: the director passing no pick fails.
    @Test(.largeStack) func theDirectorsCutsFollowThePlan() throws {
        typealias Part = SongPlanTests.Part
        let map = SongPlanTests.map(
            duration: 90,
            [
                Part(start: 0, kind: .main, intensity: 0.7),
                Part(start: 30, kind: .main, intensity: 0.95),
                Part(start: 60, kind: .main, intensity: 0.8),
            ])
        var director = SongScoreTests.played(map, seed: 3, to: 0)
        let plan = try #require(director.plan?.camera)
        var started = 0
        var running = false
        for index in 0..<Int(90 * SongScoreTests.fps) {
            let time = Double(index) / SongScoreTests.fps
            SongScoreTests.step(&director, at: time)
            let sequence = director.cuts.activeSequence
            if let sequence, !running {
                started += 1
                let pick = plan.pick(at: time, phraseSeconds: 16 * SongPlanTests.beat)
                #expect(
                    sequence.pattern == pick.pattern || pick.fills,
                    "\(time) s: \(sequence.pattern), the plan's \(pick)")
            }
            running = sequence != nil
        }
        #expect(started > 0, "no sequence started")
    }

    /// While the plan holds, the push between cuts lets go as it came in: hard music with no
    /// beat to cut on closes in for 20 s, then over 10 s of a hold the camera stands back.
    /// Mutation: the push going on through the hold fails.
    @Test func aHoldLetsThePushGo() {
        var cuts = CameraCuts(seed: 2)
        func run(seconds: Float, pattern: CameraCuts.Pattern?) -> Float {
            var moment = CameraCuts.Moment(hardness: 0.9, calm: 0.1)
            moment.planned = CameraPlan.Pick(pattern: pattern, sizes: [.full], fills: false)
            var distance: Float = 0
            for _ in 0..<Int(seconds * 60) {
                distance = cuts.step(dt: 1 / 60, moment: moment, rate: 1).distance
            }
            return distance
        }
        let pushed = run(seconds: 20, pattern: .everyFourBeats)
        let held = run(seconds: 10, pattern: nil)
        #expect(held > pushed + 0.03, "\(pushed) to \(held)")
    }
}
