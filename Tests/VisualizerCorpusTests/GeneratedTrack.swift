import Foundation

@testable import Fixtures

/// Generated music for the corpus's tests: a kick on each beat at 126 BPM and noise hats on the
/// off-beats, quiet for the first third, so the director hears onsets, a tempo and a rise.
enum GeneratedTrack {
    static let bpm = 126.0

    /// The track at `rateHz`, `seconds` long, as FLAC in `folder`.
    static func make(rateHz: Int, seconds: Int, in folder: URL) throws -> URL {
        let url = folder.appendingPathComponent("generated-\(rateHz)-\(seconds)s.flac")
        let beatFrames = Double(rateHz) * 60 / bpm
        var noise = SplitMix64(seed: 7)
        try makeEncoded(
            at: url, sampleRateHz: rateHz, bitsPerSample: 24, frames: rateHz * seconds
        ) { frame, channel in
            let t = Double(frame) / Double(rateHz)
            let intoBeat = Double(frame).truncatingRemainder(dividingBy: beatFrames)
            let kickSeconds = intoBeat / Double(rateHz)
            let kick = sin(2 * .pi * 55 * kickSeconds) * exp(-kickSeconds * 14)
            let intoHat = (intoBeat - beatFrames / 2) / Double(rateHz)
            let hiss = Double(Int64(bitPattern: noise.next())) / Double(Int64.max)
            let hat = intoHat >= 0 ? hiss * exp(-intoHat * 60) : 0
            let level = t < Double(seconds) / 3 ? 0.15 : 0.6
            let value = level * (0.8 * kick + 0.3 * hat) + (channel == 0 ? 0 : 0.001 * hiss)
            return Int32(max(-1, min(1, value)) * Double((1 << 23) - 1))
        }
        return url
    }

    /// Where `sections` changes, in seconds: each part is 32 beats at `bpm`, about 15 s.
    static let sectionSeconds = 32 * 60 / bpm
    static var boundaries: [Double] { (1..<4).map { Double($0) * sectionSeconds } }

    /// Four parts that a listener hears change at `boundaries`, as FLAC in `folder`: hats
    /// alone, quiet; the kick, a bass and the hats, loud; a soft pad alone; the kick, bass and
    /// hats again.
    static func sections(in folder: URL) throws -> URL {
        let rateHz = 44_100
        let url = folder.appendingPathComponent("generated-sections.flac")
        let beatFrames = Double(rateHz) * 60 / bpm
        var noise = SplitMix64(seed: 11)
        try makeEncoded(
            at: url, sampleRateHz: rateHz, bitsPerSample: 24,
            frames: Int(4 * sectionSeconds * Double(rateHz))
        ) { frame, channel in
            let t = Double(frame) / Double(rateHz)
            let part = min(Int(t / sectionSeconds), 3)
            let intoBeat =
                Double(frame).truncatingRemainder(dividingBy: beatFrames) / Double(rateHz)
            let kick = sin(2 * .pi * 55 * intoBeat) * exp(-intoBeat * 14)
            let bass = sin(2 * .pi * 41.2 * t)
            let intoHat = intoBeat - beatFrames / 2 / Double(rateHz)
            let hiss = Double(Int64(bitPattern: noise.next())) / Double(Int64.max)
            let hat = intoHat >= 0 ? hiss * exp(-intoHat * 60) : 0
            let pad =
                (sin(2 * .pi * 220 * t) + sin(2 * .pi * 277.2 * t) + sin(2 * .pi * 329.6 * t)) / 3
            let value: Double =
                switch part {
                case 0: 0.12 * hat
                case 2: 0.08 * pad
                default: 0.6 * kick + 0.25 * bass + 0.2 * hat
                }
            return Int32(
                max(-1, min(1, value + (channel == 0 ? 0 : 0.0005 * hiss))) * Double((1 << 23) - 1))
        }
        return url
    }

    /// A sine of `hz` at `amplitude`, `seconds` long at `rateHz`, as FLAC in `folder`.
    static func sine(
        hz: Double, amplitude: Double, seconds: Int, rateHz: Int = 44_100, in folder: URL
    ) throws -> URL {
        let url = folder.appendingPathComponent("generated-sine-\(Int(hz))-\(rateHz).flac")
        try makeEncoded(
            at: url, sampleRateHz: rateHz, bitsPerSample: 24, frames: rateHz * seconds
        ) { frame, _ in
            Int32(
                amplitude * sin(2 * .pi * hz * Double(frame) / Double(rateHz))
                    * Double((1 << 23) - 1))
        }
        return url
    }

    /// Where a stereo tone sits between the two channels.
    enum Image: String, CaseIterable, Sendable {
        /// The same samples in both.
        case centre
        /// The left channel alone; the right is silent.
        case left
        /// The right channel the left's negative.
        case antiPhase
    }

    /// A 660 Hz sine at half scale, `seconds` long at `rateHz`, placed as `image`, as FLAC in
    /// `folder`.
    static func stereo(_ image: Image, seconds: Int, rateHz: Int, in folder: URL) throws -> URL {
        let url = folder.appendingPathComponent("generated-\(image.rawValue)-\(rateHz).flac")
        try makeEncoded(
            at: url, sampleRateHz: rateHz, bitsPerSample: 24, frames: rateHz * seconds
        ) { frame, channel in
            let value = 0.5 * sin(2 * .pi * 660 * Double(frame) / Double(rateHz))
            let side: Double =
                switch image {
                case .centre: 1
                case .left: channel == 0 ? 1 : 0
                case .antiPhase: channel == 0 ? 1 : -1
                }
            return Int32(side * value * Double((1 << 23) - 1))
        }
        return url
    }

    /// A new empty folder of its own under the temporary directory.
    static func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(
            "visualizer-corpus-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}
