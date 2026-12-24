import Foundation
import Testing
import simd

@testable import Analysis
@testable import Choreography

/// The flock's part for the line that leads (`LeadPart`, ADR 0557), on a written map and melody.
@Suite(.largeStack) struct LeadPartTests {
    static let fps = 60.0

    /// 60 s of one part, a line leading from 20 s to 50 s.
    static let map: SongMap = {
        var map = SongFollowerTests.deepened(
            SongPlanTests.map(
                duration: 60, [SongPlanTests.Part(start: 0, kind: .main, intensity: 0.5)]))
        map.deep?.lead = CourseScaleTests.course(60) { (20..<50).contains($0) ? 0.9 : 0 }
        return map
    }()

    /// The melody at `seconds`, every 4 s: a note held for 2 s, one of 0.4 s eight semitones up, and a rest.
    static func melody(_ seconds: Double) -> MelodyReading {
        let at = seconds.truncatingRemainder(dividingBy: 4)
        return at < 2
            ? MelodyReading(key: 60, confidence: 0.8)
            : at < 2.4 ? MelodyReading(key: 68, confidence: 0.8) : .none
    }

    static func direct(_ lever: Double, seed: UInt32 = 3, map: SongMap? = Self.map) -> [Direction] {
        var director = Director()
        director.startTrack(nil, seed: seed)
        if let map { director.useMap(map) }
        var base = TuningValues()
        base[.leadLine] = lever
        return (0..<Int(50 * fps)).map { frame in
            let seconds = Double(frame) / fps
            var features = LiveFeatures(
                bands: SIMD16(repeating: 0.4), level: 0.6, onsets: .zero, isTapped: true)
            features.melody = melody(seconds)
            return director.step(
                features: features, occupancy: nil, dt: Float(1 / fps), base: base,
                position: map == nil ? nil : seconds)
        }
    }

    /// Where the map says a line leads, the part comes in on its notes, longer on the held one,
    /// higher on the high one, and lets go in the rests; elsewhere, with no map and at Lead Line 0
    /// there is none.
    @Test func thePartFollowsTheLinesPhrases() {
        let run = Self.direct(1)
        func part(_ seconds: Double) -> LeadPart.Frame { run[Int(seconds * Self.fps)].leadPart }
        #expect((0..<19).allSatisfy { part(Double($0)).hold == 0 })
        let (held, start, high, rest) = (part(37.9), part(36.3), part(38.38), part(39.9))
        #expect(held.hold > 0.2, "\(held)")
        #expect(held.length > start.length + 0.1, "\(start) \(held)")
        #expect(high.lifts[1] > held.lifts[1] + 0.3, "\(held) \(high)")
        #expect(high.lifts[0] > high.lifts[7], "\(high)")
        #expect(rest.hold < 0.15 * held.hold, "\(rest)")
        #expect(Self.direct(0).allSatisfy { $0.leadPart == LeadPart.Frame() })
        #expect(Self.direct(1, map: nil).allSatisfy { $0.leadPart.hold == 0 })
    }

    /// Each track draws its own: sides, lengths and strengths differ from seed to seed.
    @Test func eachTrackDrawsItsOwn() {
        let parts = (1...6).map { Self.direct(1, seed: $0)[Int(37.9 * Self.fps)].leadPart }
        #expect(Set(parts.map { $0.way.x > 0 }).count == 2, "\(parts)")
        #expect(parts.map(\.hold).max()! > 1.3 * parts.map(\.hold).min()!, "\(parts)")
    }

    /// The other answers leave a leading line room in a part that holds nothing back otherwise.
    @Test func theOthersLeaveTheLineRoom() {
        func budget(line: Float) -> AnswerBudget {
            var budget = AnswerBudget()
            var wants = [Float](repeating: 0, count: AnswerBudget.Answer.allCases.count)
            for answer in [AnswerBudget.Answer.swell, .line] { wants[answer.rawValue] = 1 }
            var courses = [Float?](repeating: nil, count: wants.count)
            courses[AnswerBudget.Answer.line.rawValue] = 0.8
            for _ in 0..<600 {
                budget.step(
                    energy: 1, wants: wants, section: 0, lever: 1, beat: 0.5, dt: 1 / 60,
                    courses: courses, line: line)
            }
            return budget
        }
        #expect(budget(line: 0).shares.allSatisfy { $0 == 1 })
        let given = budget(line: 1)
        #expect(given.lead == .line && given.share(.line) == 1, "\(given.shares)")
        #expect(given.share(.swell) < 0.75 && given.share(.swell) > 0.5, "\(given.shares)")
    }
}
