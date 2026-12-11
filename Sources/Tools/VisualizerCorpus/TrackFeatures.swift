import Accelerate
import Analysis
import Foundation
import HALOutput

/// The features of a decoded file, a frame at a time, as the tap and the live analysis give
/// them: the channels' mean at the file's rate, which the tap keeps for 44.1 and 48 kHz, and
/// from 88.2 kHz up the tap's decimation to one of them (ADR 0243). The real-track runs read a
/// file through it (ADR 0248), and a corpus run through it once, into the feature cache.
final class TrackFeatures {
    static let readFrames = 4096
    let rateHz: Double
    let durationSeconds: Double
    private let decoder: FileDecoder
    private let channels: Int
    let analyzer = LiveAnalyzer()
    /// The tap's decimator, for a rate it divides.
    private let decimator: TapDecimator?
    private var interleaved: [Float]
    private var mono: [Float]
    private var fed = 0

    init(url: URL) throws {
        decoder = try FileDecoder(url: url)
        let format = decoder.fileFormat
        rateHz = format.mSampleRate
        channels = Int(format.mChannelsPerFrame)
        let divided = TapDecimator(floatChannels: channels, sampleRateHz: rateHz)
        decimator = rateHz >= 2 * 44_100 ? divided : nil
        if rateHz >= 2 * 44_100, decimator == nil { throw CorpusError.unreadable(url.path) }
        try decoder.setOutputFormat(
            clientFormat(rateHz: rateHz, channels: channels, integer: false))
        durationSeconds = Double(decoder.lengthFrames) / rateHz
        interleaved = [Float](repeating: 0, count: Self.readFrames * channels)
        mono = [Float](repeating: 0, count: Self.readFrames)
    }

    /// The features once the file up to `seconds` has played; nil past its end.
    func features(through seconds: Double) throws -> LiveFeatures? {
        let reached = try feed(Int(seconds * rateHz) - fed) { mono, rateHz in
            analyzer.add(mono, sampleRateHz: rateHz)
        }
        return reached ? analyzer.features : nil
    }

    /// The rest of the file, as the tap's mono samples, to `each` with their rate, and not
    /// to the analyzer.
    func readMono(_ each: (UnsafeBufferPointer<Float>, Double) -> Void) throws {
        while try feed(Self.readFrames, each) {}
    }

    /// The next `frames` of the file as mono to `each`; false at its end.
    private func feed(
        _ frames: Int, _ each: (UnsafeBufferPointer<Float>, Double) -> Void
    ) throws -> Bool {
        var need = frames
        while need > 0 {
            let frames = min(need, Self.readFrames)
            let got = try interleaved.withUnsafeMutableBytes {
                try Int(decoder.read(into: $0.baseAddress!, frames: UInt32(frames)))
            }
            if got == 0 { return false }
            if let decimator {
                interleaved.withUnsafeBytes { bytes in
                    decimator.add(bytes.baseAddress!, frames: got, at: UInt64(fed)) { mono, _ in
                        each(mono, decimator.outputRateHz)
                    }
                }
            } else {
                Self.mixDown(interleaved, channels: channels, frames: got, into: &mono)
                mono.withUnsafeBufferPointer {
                    each(UnsafeBufferPointer(rebasing: $0[..<got]), rateHz)
                }
            }
            fed += got
            need -= got
        }
        return true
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
