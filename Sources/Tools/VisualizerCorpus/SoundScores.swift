import Foundation

/// `SoundAnalysis`'s built-in classifier read a second at a time (99v0c3, ADR 0274): the
/// labels kept, each second's scores for them in 8 bits, and what a track's summary says.
/// The classifier's windows overlap, a hop apart; a second takes the window whose middle is
/// nearest its own, so each second's scores are heard centered on it.
struct SoundScores: Codable, Equatable {
    /// The labels kept, in `listed`'s order when measured.
    var labels: [String]
    var windowSeconds: Double
    var hopSeconds: Double
    /// A byte a label a second, second by second: 0 to 255 for a score of 0 to 1.
    var bytes: Data

    /// The music labels of the plan's 99v0c3: the voice, instruments, a room and a crowd,
    /// field sounds, the rest, and `music`, which says whether the classifier hears music at
    /// all.
    static let listed =
        voice + [
            "whistling", "yodeling",
            "piano", "electric_piano", "synthesizer", "hammond_organ", "organ", "electric_guitar",
            "acoustic_guitar", "bass_guitar", "double_bass", "drum_kit", "bass_drum", "snare_drum",
            "hi_hat", "cymbal", "tabla", "violin_fiddle", "cello", "orchestra", "brass_instrument",
            "saxophone", "flute", "harp", "sitar", "steelpan", "vibraphone", "marimba_xylophone",
            "timpani", "gong", "theremin",
            "applause", "cheering", "crowd", "booing", "laughter",
            "rain", "thunder", "sea_waves", "wind", "bird", "fire_crackle",
            "disc_scratching", "silence", music,
        ]
    /// The label every second of a track holds, which the sheet and the report leave out.
    static let music = "music"
    /// The labels a later part reads as a voice, its vocal gate.
    static let voice = ["singing", "rapping", "speech", "choir_singing", "humming"]
    /// Scores a summary counts seconds over.
    static let thresholds: [Float] = [0.3, 0.6]

    /// One classifier window: where it starts, how long it is, and its scores by label.
    struct Window: Equatable {
        var startSeconds: Double
        var seconds: Double
        var scores: [String: Double]
    }

    var count: Int { labels.isEmpty ? 0 : bytes.count / labels.count }

    /// Label `label`'s score in second `second`, 0 to 1.
    func score(_ second: Int, _ label: Int) -> Float {
        Float(bytes[second * labels.count + label]) / 255
    }

    /// `labels`' scores each second of `durationSeconds` from `windows`. A label a window
    /// lacks fails, as does a track with no windows.
    static func make(
        _ windows: [Window], durationSeconds: Double, labels: [String] = listed,
        windowSeconds: Double, hopSeconds: Double
    ) throws -> SoundScores {
        guard !windows.isEmpty else { throw CorpusError.badSoundAnalysis("no windows") }
        let sorted = windows.sorted { $0.startSeconds < $1.startSeconds }
        let seconds = Int(durationSeconds.rounded(.up))
        var bytes = Data(capacity: seconds * labels.count)
        var nearest = 0
        for second in 0..<seconds {
            let middle = Double(second) + 0.5
            func distance(_ index: Int) -> Double {
                abs(sorted[index].startSeconds + sorted[index].seconds / 2 - middle)
            }
            while nearest + 1 < sorted.count, distance(nearest + 1) <= distance(nearest) {
                nearest += 1
            }
            for label in labels {
                guard let score = sorted[nearest].scores[label] else {
                    throw CorpusError.badSoundAnalysis("no score for \(label)")
                }
                bytes.append(UInt8((min(max(score, 0), 1) * 255).rounded()))
            }
        }
        return SoundScores(
            labels: labels, windowSeconds: windowSeconds, hopSeconds: hopSeconds, bytes: bytes)
    }

    /// A stretch of seconds where a label holds.
    struct Passage: Equatable {
        var startSecond: Int
        /// The second after its last.
        var endSecond: Int
        var peak: Float
        var mean: Float
    }

    /// What a label does over a track: its share of seconds over each of `thresholds`, and its
    /// strongest passages.
    struct LabelSummary: Equatable {
        var label: String
        var shares: [Float]
        var passages: [Passage]
    }

    /// Seconds under the lower threshold that don't break a passage: the classifier's scores
    /// dip for a second or two inside a held sound.
    static let passageGap = 2
    static let passagesKept = 3

    /// Each label's summary, in `labels`' order.
    func summary() -> [LabelSummary] {
        labels.indices.map { label in
            let values = (0..<count).map { score($0, label) }
            let shares = Self.thresholds.map { threshold in
                count == 0
                    ? 0 : Float(values.filter { $0 >= threshold }.count) / Float(count)
            }
            return LabelSummary(
                label: labels[label], shares: shares, passages: Self.passages(values))
        }
    }

    /// The runs of `values` over the lower threshold, gaps of `passageGap` seconds bridged,
    /// strongest first by the sum of their scores, `passagesKept` of them.
    static func passages(_ values: [Float]) -> [Passage] {
        let over = values.indices.filter { values[$0] >= thresholds[0] }
        var runs: [Range<Int>] = []
        for second in over {
            if let last = runs.last, second - last.upperBound <= passageGap {
                runs[runs.count - 1] = last.lowerBound..<(second + 1)
            } else {
                runs.append(second..<(second + 1))
            }
        }
        let scored = runs.map { run -> (Float, Passage) in
            let slice = values[run]
            let sum = slice.reduce(0, +)
            return (
                sum,
                Passage(
                    startSecond: run.lowerBound, endSecond: run.upperBound, peak: slice.max()!,
                    mean: sum / Float(run.count))
            )
        }
        return scored.sorted { $0.0 > $1.0 }.prefix(passagesKept).map(\.1)
    }

    /// The scores as a table: a second a line, a label a column, two decimals.
    var tsv: String {
        var text = "second\t" + labels.joined(separator: "\t") + "\n"
        for second in 0..<count {
            text +=
                "\(second)\t"
                + labels.indices.map { String(format: "%.2f", score(second, $0)) }.joined(
                    separator: "\t") + "\n"
        }
        return text
    }

    /// The summary as a table: each label's shares and passages, the most frequent first.
    var summaryText: String {
        var text = "label\tover 0.3\tover 0.6\tstrongest passages (start-end peak)\n"
        for label in summary().sorted(by: { $0.shares[0] > $1.shares[0] }) {
            text +=
                label.label + "\t"
                + label.shares.map { String(format: "%.0f%%", $0 * 100) }.joined(separator: "\t")
                + "\t"
                + label.passages.map {
                    "\(ReadingReport.clock(Double($0.startSecond)))-"
                        + "\(ReadingReport.clock(Double($0.endSecond)))"
                        + String(format: " %.2f", $0.peak)
                }.joined(separator: ", ") + "\n"
        }
        return text
    }

    /// The `top` labels over `least` in second `second`, strongest first, `music` left out:
    /// every second of a track is music.
    func strongest(_ second: Int, top: Int, least: Float = thresholds[0]) -> [(String, Float)] {
        labels.indices.filter { labels[$0] != Self.music }
            .map { (labels[$0], score(second, $0)) }
            .filter { $0.1 >= least }
            .sorted { $0.1 > $1.1 }
            .prefix(top).map { $0 }
    }
}
