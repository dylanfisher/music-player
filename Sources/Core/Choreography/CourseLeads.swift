import Analysis

/// How strongly each reading the map has a course of stands in each part of the track, against
/// its own range over the whole (ADR 0504, plan entry 4h): what the answers' budget picks a
/// part's lead voice by. A reading's strength is its course's mean over the seconds of the part
/// it is present in, from 0 at the track's low to 1 at its high, times the share of the part it
/// is present for; one whose range is too narrow to tell (`CourseScale.wide`) stands at
/// `steady`, so a kick that never changes gives way to a line at its top and holds over one
/// that teases. The voice's is its layer's strength, a leading line's its course's mean. A filter that sweeps in the part adds to
/// the acid line's, by the little its reading is trusted (`SweepReading.trust`, ADR 0507). Read when a plan is laid. Values in,
/// values out.
enum CourseLeads {
    /// The answers with a course, the first leading where two stand as strong.
    static let answers: [AnswerBudget.Answer] = [
        .kick, .snare, .tomClap, .hats, .acid, .voice, .line,
    ]
    static let steady: Float = 0.5
    /// The share of a part a reading must be present for to lead it.
    static let leastPresent: Float = 0.25

    /// Each section of `map`'s strengths by `AnswerBudget.Answer`'s order, nil for an answer
    /// with no course or not in the part; nil for a map with no course of its own, as an
    /// older one, whose voice layer alone says nothing of the rest.
    static func strengths(in map: SongMap) -> [[Float?]]? {
        guard let deep = map.deep else { return nil }
        let own = [deep.kick, deep.snare, deep.tomClap, deep.hats, deep.acid]
        guard own.contains(where: { $0 != nil }) else { return nil }
        let courses = zip(answers, own + [map.layers?.voice?.course, nil])
        return map.sections.map { section in
            var strengths = [Float?](repeating: nil, count: AnswerBudget.Answer.allCases.count)
            for (answer, course) in courses {
                strengths[answer.rawValue] = course.flatMap { strength(of: $0, in: section) }
            }
            if let swept = deep.sweep.flatMap({ strength(of: $0, in: section) }) {
                let acid = strengths[AnswerBudget.Answer.acid.rawValue] ?? 0
                strengths[AnswerBudget.Answer.acid.rawValue] =
                    acid + SweepReading.trust * swept * (1 - acid)
            }
            // The line's course says how far it leads already, so its own range says nothing.
            if let lead = deep.lead, strength(of: lead, in: section) != nil {
                strengths[AnswerBudget.Answer.line.rawValue] = lead.mean(
                    from: section.startSeconds, to: section.endSeconds)
            }
            return strengths
        }
    }

    /// The strength of `course` in `section`; nil where it is present for less than
    /// `leastPresent` of it.
    static func strength(of course: Course, in section: SongSection) -> Float? {
        let length = section.endSeconds - section.startSeconds
        let present = course.present.reduce(0) { sum, stretch in
            sum
                + max(
                    min(stretch.endSeconds, section.endSeconds)
                        - max(stretch.startSeconds, section.startSeconds), 0)
        }
        let share = Float(present / max(length, 1e-3))
        guard share >= leastPresent else { return nil }
        // The course is 0 outside its stretches, so its mean over the part is the present
        // seconds' times their share.
        let mean = course.mean(from: section.startSeconds, to: section.endSeconds) / share
        let range = course.range
        let against = min(max((mean - range.low) / max(range.high - range.low, 1e-3), 0), 1)
        return share * (steady + CourseScale.wide(range) * (against - steady))
    }
}
