import Testing

@testable import VisualizerCorpus

/// The voice detector's measure (99w2c, ADR 0323) on a generated timeline with known spans.
struct VocalMeasureTests {
    /// Ten seconds at 10 frames a second, sung from 2 to 6 s. The detector reads the voice
    /// from 3 to 6 s, a false alarm from 7 to 8 s, and a 0.2 s spike at 9 s the median removes.
    /// Fails if the median is left out (`width:` made 1): the spike counts as a false alarm.
    @Test func theFiguresCountTheFramesAgainstTheSpans() throws {
        let rate = 10.0
        let confidences: [Float] = (0..<100).map { frame in
            let seconds = Double(frame) / rate
            if seconds >= 3 && seconds < 6 { return 0.8 }
            if seconds >= 7 && seconds < 8 { return 0.7 }
            if seconds >= 9 && seconds < 9.2 { return 0.9 }
            return 0.1
        }
        let spans = try VocalMeasure.spans("09\t2\t6\n15\n")
        #expect(spans["09"] == [VocalMeasure.Span(start: 2, end: 6)])
        #expect(spans["15"] == [])
        let f = VocalMeasure.figures(confidences, framesPerSecond: rate, spans: spans["09"]!)
        #expect(f.truePositives == 30 && f.falseNegatives == 10)
        #expect(f.falsePositives == 10 && f.unvoicedFrames == 60)
        #expect(f.right == 80)
        #expect(f.recall == 0.75 && f.precision == 0.75)
        #expect(abs(f.falseAlarms! - 10.0 / 60) < 1e-9)
        let report = VocalMeasure.report([("09", f)], commit: "test")
        #expect(report.contains("The gate fails."))
        #expect(throws: CorpusError.self) { try VocalMeasure.spans("09\t6\t2\n") }
    }
}
