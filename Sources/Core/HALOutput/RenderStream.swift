import CoreAudio
import Foundation
import HALRender
import Playback
import RingBuffer

/// The ring buffer and render state for one device format, and the decode chunk that feeds them.
final class RenderStream {
    static let chunkFrames = 32768
    /// Eight seconds of audio, refilled once half empty. Half of it is margin: for a NAS read
    /// that stalls, and for opening the next track on the same thread while this drains. The
    /// other half sets how long each refill runs; one twice as long let the scheduler give
    /// decoding a fast core for more of it, which cut playback CPU by a quarter (ADR 0029). A
    /// seek doesn't wait for it to empty (`HALRenderDiscard`), so its size costs memory, not
    /// responsiveness: 2.8 MB at 44.1 kHz stereo 32-bit, 12 MB at 192 kHz, 49 MB at 768 kHz, which
    /// the ring rounds up to a power of two (4, 16 and 64 MB).
    static let bufferSeconds = 8.0
    /// Queued before the device starts, so a track change doesn't wait for the whole buffer.
    static let prefillSeconds = 0.5

    let ring: OpaquePointer
    let render: OpaquePointer
    let format: DeviceFormat
    let bytesPerFrame: Int
    let chunk: UnsafeMutableRawPointer
    /// Bytes written to the ring buffer since it was created.
    private(set) var produced: UInt64 = 0
    private var chunkBytes = 0
    private var chunkOffset = 0
    private var reportedUnderrunBytes: UInt64 = 0

    /// Carries DoP, which the IO proc copies and never scales, so writes come in pairs of
    /// frames and every track starts on an even frame, where the markers expect it.
    let isDoP: Bool
    /// Whether the IO proc fades a pause, a play and a seek: not for DoP, or a layout it can't
    /// scale, which stop and start at once (ADR 0110).
    let fades: Bool
    /// The layout the IO proc scales, or opaque for one it only copies.
    private let samples: HALRenderSampleKind
    /// How DoP sits in the device's samples, for the tail; nil for PCM or a format DoP can't use,
    /// which the reader refuses.
    private let dopLayout: DoPLayout?
    /// The rate and channels of the tracks it was configured for, which the device runs at
    /// unless it converts.
    private let trackRateHz: Double
    private let trackChannels: ChannelOrder
    /// Set when the device converts to another rate or channel count, or to integers too narrow
    /// for the track, which it dithers. A conversion that loses nothing, such as integer to float,
    /// the decoder does itself.
    let converter: OutputConverter?
    /// `produced` when the converter's output last started from nothing.
    private var converterStart: UInt64 = 0
    /// The converter still holds the end of the last track, for the tail to write.
    private var converterTailDue = false

    /// `withGain` needs a sample layout the IO proc can scale.
    init(format: DeviceFormat, for track: Track, withGain: Bool) throws {
        let stream = format.stream
        let samples: HALRenderSampleKind
        isDoP = track.isDoP
        trackRateHz = track.sampleRateHz
        trackChannels = track.channelOrder
        if isDoP {
            samples = HALRenderSamplesOpaque
        } else if let kind = renderSampleKind(stream) {
            samples = kind
        } else if withGain {
            throw DeviceOutputError.noVolumeForFormat(format.summary)
        } else {
            // The gain stays at unity, and pauses and seeks cut instead of fading.
            samples = HALRenderSamplesOpaque
        }
        fades = samples != HALRenderSamplesOpaque
        self.samples = samples
        self.format = format
        bytesPerFrame = Int(stream.mBytesPerFrame)
        dopLayout = isDoP ? DoPLayout(stream, channels: Int(stream.mChannelsPerFrame)) : nil
        var written = stream
        written.mFormatFlags &= ~kAudioFormatFlagIsNonMixable
        let physical = PhysicalFormat(written)
        let narrows = !physical.holdsSamples(
            Precision(file: track.file, decodedAs: physical.precision))
        converter =
            format.isConverted
                && (stream.mSampleRate != trackRateHz || stream.mChannelsPerFrame != track.channels
                    || narrows)
            ? try OutputConverter(
                from: trackRateHz, channels: trackChannels, to: written,
                dither: narrows && written.mFormatFlags & kAudioFormatFlagIsFloat == 0) : nil
        guard
            let ring = RingBufferCreate(
                Int(stream.mSampleRate * Self.bufferSeconds) * bytesPerFrame)
        else { throw DeviceOutputError.outOfMemory }
        guard
            let render = HALRenderCreate(
                ring, samples, stream.mBytesPerFrame, stream.mSampleRate)
        else {
            RingBufferDestroy(ring)
            throw DeviceOutputError.outOfMemory
        }
        self.ring = ring
        self.render = render
        chunk = .allocate(byteCount: Self.chunkFrames * bytesPerFrame, alignment: 16)
    }

    /// Only once the IO proc has stopped reading.
    deinit {
        HALRenderDestroy(render)
        RingBufferDestroy(ring)
        chunk.deallocate()
    }

    var sampleRateHz: Double { format.stream.mSampleRate }
    /// The audio in the ring buffer the IO proc hasn't taken.
    var queuedSeconds: Double { seconds(ofBytes: UInt64(RingBufferReadable(ring))) }

    func seconds(ofBytes bytes: UInt64) -> Double {
        Double(bytes) / Double(bytesPerFrame) / sampleRateHz
    }
    var prefillBytes: Int { Int(sampleRateHz * Self.prefillSeconds) * bytesPerFrame }

    /// The format written to the ring buffer. Converters reject the non-mixable flag, which
    /// describes the hardware, not the samples.
    var writtenFormat: AudioStreamBasicDescription {
        var format = format.stream
        format.mFormatFlags &= ~kAudioFormatFlagIsNonMixable
        return format
    }

    /// The format to decode into.
    var decoderFormat: AudioStreamBasicDescription { converter?.inputFormat ?? writtenFormat }

    /// Whether `track` plays on in this stream: it has the rate and channels the stream was
    /// configured for, in the same order, so a converter carries on its signal and mix too.
    func fits(_ track: Track) -> Bool {
        track.sampleRateHz == trackRateHz && track.channelOrder == trackChannels
            && track.isDoP == isDoP
    }

    /// Decodes the next part of `track` into the chunk. Returns how many frames: 0 at its end.
    func decode(_ track: Track) throws -> UInt32 {
        let frames = UInt32(Self.chunkFrames)
        guard let converter else { return try track.decoder.read(into: chunk, frames: frames) }
        return try converter.convert(from: track.decoder, into: chunk, frames: frames)
    }

    /// Where the track about to be decoded starts, as a count of bytes written: after what's
    /// queued, or where its first frame lands in a converter that carries on from the last
    /// track. A converter that doesn't carry on starts again from there.
    func startTrack() throws -> UInt64 {
        let queuedEnd = produced + UInt64(chunkBytes - chunkOffset)
        guard let converter else { return queuedEnd }
        converterTailDue = false
        if let frame = converter.nextTrackStartFrame {
            return converterStart + UInt64(frame) * UInt64(bytesPerFrame)
        }
        try converter.reset()
        converterStart = queuedEnd
        return queuedEnd
    }

    func info(for track: Track) -> TrackInfo {
        TrackInfo(durationSeconds: track.durationSeconds, outputFormat: outputFormat)
    }

    /// The device and its format, as the status line shows it, and whether it carries DoP or
    /// a converted track.
    var outputFormat: String {
        if isDoP { return "\(format.shown), DoP" }
        return format.isConverted ? "\(format.shown), converted" : format.shown
    }

    var chunkIsEmpty: Bool { chunkOffset == chunkBytes }

    /// What the live tap needs to read what's written; nil for DoP, or a layout the IO proc
    /// copies opaque, which the tap never reads.
    var tapFormat: TapFormat? {
        guard samples != HALRenderSamplesOpaque else { return nil }
        return TapFormat(
            samples: samples, channels: Int(format.stream.mChannelsPerFrame),
            bytesPerFrame: bytesPerFrame, sampleRateHz: sampleRateHz,
            latencySeconds: format.latencySeconds,
            ringFrames: RingBufferCapacity(ring) / bytesPerFrame)
    }

    /// Makes the IO proc skip everything written from `fromByte` on, and `tap` drop it too.
    /// The tap goes first: the reader hands over only frames the IO proc has consumed, and the
    /// IO proc can take the discard and jump its count at once, so a tap that learned later
    /// would show samples that never played. Learning early costs nothing: the range starts at
    /// or after what the IO proc has consumed except for a seek's few milliseconds of fade-out,
    /// which the tap drops either way, and in the discard-ahead case the frames the reader
    /// withholds are the ones the IO proc will skip, while it still plays everything before.
    func discard(from fromByte: UInt64, tapping tap: TapRing?) {
        let end = produced
        tap?.discard(fromByte: fromByte, toByte: end)
        HALRenderDiscard(render, fromByte, end)
    }

    /// Frames of the DoP tail still to write.
    private(set) var tailFramesLeft = 0
    /// Whether a tail is due after the last track: DoP silence, or what a converter still holds.
    var hasTailToWrite: Bool { tailFramesLeft > 0 || converterTailDue }
    /// DoP's tail goes in at once. A converter's waits until what's queued has nearly played,
    /// since the engine can name the next track after the last one has been decoded, and a
    /// flushed converter can't carry its signal on into it.
    var tailIsDue: Bool {
        tailFramesLeft > 0 || (converterTailDue && RingBufferReadable(ring) <= prefillBytes)
    }
    /// Where the audio before the DoP tail ended, which the drain waits for; nil without one.
    private(set) var tailStart: UInt64?

    var audioEndByte: UInt64 { tailStart ?? produced }

    /// Queues the tail after what's written. A DoP tail starts on an even frame, as everything in
    /// a DoP stream does, so its markers carry on from the audio's. A converter's is the end of
    /// the last track, so the drain waits for it.
    func startTail() {
        if let converter {
            converterTailDue = !converter.isFlushing
            return
        }
        // One already queued stays: a second would move the end the drain waits for past it.
        guard dopLayout != nil, tailStart == nil else { return }
        let frames = Int(sampleRateHz * (format.latencySeconds + dopTailSeconds))
        tailFramesLeft = frames + frames % 2
        tailStart = produced
    }

    func clearTail() {
        tailFramesLeft = 0
        tailStart = nil
    }

    /// Drops everything queued from `boundary` on and keeps all before it: what's written, what's
    /// left of it in the chunk, and in a converted stream what the converter still holds of it,
    /// which a flush gives up. The audio after it then starts at `boundary`.
    func keep(upTo boundary: UInt64, tapping tap: TapRing?) throws {
        if produced >= boundary {
            discard(from: boundary, tapping: tap)
            dropChunk()
        } else {
            let missing = Int(boundary - produced)
            let queued = chunkBytes - chunkOffset
            if queued >= missing {
                chunkBytes = chunkOffset + missing
            } else if let converter {
                precondition(
                    missing <= Self.chunkFrames * bytesPerFrame,
                    "a converter holds back less than the decode chunk")
                memmove(chunk, chunk + chunkOffset, queued)
                (chunkOffset, chunkBytes) = (0, queued)
                while chunkBytes < missing {
                    let frames = try converter.flush(
                        into: chunk + chunkBytes,
                        frames: UInt32((missing - chunkBytes) / bytesPerFrame))
                    if frames == 0 { break }
                    chunkBytes += Int(frames) * bytesPerFrame
                }
            }
        }
        try converter?.reset()
        converterTailDue = false
    }

    /// Gives up the tail after it failed.
    func dropTail() {
        clearTail()
        converterTailDue = false
    }

    /// Fills the chunk with the next part of the tail.
    func chunkTail() throws {
        if let converter, converterTailDue {
            let frames = try converter.flush(into: chunk, frames: UInt32(Self.chunkFrames))
            if frames == 0 { converterTailDue = false }
            chunkDecoded(frames: Int(frames))
            return
        }
        guard let dopLayout else { preconditionFailure("only DoP and converters have a tail") }
        let frames = min(tailFramesLeft, Self.chunkFrames)
        dopLayout.writeSilence(into: chunk, frames: frames)
        chunkDecoded(frames: frames)
        tailFramesLeft -= frames
    }

    /// Refilling only from half empty decodes in bursts of two seconds instead of a few
    /// milliseconds every tick. The CPU then runs the work at full clock and goes back to sleep,
    /// which measured a third of the CPU time of topping up every tick.
    var isHalfEmpty: Bool { RingBufferReadable(ring) <= RingBufferCapacity(ring) / 2 }

    func dropChunk() {
        chunkBytes = 0
        chunkOffset = 0
    }

    func chunkDecoded(frames: Int) {
        chunkBytes = frames * bytesPerFrame
        chunkOffset = 0
    }

    /// Writes as many whole frames of the chunk as fit, in pairs for DoP, and returns how many
    /// bytes that was, copying them to `tap`. Whole frames keep every count the IO proc and the
    /// boundaries use on a frame edge; pairs keep every track start and discard on an even frame.
    func writeChunk(tapping tap: TapRing?) -> Int {
        let space = RingBufferCapacity(ring) - RingBufferReadable(ring)
        let unit = bytesPerFrame * (isDoP ? 2 : 1)
        let count = RingBufferWrite(
            ring, chunk + chunkOffset, min(chunkBytes - chunkOffset, space - space % unit))
        tap?.write(chunk + chunkOffset, count: count, atByte: produced)
        chunkOffset += count
        produced += UInt64(count)
        return count
    }

    /// Queues audio decoded elsewhere. The ring buffer is empty and holds seconds, so it all fits.
    func write(_ audio: Data, tapping tap: TapRing?) {
        guard !audio.isEmpty else { return }
        let count = audio.withUnsafeBytes { bytes in
            let count = RingBufferWrite(ring, bytes.baseAddress!, bytes.count)
            tap?.write(bytes.baseAddress!, count: count, atByte: produced)
            return count
        }
        precondition(count == audio.count, "decoded-ahead audio didn't fit an empty ring buffer")
        produced += UInt64(count)
    }

    /// Frames of underrun since the last call, or nil when there were none.
    func newUnderrunFrames() -> Int? {
        let bytes = HALRenderUnderrunBytes(render)
        guard bytes > reportedUnderrunBytes else { return nil }
        defer { reportedUnderrunBytes = bytes }
        return Int(bytes - reportedUnderrunBytes) / bytesPerFrame
    }
}
