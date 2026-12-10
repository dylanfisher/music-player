import Foundation
import HALOutput
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// The struck notes over real tracks (ADR 0253): `VISUALIZER_NOTES` names audio files,
/// comma-separated, each run through the live analysis as the track harness runs it. For each
/// it writes the notes a second and the piano confidence's spread, and for the first it checks
/// the notes from 30 to 45 s against a 16384-point spectrum and times the struck notes over
/// those 45 s, to `.build/visualizer-track/struck-notes.txt`. The files are the owner's, read
/// only.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_NOTES"] != nil))
struct StruckNotesTrackTests {
    static let checked = 30.0..<45.0

    @Test func measureTheStruckNotes() throws {
        let paths = try #require(ProcessInfo.processInfo.environment["VISUALIZER_NOTES"])
            .split(separator: ",")
        var report = ""
        for (index, path) in paths.enumerated() {
            let url = URL(fileURLWithPath: String(path))
            let source = try TrackFeatures(url: url)
            let notes = source.analyzer.struckNotes
            notes.heard = []
            var seconds = 0.0
            var confidences: [Float] = []
            while try source.features(through: seconds) != nil {
                confidences.append(notes.confidence)
                seconds += 0.1
            }
            // Past the first 10 s, which the confidence's memory needs.
            let sorted = confidences.dropFirst(100).sorted()
            let heard = notes.heard ?? []
            func at(_ share: Double) -> Float { sorted[Int(Double(sorted.count - 1) * share)] }
            report += String(
                format:
                    "%@: %.0f s, %.2f notes a second; piano confidence p10 %.2f p50 %.2f p90 %.2f max %.2f, over %.1f %.0f%%\n",
                url.lastPathComponent, seconds, Double(heard.count) / seconds, at(0.1), at(0.5),
                at(0.9), sorted.last ?? 0, PianoKeys.sure,
                Double(sorted.filter { $0 >= PianoKeys.sure }.count) / Double(sorted.count) * 100)
            if index == 0 {
                report += try Self.check(
                    url: url, heard: heard.filter { Self.checked.contains($0.seconds) },
                    rateHz: source.rateHz)
            }
        }
        print(report)
        try report.write(
            to: URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent().deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent(".build/visualizer-track/struck-notes.txt"),
            atomically: true, encoding: .utf8)
    }

    /// The first `checked.upperBound` seconds and one of the file at `url`, mixed to mono.
    static func mono(_ url: URL, rateHz: Double) throws -> [Float] {
        let decoder = try FileDecoder(url: url)
        let channels = Int(decoder.fileFormat.mChannelsPerFrame)
        try decoder.setOutputFormat(
            clientFormat(rateHz: rateHz, channels: channels, integer: false))
        var mono = [Float](repeating: 0, count: Int((checked.upperBound + 1) * rateHz))
        var buffer = [Float](repeating: 0, count: 4096 * channels)
        var at = 0
        while at < mono.count {
            let got = try buffer.withUnsafeMutableBytes {
                try Int(decoder.read(into: $0.baseAddress!, frames: 4096))
            }
            if got == 0 { break }
            for frame in 0..<min(got, mono.count - at) {
                var sum: Float = 0
                for channel in 0..<channels { sum += buffer[frame * channels + channel] }
                mono[at + frame] = sum / Float(channels)
            }
            at += got
        }
        return mono
    }

    /// Each note against a 16384-point spectrum centered 50 ms after it: whether a peak within
    /// 30 cents of its key stands within 20 dB of the strongest from 50 Hz to 2.2 kHz. Then the
    /// time a `StruckNotes` takes over the same samples.
    static func check(
        url: URL, heard: [(seconds: Double, key: Int, strength: Float)], rateHz: Double
    ) throws -> String {
        let names = FlockTrackTests.noteNames.map { $0.trimmingCharacters(in: .whitespaces) }
        func name(_ key: Int) -> String { names[key % 12] + "\(key / 12 - 1)" }
        let mono = try mono(url, rateHz: rateHz)
        let points = 16384
        let fft = PowerSpectrum(points: points)
        var power = [Float](repeating: 0, count: points / 2)
        let binHz = rateHz / Double(points)
        var text = String(
            format:
                "checked %.0f-%.0f s against a 16384-point spectrum: time, key, strength, whether a strong peak is at the key, the strongest peaks\n",
            checked.lowerBound, checked.upperBound)
        var confirmed = 0
        for note in heard {
            let start = Int((note.seconds + 0.05) * rateHz) - points / 2
            guard start >= 0, start + points <= mono.count else { continue }
            mono.withUnsafeBufferPointer { samples in
                power.withUnsafeMutableBufferPointer {
                    fft.power(of: samples.baseAddress! + start, into: $0.baseAddress!)
                }
            }
            var peaks: [(key: Double, level: Float)] = []
            for bin in Int(50 / binHz)..<Int(2200 / binHz)
            where power[bin] > power[bin - 1] && power[bin] >= power[bin + 1] {
                peaks.append(
                    (69 + 12 * log2(Double(bin) * binHz / 440), 10 * log10(power[bin] + 1e-20)))
            }
            let top = peaks.map(\.level).max() ?? 0
            let strong = peaks.filter { $0.level > top - 20 }.sorted { $0.level > $1.level }
            let found = strong.contains { abs($0.key - Double(note.key)) < 0.3 }
            if found { confirmed += 1 }
            text += String(
                format: "  %.2f %@ %.2f %@  ", note.seconds, name(note.key), note.strength,
                found ? "yes" : "no ")
            text += strong.prefix(5).map { name(Int($0.key.rounded())) }.joined(separator: " ")
            text += "\n"
        }
        text += "  \(confirmed) of \(heard.count) confirmed\n"
        let notes = StruckNotes()
        notes.configure(rateHz)
        let began = Date()
        mono.withUnsafeBufferPointer { notes.add($0.baseAddress!, count: $0.count) }
        let took = Date().timeIntervalSince(began)
        let audio = Double(mono.count) / rateHz
        text += String(
            format: "struck notes took %.1f ms over %.0f s of audio, %.3f%% of a core\n",
            took * 1000, audio, took / audio * 100)
        return text
    }
}
