import Foundation
import Testing

@testable import VisualizerCorpus

/// The scorecard's bands, its baseline and what a run prints (ADR 0273).
struct ScorecardTests {
    @Test func aPlantedFigureOutsideItsBandIsFlagged() {
        let row: Scorecard.Row = ["bursts a minute": 0.5, "hard-beat share": 0]
        let calm = ScorecardReport.findings(
            ["calm": row], characters: ["calm": .calm], definitions: Scorecard.director,
            baseline: nil)
        #expect(calm.map(\.figure) == ["bursts a minute"])
        #expect(calm.first?.kind == .outOfBand)
        // The same figure is inside a hard track's band (rule 6).
        let hard = ScorecardReport.findings(
            ["hard": row], characters: ["hard": .hard], definitions: Scorecard.director,
            baseline: nil)
        #expect(hard.isEmpty)
    }

    @Test func aFigureMovesOnlyPastItsNoiseFloor() {
        let stored = ScorecardBaseline(
            recorded: "2026-12-10", commit: "test",
            tracks: [
                "t": ScorecardBaseline.Track(
                    figures: ["looks a minute": 2, "comets a minute": 1, "showings": 4],
                    rerun: ["looks a minute": 0], seeds: ["looks a minute": 0.5])
            ])
        let findings = ScorecardReport.findings(
            ["t": ["looks a minute": 2.4, "comets a minute": 1.2, "cuts a minute": 1]],
            characters: ["t": .mixed], definitions: Scorecard.director, baseline: stored)
        #expect(
            findings.map { "\($0.figure) \($0.kind.rawValue)" }.sorted() == [
                "comets a minute moved", "cuts a minute appeared", "showings vanished",
            ])
    }

    @Test func gapsAreNamedNotScored() {
        let gaps = Scorecard.director.filter { $0.gap != nil }.map(\.name)
        #expect(gaps.contains("cast"))
        #expect(
            ScorecardReport.findings(
                ["t": [:]], characters: ["t": .calm], definitions: Scorecard.director,
                baseline: nil
            ).isEmpty)
    }

    @Test func theCorrelationOfAFollowerIsHigh() {
        let x = (0..<200).map { sin(Double($0) / 10) }
        #expect(Scorecard.correlation(x, x.map { 2 * $0 + 1 }) > 0.999)
        #expect(Scorecard.correlation(x, x.map { _ in 3 }) == 0)
    }
}
