import Accelerate
import Analysis
import Foundation
import HALOutput

/// The features of a decoded file, a frame at a time, as the tap and the live analysis give
/// them: the first two channels at the file's rate, which the tap keeps for 44.1 and 48 kHz, and
/// from 88.2 kHz up the tap's decimation to one of them (ADR 0243), so pan, width and onset bias
/// read as the live tap's do (ADR 0320); a mono file as one channel. The real-track runs read a
/// file through it (ADR 0248), and a corpus run through it once, into the feature cache.
final class TrackFeatures {
    static let readFrames = 4096
    let rateHz: Double
    let durationSeconds: Double
    private let decoder: FileDecoder
    private let channels: Int
    let analyzer: LiveAnalyzer
    /// The tap's decimator, for a rate it divides, and the stereo one for the features.
    private let decimator: TapDecimator?
    private let stereoDecimator: TapDecimator?
    private var interleaved: [Float]
    private var mono: [Float]
    private var right: [Float]
    private var fed = 0

    /// `splitsVoice` feeds the voice detector the harmonic part (ADR 0481).
    init(url: URL, splitsVoice: Bool = VoiceHold.onTheMix) throws {
        analyzer = LiveAnalyzer(splitsVoice: splitsVoice)
        decoder = try FileDecoder(url: url)
        let format = decoder.fileFormat
        rateHz = format.mSampleRate
        channels = Int(format.mChannelsPerFrame)
        let divides = rateHz >= 2 * 44_100
        decimator = divides ? TapDecimator(floatChannels: channels, sampleRateHz: rateHz) : nil
        stereoDecimator =
            divides && channels > 1
            ? TapDecimator(floatChannels: channels, sampleRateHz: rateHz, stereo: true) : nil
        if divides, decimator == nil { throw CorpusError.unreadable(url.path) }
        try decoder.setOutputFormat(
            clientFormat(rateHz: rateHz, channels: channels, integer: false))
        durationSeconds = Double(decoder.lengthFrames) / rateHz
        interleaved = [Float](repeating: 0, count: Self.readFrames * channels)
        mono = [Float](repeating: 0, count: Self.readFrames)
        right = [Float](repeating: 0, count: channels > 1 ? Self.readFrames : 0)
    }

    /// The features once the file up to `seconds` has played; nil past its end.
    func features(through seconds: Double) throws -> LiveFeatures? {
        let frames = Int(seconds * rateHz) - fed
        let reached =
            channels > 1
            ? try feed(frames, stereo: true) { left, right, rateHz in
                analyzer.addStereo(left: left, right: right, sampleRateHz: rateHz)
            }
            : try feed(frames, stereo: false) { mono, _, rateHz in
                analyzer.add(mono, sampleRateHz: rateHz)
            }
        return reached ? analyzer.features : nil
    }

    /// The rest of the file, as the tap's mono samples, to `each` with their rate, and not
    /// to the analyzer.
    func readMono(_ each: (UnsafeBufferPointer<Float>, Double) -> Void) throws {
        while try feed(Self.readFrames, stereo: false, { mono, _, rateHz in each(mono, rateHz) }) {}
    }

    /// The next `frames` of the file to `each` with their rate, as the left and right channels
    /// if `stereo`, else as mono twice; false at its end.
    private func feed(
        _ frames: Int, stereo: Bool,
        _ each: (UnsafeBufferPointer<Float>, UnsafeBufferPointer<Float>, Double) -> Void
    ) throws -> Bool {
        var need = frames
        while need > 0 {
            let frames = min(need, Self.readFrames)
            let got = try interleaved.withUnsafeMutableBytes {
                try Int(decoder.read(into: $0.baseAddress!, frames: UInt32(frames)))
            }
            if got == 0 { return false }
            if stereo, let stereoDecimator {
                interleaved.withUnsafeBytes { bytes in
                    stereoDecimator.addStereo(bytes.baseAddress!, frames: got, at: UInt64(fed)) {
                        left, right, _ in each(left, right, stereoDecimator.outputRateHz)
                    }
                }
            } else if stereo {
                Self.channel(0, of: interleaved, channels: channels, frames: got, into: &mono)
                Self.channel(1, of: interleaved, channels: channels, frames: got, into: &right)
                mono.withUnsafeBufferPointer { left in
                    right.withUnsafeBufferPointer { right in
                        each(
                            UnsafeBufferPointer(rebasing: left[..<got]),
                            UnsafeBufferPointer(rebasing: right[..<got]), rateHz)
                    }
                }
            } else if let decimator {
                interleaved.withUnsafeBytes { bytes in
                    decimator.add(bytes.baseAddress!, frames: got, at: UInt64(fed)) { mono, _ in
                        each(mono, mono, decimator.outputRateHz)
                    }
                }
            } else {
                Self.mixDown(interleaved, channels: channels, frames: got, into: &mono)
                mono.withUnsafeBufferPointer {
                    let mono = UnsafeBufferPointer(rebasing: $0[..<got])
                    each(mono, mono, rateHz)
                }
            }
            fed += got
            need -= got
        }
        return true
    }

    /// One channel of the first `frames` frames of `interleaved` into `target`.
    private static func channel(
        _ channel: Int, of interleaved: [Float], channels: Int, frames: Int,
        into target: inout [Float]
    ) {
        interleaved.withUnsafeBufferPointer { samples in
            target.withUnsafeMutableBufferPointer { target in
                vDSP_mmov(
                    samples.baseAddress! + channel, target.baseAddress!, 1, vDSP_Length(frames),
                    vDSP_Length(channels), 1)
            }
        }
    }

    /// The channels' mean of the first `frames` frames of `interleaved` into `mono`, with vDSP:
    /// a loop over samples in a debug build would take most of the run.
    static func mixDown(
        _ interleaved: [Float], channels: Int, frames: Int, into mono: inout [Float]
    ) {
        interleaved.withUnsafeBufferPointer { samples in
            mono.withUnsafeMutableBufferPointer { mono in
                let count = vDSP_Length(frames)
                let stride = vDSP_Stride(channels)
                vDSP_mmov(
                    samples.baseAddress!, mono.baseAddress!, 1, count, vDSP_Length(stride), 1)
                for channel in 1..<max(channels, 1) {
                    vDSP_vadd(
                        samples.baseAddress! + channel, stride, mono.baseAddress!, 1,
                        mono.baseAddress!, 1, count)
                }
                var share = 1 / Float(channels)
                vDSP_vsmul(mono.baseAddress!, 1, &share, mono.baseAddress!, 1, count)
            }
        }
    }
}
