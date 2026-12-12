import CoreGraphics
import Foundation
import Testing

@testable import Analysis
@testable import VisualizerCorpus

/// `SoundAnalysis`'s labels a second (99v0c3, ADR 0274): the stored form and the summary from
/// written windows, the sheet's lanes, and one run of the classifier on a generated track.
struct SoundScoresTests {
    static let labels = ["singing", "piano", "music"]

    /// Windows of 3 s a second apart over `seconds`, `score(start, label)` each.
    static func windows(_ seconds: Int, _ score: (Int, String) -> Double) -> [SoundScores.Window] {
        (0..<(seconds - 2)).map { start in
            SoundScores.Window(
                startSeconds: Double(start), seconds: 3,
                scores: Dictionary(uniqueKeysWithValues: labels.map { ($0, score(start, $0)) }))
        }
    }

    static func scores(_ windows: [SoundScores.Window], seconds: Double) throws -> SoundScores {
        try SoundScores.make(
            windows, durationSeconds: seconds, labels: labels, windowSeconds: 3, hopSeconds: 1)
    }

    /// Each second takes the window centered on it, the first and last windows the seconds
    /// before and after every center; scores go in 8 bits, clamped.
    @Test func aSecondTakesTheWindowCenteredOnIt() throws {
        let scores = try Self.scores(
            Self.windows(8) { start, label in
                label == "piano" ? Double(start) / 10 : label == "music" ? 1.4 : -0.2
            }, seconds: 7.5)
        #expect(scores.count == 8)
        #expect(scores.bytes.count == 8 * 3)
        // Window n spans n to n + 3 s, centered on second n + 1.
        let piano: [Double] = [0, 0, 0.1, 0.2, 0.3, 0.4, 0.5, 0.5]
        let stored = piano.map { Float(UInt8(($0 * 255).rounded())) / 255 }
        #expect((0..<8).map { scores.score($0, 1) } == stored)
        #expect(scores.score(3, 0) == 0)
        #expect(scores.score(3, 2) == 1)
        let decoded = try JSONDecoder().decode(
            SoundScores.self, from: JSONEncoder().encode(scores))
        #expect(decoded == scores)
    }

    @Test func aMissingLabelOrNoWindowsFails() {
        #expect(throws: CorpusError.badSoundAnalysis("no windows")) {
            try Self.scores([], seconds: 4)
        }
        var windows = Self.windows(5) { _, _ in 0.5 }
        windows[1].scores["piano"] = nil
        #expect(throws: CorpusError.badSoundAnalysis("no score for piano")) {
            try Self.scores(windows, seconds: 5)
        }
    }

    /// Shares count the seconds at or over each threshold; a passage bridges a gap of two
    /// seconds, not three, and the strongest by its summed scores comes first.
    @Test func theSummaryCountsSharesAndFindsTheStrongestPassages() throws {
        let singing: [Double] = [0.9, 0.9, 0.1, 0.1, 0.9, 0, 0, 0, 0.35, 0.35, 0.35, 0.35, 0, 0]
        // Window n is centered on second n + 1: second 0 takes window 0 too.
        let scores = try Self.scores(
            Self.windows(singing.count + 1) { start, label in
                label == "singing" ? singing[min(start + 1, singing.count - 1)] : 0
            }, seconds: Double(singing.count))
        let summary = scores.summary()
        #expect(summary.map(\.label) == Self.labels)
        let voice = summary[0]
        let shares: [Float] = [7 / 14, 3 / 14]
        #expect(voice.shares == shares)
        #expect(
            voice.passages.map { [$0.startSecond, $0.endSecond] } == [[0, 5], [8, 12]],
            "\(voice.passages)")
        #expect(abs(voice.passages[0].peak - 0.9) < 0.003)
        #expect(abs(voice.passages[1].mean - 0.35) < 0.003)
        #expect(summary[1].shares == [0, 0])
        #expect(summary[1].passages.isEmpty)
        #expect(scores.tsv.split(separator: "\n").count == 15)
        let line = scores.summaryText.split(separator: "\n")[1]
        #expect(line.hasPrefix("singing\t50%\t21%\t0:00.0-0:05.0 0.90"), "\(line)")
    }

    /// A second's strongest labels leave out `music` and those under 0.3; the sheet draws the
    /// strongest in the top lane and nothing where no label holds.
    @Test func theSheetDrawsTheStrongestLabelsInLanes() throws {
        let scores = try Self.scores(
            Self.windows(8) { start, label in
                switch label {
                case "music": 1
                case "piano": start < 3 ? 0.8 : 0.1
                default: start < 3 ? 0.4 : 0.2
                }
            }, seconds: 8)
        #expect(scores.strongest(1, top: 3).map(\.0) == ["piano", "singing"])
        #expect(scores.strongest(6, top: 3).isEmpty)
        let context = try StillImage.context(width: 80, height: 30)
        var canvas = ReadingCanvas(
            context: context, imageHeight: 30, left: 0, plotWidth: 80, start: 0, end: 8)
        canvas.height = 30
        ReadingRow.soundLanes(canvas, scores)
        let image = try #require(context.makeImage())
        let pixels = try #require(image.dataProvider?.data as Data?)
        func pixel(x: Int, y: Int) -> [UInt8] {
            Array(pixels[(y * image.bytesPerRow + x * 4)..<(y * image.bytesPerRow + x * 4 + 3)])
        }
        // Second 1 in the top lane is piano's color; second 6 is left blank.
        #expect(pixel(x: 15, y: 2) != [0, 0, 0])
        #expect(pixel(x: 65, y: 2) == [0, 0, 0])
        #expect(pixel(x: 15, y: 15) != [0, 0, 0])
        #expect(pixel(x: 15, y: 25) == [0, 0, 0])
    }

    /// The classifier runs on 4 s of a generated track in a temporary folder, knows every label
    /// kept, and gives windows a second apart. No real music is read.
    @Test func theClassifierRunsOnAGeneratedTrack() throws {
        let folder = try GeneratedTrack.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = try GeneratedTrack.make(rateHz: 44_100, seconds: 4, in: folder)
        let run = try SoundClassifier.run(file)
        #expect(run.known.count == 303)
        #expect(abs(run.durationSeconds - 4) < 0.01)
        #expect(run.allowed.contains(SoundClassifier.defaultWindowSeconds))
        let starts = run.windows.map(\.startSeconds).sorted()
        #expect(starts.count >= 2)
        #expect(zip(starts.dropFirst(), starts).allSatisfy { abs($0 - $1 - 1) < 0.01 })
        #expect(run.windows.allSatisfy { abs($0.seconds - 3) < 0.01 })
        let scores = try SoundScores.make(
            run.windows, durationSeconds: run.durationSeconds, windowSeconds: 3, hopSeconds: 1)
        #expect(scores.count == 4)
        #expect(scores.labels == SoundScores.listed)
    }
}
