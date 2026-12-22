import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// The answers' budget picking a part's lead by the map's courses (ADR 0504), on written
/// courses over a map of three parts of 40 s.
@Suite(.largeStack) struct CourseLeadsTests {
    typealias Answer = AnswerBudget.Answer

    /// Three quiet parts under a steady kick: an acid line teasing in the first and at its top
    /// in the second, and a voice in the third.
    static let map: SongMap = {
        var map = SongFollowerTests.deepened(
            SongPlanTests.map(
                duration: 120,
                [0, 40, 80].map {
                    SongPlanTests.Part(start: $0, kind: .main, intensity: 0.1)
                }))
        map.deep?.kick = CourseScaleTests.course(120) { _ in 0.25 }
        map.deep?.acid = CourseScaleTests.course(120) { $0 < 40 ? 0.2 : $0 < 80 ? 0.9 : 0 }
        map.layers = SoundLayers(
            voice: SoundLayers.Layer(
                reader: .musicUnderstanding,
                strength: Data((0..<120).map { $0 < 80 ? 40 : $0 < 90 ? 100 : 230 }),
                present: [SoundLayers.Stretch(startSeconds: 80, endSeconds: 120)]))
        return map
    }()

    /// The budget after 6 s of each part of `courses` in turn, `sounding` in all of them.
    static func leads(
        _ courses: [[Float?]]?, sounding: [Answer], loudness: Float = 0, drumsLead: Float = 0
    ) -> [Answer?] {
        var budget = AnswerBudget()
        var wants = [Float](repeating: 0, count: Answer.allCases.count)
        for answer in sounding { wants[answer.rawValue] = 1 }
        return (0..<3).map { part in
            for _ in 0..<360 {
                budget.step(
                    energy: 0.1, wants: wants, section: part, lever: 1, beat: 0.5, dt: 1.0 / 60,
                    loudness: loudness, drumsLead: drumsLead, courses: courses?[part])
            }
            return budget.lead
        }
    }

    /// The kick leads while the acid line teases, the line at its top, and the voice where it
    /// sings: each strongest against its own range there. Fails if the kick leads wherever it
    /// sounds, or the strengths aren't taken against each reading's range.
    @Test func thePartsLeadIsTheReadingStrongestInIt() throws {
        let courses = try #require(CourseLeads.strengths(in: Self.map))
        #expect(
            Self.leads(courses, sounding: [.kick, .acid, .voice]) == [.kick, .acid, .voice],
            "\(courses)")
        // Only what sounds may lead.
        #expect(Self.leads(courses, sounding: [.kick]) == [.kick, .kick, .kick])
        // The line, a few bars late into the part it is strongest in, takes the lead then.
        var budget = AnswerBudget()
        var wants = [Float](repeating: 0, count: Answer.allCases.count)
        wants[Answer.kick.rawValue] = 1
        for frame in 0..<900 {
            if frame == 600 { wants[Answer.acid.rawValue] = 1 }
            budget.step(
                energy: 0.1, wants: wants, section: 1, lever: 1, beat: 0.5, dt: 1.0 / 60,
                courses: courses[1])
            if frame == 599 { #expect(budget.lead == .kick) }
        }
        #expect(budget.lead == .acid)
        let plan = SongPlan(map: Self.map, families: [], phraseBeats: 16)
        #expect(plan.courseLeads == courses)
    }

    /// A loud part, or one whose drums are its most present thing, is led by its drums whatever
    /// the line does, and a drum coming in takes the lead, as before the courses (round 9).
    @Test func theDrumsStillLeadLoudPartsAndComingIn() throws {
        let courses = try #require(CourseLeads.strengths(in: Self.map))
        let all: [Answer] = [.kick, .acid, .voice]
        #expect(Self.leads(courses, sounding: all, loudness: 1) == [.kick, .kick, .kick])
        #expect(Self.leads(courses, sounding: all, drumsLead: 1) == [.kick, .kick, .kick])
        var budget = AnswerBudget()
        var wants = [Float](repeating: 0, count: Answer.allCases.count)
        wants[Answer.acid.rawValue] = 1
        for frame in 0..<900 {
            if frame == 600 { wants[Answer.tomClap.rawValue] = 1 }
            budget.step(
                energy: 0.1, wants: wants, section: 1, lever: 1, beat: 0.5, dt: 1.0 / 60,
                courses: courses[1])
            if frame == 599 { #expect(budget.lead == .acid) }
        }
        #expect(budget.lead == .tomClap)
    }

    /// With no course of the map's own the lead is the one it was: none is read from a voice
    /// layer alone, the hats and the voice never lead, and the hats' share is the light's
    /// exactly. A map arriving mid-part moves no share at once.
    @Test func withNoCourseTheBudgetIsAsBefore() throws {
        var bare = Self.map
        bare.deep?.kick = nil
        bare.deep?.acid = nil
        #expect(CourseLeads.strengths(in: bare) == nil)
        #expect(CourseLeads.strengths(in: SongPlanTests.dropMap) == nil)
        #expect(Self.leads(nil, sounding: [.kick, .acid, .voice, .hats]) == [.kick, .kick, .kick])
        #expect(Self.leads(nil, sounding: [.acid, .voice, .hats]) == [.acid, .acid, .acid])
        let courses = try #require(CourseLeads.strengths(in: Self.map))
        var budget = AnswerBudget()
        var wants = [Float](repeating: 0, count: Answer.allCases.count)
        for answer: Answer in [.kick, .acid] { wants[answer.rawValue] = 1 }
        let most =
            SongCues.share(1.0 / 60, AnswerBudget.leastEaseSeconds / AnswerBudget.riseShare) + 1e-6
        var last = budget.shares
        for frame in 0..<1200 {
            let mapped = frame >= 600
            budget.step(
                energy: 0.1, wants: wants, section: mapped ? 1 : nil, lever: 1, beat: 0.5,
                dt: 1.0 / 60, courses: mapped ? courses[1] : nil)
            #expect(zip(budget.shares, last).allSatisfy { abs($0 - $1) <= most })
            #expect(budget.share(.hats) == budget.share(.light))
            last = budget.shares
        }
        #expect(budget.lead == .acid && budget.share(.acid) > 0.99)
    }
}
