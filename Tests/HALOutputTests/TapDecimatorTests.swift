import Foundation
import HALRender
import Testing

@testable import HALOutput

/// Every common rate comes down to 44.1 or 48 kHz by a whole factor.
@Test(arguments: [
    (44_100.0, 1, 44_100.0), (48_000, 1, 48_000), (96_000, 2, 48_000), (176_400, 4, 44_100),
    (192_000, 4, 48_000), (352_800, 8, 44_100), (384_000, 8, 48_000), (705_600, 16, 44_100),
])
func theRateComesDownByAWholeFactor(rate: Double, factor: Int, output: Double) throws {
    let decimator = try #require(
        TapDecimator(
            samples: HALRenderSamplesFloat32, channels: 2, bytesPerFrame: 8, sampleRateHz: rate))
    #expect(decimator.factor == factor)
    #expect(decimator.outputRateHz == output)
}

@Test func anOpaqueLayoutHasNoDecimator() {
    #expect(
        TapDecimator(
            samples: HALRenderSamplesOpaque, channels: 2, bytesPerFrame: 8, sampleRateHz: 44_100)
            == nil)
}

/// Stereo Float32 frames holding `left` and `right` at each frame.
private func stereo(frames: Int, _ value: (Int, Int) -> Float) -> [Float] {
    (0..<frames * 2).map { value($0 / 2, $0 % 2) }
}

/// Everything `decimator` emits for `frames`, fed in pieces of `piece` frames from frame
/// `start`, and the written frame of each block's first sample.
private func decimate(
    _ samples: [Float], channels: Int = 2, rate: Double, start: UInt64 = 0, piece: Int = 5000
) -> (samples: [Float], blocks: [(frame: UInt64, count: Int)], decimator: TapDecimator) {
    let decimator = TapDecimator(
        samples: HALRenderSamplesFloat32, channels: channels, bytesPerFrame: 4 * channels,
        sampleRateHz: rate)!
    var out: [Float] = []
    var blocks: [(UInt64, Int)] = []
    let frames = samples.count / channels
    samples.withUnsafeBytes { bytes in
        var done = 0
        while done < frames {
            let count = min(piece, frames - done)
            decimator.add(
                bytes.baseAddress! + done * 4 * channels, frames: count,
                at: start + UInt64(done)
            ) { emitted, frame in
                out += emitted
                blocks.append((frame, emitted.count))
            }
            done += count
        }
    }
    return (out, blocks, decimator)
}

private func rms(_ samples: ArraySlice<Float>) -> Double {
    sqrt(samples.reduce(0) { $0 + Double($1) * Double($1) } / Double(samples.count))
}

/// A tone in the bands passes at its level; one that would fold below 16 kHz is gone.
@Test(arguments: [(1_000.0, true), (12_000, true), (40_000, false), (70_000, false)])
func theFilterPassesTheBandsAndRejectsWhatWouldFold(hz: Double, passes: Bool) {
    let rate = 192_000.0
    let tone = stereo(frames: 96_000) { frame, _ in
        Float(0.5 * sin(2 * .pi * hz * Double(frame) / rate))
    }
    let (out, _, _) = decimate(tone, rate: rate)
    let level = rms(out.dropFirst(1000))
    let expected = 0.5 / 2.0.squareRoot()
    if passes {
        #expect(abs(level / expected - 1) < 0.01, "\(hz) Hz came out at \(level)")
    } else {
        #expect(level < expected / 1000, "\(hz) Hz came out at \(level)")
    }
}

/// Each sample sits at the center of the frames its filter covers, the blocks follow on
/// without a gap, and frames that don't follow the last start over.
@Test func blocksCarryTheWrittenFrameOfTheirFirstSample() {
    let rate = 192_000.0
    let (out, blocks, decimator) = decimate(
        stereo(frames: 40_000) { _, _ in 0 }, rate: rate, start: 1_000, piece: 3_001)
    #expect(blocks.first?.frame == 1_000 + UInt64(decimator.delayFrames))
    for (previous, next) in zip(blocks, blocks.dropFirst()) {
        #expect(next.frame == previous.frame + UInt64(previous.count * decimator.factor))
    }
    let taps = 2 * decimator.delayFrames + 1
    #expect(out.count == (40_000 - taps) / decimator.factor + 1)

    var restarted: [UInt64] = []
    let frame = [Float](repeating: 0, count: 2 * 400)
    frame.withUnsafeBytes { bytes in
        decimator.add(bytes.baseAddress!, frames: 400, at: 500_000) { _, frame in
            restarted.append(frame)
        }
    }
    #expect(restarted == [500_000 + UInt64(decimator.delayFrames)])
}

/// Each integer layout reads to the same mono level, the mean of the channels.
@Test(arguments: [HALRenderSamplesInt16, HALRenderSamplesInt24, HALRenderSamplesInt32])
func everyIntegerLayoutReadsAsTheMeanOfTheChannels(kind: HALRenderSampleKind) throws {
    let width = kind == HALRenderSamplesInt16 ? 2 : kind == HALRenderSamplesInt24 ? 3 : 4
    let levels = [0.5, 0.25]
    var bytes: [UInt8] = []
    for _ in 0..<100 {
        for level in levels {
            let word = Int32(level * 2_147_483_648)
            withUnsafeBytes(of: word.littleEndian) { bytes += $0.suffix(width) }
        }
    }
    let decimator = try #require(
        TapDecimator(samples: kind, channels: 2, bytesPerFrame: 2 * width, sampleRateHz: 48_000))
    var out: [Float] = []
    bytes.withUnsafeBytes { raw in
        decimator.add(raw.baseAddress!, frames: 100, at: 0) { emitted, _ in out += emitted }
    }
    #expect(out.count == 100)
    #expect(out.allSatisfy { abs($0 - 0.375) < 1e-4 }, "\(out.prefix(4))")
}

/// Stereo decimation preserves left and right channel ordering across integer and float layouts.
@Test(arguments: [
    HALRenderSamplesFloat32, HALRenderSamplesInt16, HALRenderSamplesInt24, HALRenderSamplesInt32,
])
func stereoKeepsLeftAndRightSeparateAcrossLayouts(kind: HALRenderSampleKind) throws {
    let levels: [Float] = [0.5, -0.25]
    let width =
        switch kind {
        case HALRenderSamplesInt16: 2
        case HALRenderSamplesInt24: 3
        default: 4
        }
    var bytes: [UInt8] = []
    for _ in 0..<100 {
        for level in levels {
            if kind == HALRenderSamplesFloat32 {
                withUnsafeBytes(of: level) { bytes += $0 }
            } else {
                let word = Int32(Double(level) * 2_147_483_648)
                withUnsafeBytes(of: word.littleEndian) { bytes += $0.suffix(width) }
            }
        }
    }
    let decimator = try #require(
        TapDecimator(
            samples: kind, channels: 2, bytesPerFrame: 2 * width, sampleRateHz: 48_000,
            stereo: true))
    var leftOut: [Float] = []
    var rightOut: [Float] = []
    bytes.withUnsafeBytes { raw in
        decimator.addStereo(raw.baseAddress!, frames: 100, at: 0) { left, right, _ in
            leftOut += left
            rightOut += right
        }
    }
    #expect(leftOut.count == 100)
    #expect(rightOut.count == 100)
    #expect(leftOut.allSatisfy { abs($0 - 0.5) < 1e-4 }, "\(leftOut.prefix(4))")
    #expect(rightOut.allSatisfy { abs($0 + 0.25) < 1e-4 }, "\(rightOut.prefix(4))")
}

/// Stereo hi-res decimation filters each channel independently with no crosstalk and rejects
/// out-of-band tones.
@Test func stereoDecimatesHiResChannelsIndependently() throws {
    let rate = 192_000.0
    let frames = 96_000
    let signal = stereo(frames: frames) { frame, channel in
        let time = Double(frame) / rate
        if channel == 0 {
            return Float(0.5 * sin(2 * .pi * 1_000 * time))
        }
        // Right carries a 50 kHz tone that must be rejected, and silence in-band.
        return Float(0.5 * sin(2 * .pi * 50_000 * time))
    }
    let decimator = try #require(
        TapDecimator(
            samples: HALRenderSamplesFloat32, channels: 2, bytesPerFrame: 8, sampleRateHz: rate,
            stereo: true))
    var leftOut: [Float] = []
    var rightOut: [Float] = []
    var blocks: [(frame: UInt64, count: Int)] = []
    signal.withUnsafeBytes { bytes in
        var done = 0
        while done < frames {
            let count = min(5000, frames - done)
            decimator.addStereo(
                bytes.baseAddress! + done * 8, frames: count, at: UInt64(done)
            ) { left, right, frame in
                leftOut += left
                rightOut += right
                blocks.append((frame, left.count))
            }
            done += count
        }
    }
    #expect(leftOut.count == rightOut.count)
    #expect(blocks.first?.frame == UInt64(decimator.delayFrames))
    let expected = 0.5 / 2.0.squareRoot()
    let leftLevel = rms(leftOut.dropFirst(1000))
    let rightLevel = rms(rightOut.dropFirst(1000))
    #expect(abs(leftLevel / expected - 1) < 0.01, "left level \(leftLevel)")
    #expect(rightLevel < expected / 1000, "right alias leaked: \(rightLevel)")
}

/// A mono source decimated in stereo mode produces identical left and right samples.
@Test func stereoDecimationOfMonoSourceMatchesBothChannels() throws {
    let rate = 96_000.0
    let samples = (0..<20_000).map { Float(0.4 * sin(2 * .pi * 880 * Double($0) / rate)) }
    let decimator = try #require(
        TapDecimator(
            samples: HALRenderSamplesFloat32, channels: 1, bytesPerFrame: 4, sampleRateHz: rate,
            stereo: true))
    var leftOut: [Float] = []
    var rightOut: [Float] = []
    samples.withUnsafeBytes { raw in
        decimator.addStereo(raw.baseAddress!, frames: samples.count, at: 0) { left, right, _ in
            leftOut += left
            rightOut += right
        }
    }
    #expect(!leftOut.isEmpty)
    #expect(leftOut == rightOut)
}
