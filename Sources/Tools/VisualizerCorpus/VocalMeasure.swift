import Foundation

/// The voice detector against the owner's sung spans (99w2c, ADR 0323): a tool only the owner
/// runs, as the survey of ADR 0128 is run. The spans are a table the owner writes beside the
/// corpus, `vocal-spans.tsv`, read only: a line a span, the track's id, its start and its end in
/// seconds, tab-separated; a line with the id alone marks a track with no voice anywhere. A
/// track in the table is voiced inside its spans and not outside them. The detector's
/// confidence a frame is smoothed by a 0.8 s median and read as a voice at 0.5 or over; the
/// report counts the frames right, the precision, the recall, and the false alarms on the
/// passages with no voice, against the gate of 15% (the trained detectors' figure).
enum VocalMeasure {
    static let medianSeconds = 0.8
    static let voiced: Float = 0.5
    /// The share of a no-voice passage's frames read as a voice over which the gate fails.
    static let gate = 0.15
    static let fileName = "vocal-spans.tsv"

    /// One sung span of a track, in seconds.
    struct Span: Equatable {
        var start: Double
        var end: Double
    }

    /// One track's figures.
    struct Figures: Equatable {
        var frames = 0
        var right = 0
        var truePositives = 0
        var falsePositives = 0
        var falseNegatives = 0
        var unvoicedFrames = 0

        var rightShare: Double { Double(right) / Double(max(frames, 1)) }
        var precision: Double? {
            truePositives + falsePositives == 0
                ? nil : Double(truePositives) / Double(truePositives + falsePositives)
        }
        var recall: Double? {
            truePositives + falseNegatives == 0
                ? nil : Double(truePositives) / Double(truePositives + falseNegatives)
        }
        var falseAlarms: Double? {
            unvoicedFrames == 0 ? nil : Double(falsePositives) / Double(unvoicedFrames)
        }

        static func + (a: Figures, b: Figures) -> Figures {
            Figures(
                frames: a.frames + b.frames, right: a.right + b.right,
                truePositives: a.truePositives + b.truePositives,
                falsePositives: a.falsePositives + b.falsePositives,
                falseNegatives: a.falseNegatives + b.falseNegatives,
                unvoicedFrames: a.unvoicedFrames + b.unvoicedFrames)
        }
    }

    /// The spans of each track the table lists, by id; a track listed with no span has none.
    /// A line that isn't an id alone or an id and two seconds, start before end, fails.
    static func spans(_ text: String) throws -> [String: [Span]] {
        var table: [String: [Span]] = [:]
        for (index, line) in text.split(separator: "\n", omittingEmptySubsequences: false)
            .enumerated()
        where !line.trimmingCharacters(in: .whitespaces).isEmpty && !line.hasPrefix("#") {
            let cells = line.split(separator: "\t").map {
                $0.trimmingCharacters(in: .whitespaces)
            }
            let id = cells[0]
            switch cells.count {
            case 1:
                table[id, default: []] += []
            case 3:
                guard let start = Double(cells[1]), let end = Double(cells[2]), start < end else {
                    throw CorpusError.badManifest(
                        "\(fileName) line \(index + 1): a span is a start before an end")
                }
                table[id, default: []].append(Span(start: start, end: end))
            default:
                throw CorpusError.badManifest(
                    "\(fileName) line \(index + 1): an id alone, or an id, a start and an end")
            }
        }
        return table
    }

    /// The median of `values` over a window of `width` frames centred on each, the window
    /// shortened at the ends.
    static func median(_ values: [Float], width: Int) -> [Float] {
        let half = max(width / 2, 0)
        return values.indices.map { index in
            let window = values[max(index - half, 0)...min(index + half, values.count - 1)]
            let sorted = window.sorted()
            return sorted[sorted.count / 2]
        }
    }

    /// The figures of `confidences`, one a frame at `framesPerSecond`, against `spans`.
    static func figures(_ confidences: [Float], framesPerSecond: Double, spans: [Span]) -> Figures {
        let smoothed = median(
            confidences, width: Int((medianSeconds * framesPerSecond).rounded()) | 1)
        var figures = Figures()
        for (index, confidence) in smoothed.enumerated() {
            let seconds = Double(index) / framesPerSecond
            let sung = spans.contains { $0.start <= seconds && seconds < $0.end }
            let heard = confidence >= voiced
            figures.frames += 1
            if sung == heard { figures.right += 1 }
            switch (sung, heard) {
            case (true, true): figures.truePositives += 1
            case (false, true): figures.falsePositives += 1
            case (true, false): figures.falseNegatives += 1
            case (false, false): break
            }
            if !sung { figures.unvoicedFrames += 1 }
        }
        return figures
    }

    /// `vocal.md`: each track's figures and all of them together, against the gate.
    static func report(_ tracks: [(id: String, figures: Figures)], commit: String) -> String {
        func share(_ value: Double?) -> String {
            value.map { String(format: "%.1f%%", 100 * $0) } ?? "–"
        }
        var text = "# The voice detector against the sung spans\n\n"
        text += "Commit \(commit), \(tracks.count) tracks, a \(medianSeconds) s median, "
        text += "a voice at \(voiced) or over. The gate: false alarms under "
        text += "\(Int(gate * 100))% on the passages with no voice.\n\n"
        text += MusicReport.header("track|frames right|precision|recall|false alarms")
        func row(_ id: String, _ f: Figures) -> String {
            MusicReport.line([
                id, share(f.rightShare), share(f.precision), share(f.recall),
                share(f.falseAlarms),
            ])
        }
        for track in tracks { text += row(track.id, track.figures) }
        let all = tracks.map(\.figures).reduce(Figures(), +)
        text += row("all", all)
        let verdict =
            all.falseAlarms.map { $0 < gate ? "passes" : "fails" }
            ?? "can't be read (no passage without a voice)"
        text += "\nThe gate \(verdict).\n"
        return text
    }
}
