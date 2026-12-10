import Accelerate
import AudioToolbox
import Foundation
import HALOutput
import Library
import Metadata
import Playback

/// What one pass over a file found: its measures and its spectrogram.
public struct AnalysisResult: Equatable, Sendable {
    public var measures: FileMeasures
    public var spectrogram: Spectrogram
}

enum AnalysisError: Error, Equatable, CustomStringConvertible {
    /// DSD isn't analyzed in phase 45a.
    case dsd
    /// A float sample is NaN or infinite: the file is damaged.
    case nonFiniteSample
    /// The file has no channels or no frames.
    case noAudio
    /// The decoder gave up well before the length it stated: the map would end early.
    case shortRead(read: Int64, stated: Int64)

    var description: String {
        switch self {
        case .dsd: "DSD files aren't analyzed yet"
        case .nonFiniteSample: "the file holds a sample that isn't a number or is infinite"
        case .noAudio: "the file holds no audio"
        case .shortRead(let read, let stated):
            "the file decoded to \(read) of its \(stated) frames"
        }
    }
}

/// The codecs whose samples are the file's own, so their bits and cutoffs say what the file
/// was made from.
let losslessFormatIDs = Set(
    [kAudioFormatLinearPCM, kAudioFormatFLAC, kAudioFormatAppleLossless].map(fourCharCode))

/// Decodes the file at `url` and measures it in one pass: integer FLAC, ALAC and PCM in their
/// own integer samples, so effective bits are exact, and anything else as float. Reads from
/// the calling thread, so call it off the main one; `latency` makes every read wait as on a
/// network volume. Throws `CancellationError` at the next FFT frame once the task is
/// cancelled, `AnalysisError.dsd` for a DSD file, and `AnalysisError.nonFiniteSample` for a
/// float sample that's NaN or infinite. `progress` hears the share read, from 0
/// to 1, at most every hundredth.
public func analyzeFile(
    at url: URL, latency: FileLatency? = nil, progress: (Double) -> Void = { _ in }
) throws -> AnalysisResult {
    let pass = try analysisPass(
        at: url, latency: latency, keepsSpectrogram: true, progress: progress)
    return AnalysisResult(
        measures: pass.measures,
        spectrogram: pass.spectrum.spectrogram(
            nyquistHz: pass.measures.sampleRateHz / 2,
            durationSeconds: pass.measures.durationSeconds))
}

/// `analyzeFile(at:latency:progress:)`'s measures alone, without the spectrogram's work.
func measureFile(
    at url: URL, latency: FileLatency? = nil, progress: (Double) -> Void = { _ in }
) throws -> FileMeasures {
    try analysisPass(at: url, latency: latency, keepsSpectrogram: false, progress: progress)
        .measures
}

/// The frames each decoder read asks for, eight hops, so a file takes fewer calls into
/// AudioToolbox. Its buffer is 1 MB for 8 channels.
let analysisReadFrames = 8 * SpectrumAccumulator.hopFrames

/// One pass over the file: its measures, and the spectrum that holds the spectrogram when
/// `keepsSpectrogram`. `readFrames`, a multiple of the hop, is for the test that proves any
/// read size gives the same result.
func analysisPass(
    at url: URL, latency: FileLatency?, keepsSpectrogram: Bool,
    readFrames: Int = analysisReadFrames, progress: (Double) -> Void
) throws -> (measures: FileMeasures, spectrum: SpectrumAccumulator) {
    guard !dsdFileExtensions.contains(url.pathExtension.lowercased()) else {
        throw AnalysisError.dsd
    }
    let decoder = try FileDecoder(url: url, latency: latency)
    let format = SignalFormat(decoder.fileFormat)
    let channels = Int(format.channels)
    let integer = readsIntegers(format)
    let storedBits = format.bitsPerChannel.map(Int.init)
    try decoder.setOutputFormat(
        clientFormat(rateHz: format.sampleRateHz, channels: channels, integer: integer))

    let points = SpectrumAccumulator.points
    let hop = SpectrumAccumulator.hopFrames
    let spectrum = SpectrumAccumulator(
        channels: channels,
        expectedWindows: SpectrumAccumulator.windowCount(frames: decoder.lengthFrames),
        keepsSpectrogram: keepsSpectrogram)
    let samples = SampleMeasures(
        channels: channels, sampleRateHz: format.sampleRateHz,
        storedBits: integer ? storedBits : nil)
    precondition(readFrames % hop == 0, "the analysis reads whole hops")
    let bytesPerFrame = channels * MemoryLayout<Int32>.size
    let chunk = UnsafeMutableRawPointer.allocate(
        byteCount: readFrames * bytesPerFrame, alignment: 16)
    defer { chunk.deallocate() }
    var chunkFrames = 0
    var chunkStart = 0
    var readError: Error?
    var block = [Float](repeating: 0, count: hop)
    var windows = Array(repeating: [Float](repeating: 0, count: points), count: channels)
    var filled = 0
    var framesRead: Int64 = 0
    var reported = -1
    while true {
        try Task.checkCancellation()
        if chunkStart == chunkFrames {
            if let readError { throw readError }
            let (got, error) = readChunk(decoder, into: chunk, frames: readFrames)
            // On a failed read the hops read in full are measured before it throws, as when
            // each hop was a read of its own.
            chunkFrames = error == nil ? got : got / hop * hop
            readError = error
            chunkStart = 0
        }
        let frames = min(hop, chunkFrames - chunkStart)
        guard frames > 0 else {
            if let readError { throw readError }
            break
        }
        let decoded = chunk + chunkStart * bytesPerFrame
        chunkStart += frames
        if integer {
            samples.addIntegers(decoded.assumingMemoryBound(to: Int32.self), frames: frames)
        } else {
            try samples.addFloats(decoded.assumingMemoryBound(to: Float.self), frames: frames)
        }
        if filled == points {
            for channel in 0..<channels {
                windows[channel].withUnsafeMutableBufferPointer { window in
                    let base = window.baseAddress!
                    base.update(from: base + hop, count: points - hop)
                }
            }
            filled = points - hop
        }
        for channel in 0..<channels {
            deinterleave(
                decoded, channel: channel, of: channels, frames: frames, integer: integer,
                into: &block)
            block.withUnsafeBufferPointer { block in
                samples.addChannel(
                    UnsafeBufferPointer(rebasing: block[0..<frames]),
                    channel: channel)
                windows[channel].withUnsafeMutableBufferPointer { window in
                    (window.baseAddress! + filled).update(from: block.baseAddress!, count: frames)
                }
            }
        }
        filled += frames
        if filled == points { spectrum.add(windows) }
        framesRead += Int64(frames)
        if decoder.lengthFrames > 0 {
            let share = Int(100 * framesRead / decoder.lengthFrames)
            if share > reported {
                reported = share
                progress(min(1, Double(share) / 100))
            }
        }
    }
    // A file shorter than a window is one window, padded with silence.
    if spectrum.windows == 0 {
        for channel in 0..<channels {
            for frame in filled..<points { windows[channel][frame] = 0 }
        }
        spectrum.add(windows)
    }
    samples.finish()
    let durationSeconds = Double(framesRead) / format.sampleRateHz
    let cutoff = Cutoff(
        rowDB: spectrum.averageRowDB,
        rowHz: format.sampleRateHz / 2 / Double(Spectrogram.rows))
    let measures = FileMeasures(
        formatID: format.formatID, sampleRateHz: format.sampleRateHz, storedBits: storedBits,
        channels: channels, isFloat: !integer, durationSeconds: durationSeconds,
        cutoffHz: cutoff?.frequencyHz, cutoffSteepnessDBPerKHz: cutoff?.steepnessDBPerKHz,
        effectiveBits: samples.effectiveBits, identicalChannels: samples.identicalChannels,
        peakDBFS: samples.peakDBFS, truePeakDBTP: samples.truePeakDBTP,
        clippedRuns: samples.clippedRuns, dynamicRange: samples.dynamicRange)
    return (measures, spectrum)
}

/// Whether `format`'s samples are read as integers, for exact effective bits: a lossless
/// integer format that states its depth. One that doesn't, as a FLAC or ALAC whose flags name
/// no source depth, is read as float, with no effective bits.
func readsIntegers(_ format: SignalFormat) -> Bool {
    losslessFormatIDs.contains(format.formatID) && !format.isFloat
        && format.bitsPerChannel != nil
}

/// Interleaved 32-bit samples at the file's rate: signed integers, which hold a lossless
/// file's samples at the top of the word, or floats.
package func clientFormat(rateHz: Double, channels: Int, integer: Bool)
    -> AudioStreamBasicDescription
{
    let bytesPerFrame = UInt32(channels * MemoryLayout<Int32>.size)
    return AudioStreamBasicDescription(
        mSampleRate: rateHz, mFormatID: kAudioFormatLinearPCM,
        mFormatFlags: (integer ? kAudioFormatFlagIsSignedInteger : kAudioFormatFlagIsFloat)
            | kAudioFormatFlagIsPacked,
        mBytesPerPacket: bytesPerFrame, mFramesPerPacket: 1, mBytesPerFrame: bytesPerFrame,
        mChannelsPerFrame: UInt32(channels), mBitsPerChannel: 32, mReserved: 0)
}

/// Reads until `frames` frames are in or the file ends.
func readHop(_ decoder: FileDecoder, into buffer: UnsafeMutableRawPointer, frames: Int)
    throws -> Int
{
    let bytesPerFrame = Int(decoder.fileFormat.mChannelsPerFrame) * MemoryLayout<Int32>.size
    var read = 0
    while read < frames {
        let got = try decoder.read(
            into: buffer + read * bytesPerFrame, frames: UInt32(frames - read))
        guard got > 0 else { break }
        read += Int(got)
    }
    return read
}

/// `readHop`, but a failed read returns the frames that came in before it with its error,
/// so the analysis can measure the hops read in full first.
private func readChunk(_ decoder: FileDecoder, into buffer: UnsafeMutableRawPointer, frames: Int)
    -> (frames: Int, error: Error?)
{
    let bytesPerFrame = Int(decoder.fileFormat.mChannelsPerFrame) * MemoryLayout<Int32>.size
    var read = 0
    while read < frames {
        let got: UInt32
        do {
            got = try decoder.read(
                into: buffer + read * bytesPerFrame, frames: UInt32(frames - read))
        } catch {
            return (read, error)
        }
        guard got > 0 else { break }
        read += Int(got)
    }
    return (read, nil)
}

/// One channel of `frames` interleaved frames as float from -1 to 1.
private func deinterleave(
    _ decoded: UnsafeMutableRawPointer, channel: Int, of channels: Int, frames: Int,
    integer: Bool, into block: inout [Float]
) {
    let stride = vDSP_Stride(channels)
    let count = vDSP_Length(frames)
    if integer {
        let source = decoded.assumingMemoryBound(to: Int32.self) + channel
        vDSP_vflt32(source, stride, &block, 1, count)
        var scale = 1 / Float(1 << 31 as Int64)
        vDSP_vsmul(block, 1, &scale, &block, 1, count)
    } else {
        var one: Float = 1
        vDSP_vsmul(
            decoded.assumingMemoryBound(to: Float.self) + channel, stride, &one, &block, 1, count)
    }
}
