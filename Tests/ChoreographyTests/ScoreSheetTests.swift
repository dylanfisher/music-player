import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// The score as the corpus's reading sheet prints it (ADR 0274, 0347), on a hand-built map.
@Suite(.largeStack) struct ScoreSheetTests {
    /// The sheet of a dance track's arc names the gestures granted, the build each drop is
    /// prepared from, the ending, and a line a section with its role and leads and the
    /// owner's marks that fall in it, none where none do. Fails if a section's marks are
    /// taken from the whole track (`within` not filtered by the section): every line lists
    /// every mark.
    @Test func theSheetPrintsTheScoreBesideTheMarks() {
        let plan = SongPlan(
            map: SongScoreTests.arc, families: [.house], phraseBeats: 16, seed: 7)
        let lines = plan.scoreSheet(marks: [45, 21, 5]).split(separator: "\n").map(String.init)
        #expect(lines[0].hasPrefix("read as dance"), "\(lines)")
        #expect(
            lines.contains {
                $0.hasPrefix("drop #1 at 0:2") && $0.contains("section 3: the largest gesture")
                    && $0.contains("built up over a build of 10.0 s")
            }, "\(lines)")
        #expect(lines.contains { $0.hasPrefix("drop #2") && $0.contains("a large gesture") })
        #expect(lines.contains { $0.hasPrefix("ending: ") })
        let sections = lines.filter { $0.contains("; leads hue ") }
        #expect(sections.count == 6, "\(lines)")
        #expect(sections[0].hasSuffix("marks 0:05.0"), "\(sections[0])")
        #expect(sections[1].hasSuffix("; no marks"), "\(sections[1])")
        #expect(sections[2].contains("peak, drop") && sections[2].hasSuffix("marks 0:21.0"))
        #expect(sections[4].hasSuffix("marks 0:45.0"), "\(sections[4])")
    }
}
