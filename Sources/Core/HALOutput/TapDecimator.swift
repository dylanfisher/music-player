import Accelerate
import HALRender

/// Turns the device-format frames the producer writes into mono Float32 at the device's rate
/// divided by a whole number, which brings every common rate to 44.1 or 48 kHz, so the live
/// analysis sees the same rate from 44.1 kHz to 768 kHz and the tap's ring holds a quarter to a
/// sixteenth of the samples it would at the device's rate (ADR 0243). The control thread's
/// alone: its buffers are made once, so a call allocates nothing. The song's map decimates a
/// decoded file through it too, so the map hears what the live analysis hears (ADR 0249).
package final class TapDecimator {
    /// The most frames converted at once, which bounds the buffers.
    static let maxInputFrames = 8192
    /// Taps per unit of the factor, plus one: a Blackman-windowed sinc this long passes the
    /// bands up to 16 kHz flat and rejects by about 70 dB everything that would fold below
    /// 16 kHz, from 28 kHz at 44.1 kHz out.
    private static let tapsPerFactor = 24

    let factor: Int
    let isStereo: Bool
    package let outputRateHz: Double
    /// From the first frame a sample's filter covers to its center, which is where the sample
    /// sits in the written frames.
    package let delayFrames: Int
    private let samples: HALRenderSampleKind
    private let channels: Int
    private let bytesPerFrame: Int
    private let taps: [Float]
    private var history: [Float]
    private var rightHistory: [Float]
    private var historyCount = 0
    /// The written frame `history[0]` holds.
    private var historyStart: UInt64 = 0
    private var converted: [Float]
    private var output: [Float]
    private var rightOutput: [Float]

    /// Nil for a layout it can't read, which the IO proc copies opaque.
    init?(
        samples: HALRenderSampleKind, channels: Int, bytesPerFrame: Int, sampleRateHz: Double,
        stereo: Bool = false
    ) {
        guard samples != HALRenderSamplesOpaque, channels > 0 else { return nil }
        self.samples = samples
        self.channels = channels
        self.bytesPerFrame = bytesPerFrame
        isStereo = stereo
        factor = max(1, Int(sampleRateHz / 44_100))
        outputRateHz = sampleRateHz / Double(factor)
        taps = Self.lowPass(factor: factor)
        delayFrames = (taps.count - 1) / 2
        let historyCapacity = taps.count - 1 + Self.maxInputFrames
        let outputCapacity = Self.maxInputFrames / factor + 1
        history = [Float](repeating: 0, count: historyCapacity)
        rightHistory =
            stereo && channels > 1 ? [Float](repeating: 0, count: historyCapacity) : []
        converted = [Float](repeating: 0, count: Self.maxInputFrames)
        output = [Float](repeating: 0, count: outputCapacity)
        rightOutput = stereo && channels > 1 ? [Float](repeating: 0, count: outputCapacity) : []
    }

    /// For interleaved Float32 frames of `channels` channels, as a decoder hands them out; nil
    /// for no channels. A `stereo` one emits the first two channels through `addStereo`.
    package convenience init?(
        floatChannels channels: Int, sampleRateHz: Double, stereo: Bool = false
    ) {
        self.init(
            samples: HALRenderSamplesFloat32, channels: channels,
            bytesPerFrame: channels * MemoryLayout<Float>.size, sampleRateHz: sampleRateHz,
            stereo: stereo)
    }

    /// A low-pass at the output's Nyquist, its gain 1 at DC; a single tap of 1 at factor 1.
    static func lowPass(factor: Int) -> [Float] {
        guard factor > 1 else { return [1] }
        let count = tapsPerFactor * factor + 1
        let middle = Double(count - 1) / 2
        let cutoff = 0.5 / Double(factor)
        var taps = (0..<count).map { index -> Double in
            let x = Double(index) - middle
            let sinc = x == 0 ? 2 * cutoff : sin(2 * .pi * cutoff * x) / (.pi * x)
            let phase = 2 * .pi * Double(index) / Double(count - 1)
            return sinc * (0.42 - 0.5 * cos(phase) + 0.08 * cos(2 * phase))
        }
        let sum = taps.reduce(0, +)
        taps = taps.map { $0 / sum }
        return taps.map(Float.init)
    }

    /// Takes `frames` frames from `bytes`, the first of them written frame `frame`, and hands
    /// `emit` the samples they complete with the written frame of the first. Frames that don't
    /// follow the last ones start the filter again.
    package func add(
        _ bytes: UnsafeRawPointer, frames: Int, at frame: UInt64,
        emit: (UnsafeBufferPointer<Float>, UInt64) -> Void
    ) {
        if historyCount == 0 || historyStart + UInt64(historyCount) != frame {
            historyCount = 0
            historyStart = frame
        }
        var done = 0
        while done < frames {
            let count = min(Self.maxInputFrames, frames - done)
            history.withUnsafeMutableBufferPointer { history in
                mono(
                    bytes + done * bytesPerFrame, frames: count,
                    into: history.baseAddress! + historyCount)
            }
            historyCount += count
            done += count
            let length = taps.count
            guard historyCount >= length else { continue }
            let outputs = (historyCount - length) / factor + 1
            output.withUnsafeMutableBufferPointer { output in
                vDSP_desamp(
                    history, vDSP_Stride(factor), taps, output.baseAddress!, vDSP_Length(outputs),
                    vDSP_Length(length))
                emit(
                    UnsafeBufferPointer(rebasing: output[0..<outputs]),
                    historyStart + UInt64(delayFrames))
            }
            let used = outputs * factor
            history.withUnsafeMutableBufferPointer { history in
                let base = history.baseAddress!
                base.update(from: base + used, count: historyCount - used)
            }
            historyCount -= used
            historyStart += UInt64(used)
        }
    }

    /// Takes `frames` frames from `bytes`, the first of them written frame `frame`, and hands
    /// `emit` the decimated left and right channels with the written frame of the first. Mono
    /// sources emit identical left and right buffers.
    package func addStereo(
        _ bytes: UnsafeRawPointer, frames: Int, at frame: UInt64,
        emit: (UnsafeBufferPointer<Float>, UnsafeBufferPointer<Float>, UInt64) -> Void
    ) {
        precondition(isStereo, "a mono decimator doesn't emit stereo")
        if channels == 1 {
            add(bytes, frames: frames, at: frame) { mono, start in emit(mono, mono, start) }
            return
        }
        if historyCount == 0 || historyStart + UInt64(historyCount) != frame {
            historyCount = 0
            historyStart = frame
        }
        var done = 0
        while done < frames {
            let count = min(Self.maxInputFrames, frames - done)
            let chunk = bytes + done * bytesPerFrame
            history.withUnsafeMutableBufferPointer { left in
                extractChannel(
                    0, from: chunk, frames: count, into: left.baseAddress! + historyCount)
            }
            rightHistory.withUnsafeMutableBufferPointer { right in
                extractChannel(
                    1, from: chunk, frames: count, into: right.baseAddress! + historyCount)
            }
            historyCount += count
            done += count
            let length = taps.count
            guard historyCount >= length else { continue }
            let outputs = (historyCount - length) / factor + 1
            output.withUnsafeMutableBufferPointer { leftOut in
                rightOutput.withUnsafeMutableBufferPointer { rightOut in
                    vDSP_desamp(
                        history, vDSP_Stride(factor), taps, leftOut.baseAddress!,
                        vDSP_Length(outputs), vDSP_Length(length))
                    vDSP_desamp(
                        rightHistory, vDSP_Stride(factor), taps, rightOut.baseAddress!,
                        vDSP_Length(outputs), vDSP_Length(length))
                    emit(
                        UnsafeBufferPointer(rebasing: leftOut[0..<outputs]),
                        UnsafeBufferPointer(rebasing: rightOut[0..<outputs]),
                        historyStart + UInt64(delayFrames))
                }
            }
            let used = outputs * factor
            let remaining = historyCount - used
            history.withUnsafeMutableBufferPointer { left in
                let base = left.baseAddress!
                base.update(from: base + used, count: remaining)
            }
            rightHistory.withUnsafeMutableBufferPointer { right in
                let base = right.baseAddress!
                base.update(from: base + used, count: remaining)
            }
            historyCount -= used
            historyStart += UInt64(used)
        }
    }

    /// Reads one channel of `frames` interleaved frames into `target`, scaled to -1...1.
    private func extractChannel(
        _ channel: Int, from bytes: UnsafeRawPointer, frames: Int,
        into target: UnsafeMutablePointer<Float>
    ) {
        let length = vDSP_Length(frames)
        let stride = vDSP_Stride(channels)
        switch samples {
        case HALRenderSamplesFloat32:
            let source = bytes.assumingMemoryBound(to: Float.self)
            var zero: Float = 0
            vDSP_vsadd(source + channel, stride, &zero, target, 1, length)
        case HALRenderSamplesInt16:
            let source = bytes.assumingMemoryBound(to: Int16.self)
            var scale: Float = 1 / 32_768
            vDSP_vflt16(source + channel, stride, &converted, 1, length)
            vDSP_vsmul(converted, 1, &scale, target, 1, length)
        case HALRenderSamplesInt32:
            let source = bytes.assumingMemoryBound(to: Int32.self)
            var scale: Float = 1 / 2_147_483_648
            vDSP_vflt32(source + channel, stride, &converted, 1, length)
            vDSP_vsmul(converted, 1, &scale, target, 1, length)
        case HALRenderSamplesInt24:
            let source = bytes.assumingMemoryBound(to: UInt8.self)
            let scale: Float = 1 / 2_147_483_648
            for index in 0..<frames {
                let byte = source + (index * channels + channel) * 3
                let word = UInt32(byte[0]) << 8 | UInt32(byte[1]) << 16 | UInt32(byte[2]) << 24
                target[index] = Float(Int32(bitPattern: word)) * scale
            }
        default:
            preconditionFailure("an opaque layout has no decimator")
        }
    }

    /// The mean of the channels of `frames` frames, from -1 to 1.
    private func mono(
        _ bytes: UnsafeRawPointer, frames: Int, into target: UnsafeMutablePointer<Float>
    ) {
        let length = vDSP_Length(frames)
        let stride = vDSP_Stride(channels)
        func mix(
            _ channel: Int, _ source: UnsafePointer<Float>, sourceStride: vDSP_Stride, scale: Float
        ) {
            var scale = scale
            if channel == 0 {
                vDSP_vsmul(source, sourceStride, &scale, target, 1, length)
            } else {
                vDSP_vsma(source, sourceStride, &scale, target, 1, target, 1, length)
            }
        }
        let perChannel = 1 / Float(channels)
        switch samples {
        case HALRenderSamplesFloat32:
            let source = bytes.assumingMemoryBound(to: Float.self)
            for channel in 0..<channels {
                mix(channel, source + channel, sourceStride: stride, scale: perChannel)
            }
        case HALRenderSamplesInt16:
            let source = bytes.assumingMemoryBound(to: Int16.self)
            for channel in 0..<channels {
                vDSP_vflt16(source + channel, stride, &converted, 1, length)
                mix(channel, converted, sourceStride: 1, scale: perChannel / 32768)
            }
        case HALRenderSamplesInt32:
            let source = bytes.assumingMemoryBound(to: Int32.self)
            for channel in 0..<channels {
                vDSP_vflt32(source + channel, stride, &converted, 1, length)
                mix(channel, converted, sourceStride: 1, scale: perChannel / 2_147_483_648)
            }
        case HALRenderSamplesInt24:
            // Packed in 3 bytes, which vDSP has no conversion for: each goes to the top of an
            // Int32.
            let source = bytes.assumingMemoryBound(to: UInt8.self)
            let scale = perChannel / 2_147_483_648
            for index in 0..<frames {
                var sum: Float = 0
                for channel in 0..<channels {
                    let byte = source + (index * channels + channel) * 3
                    let word = UInt32(byte[0]) << 8 | UInt32(byte[1]) << 16 | UInt32(byte[2]) << 24
                    sum += Float(Int32(bitPattern: word))
                }
                target[index] = sum * scale
            }
        default:
            preconditionFailure("an opaque layout has no decimator")
        }
    }
}
