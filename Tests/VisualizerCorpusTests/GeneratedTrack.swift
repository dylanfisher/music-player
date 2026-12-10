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

    /// A new empty folder of its own under the temporary directory.
    static func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(
            "visualizer-corpus-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}
