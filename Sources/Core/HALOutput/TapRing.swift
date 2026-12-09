import Foundation
import HALRender
import RingBuffer

/// What a stream's tap needs to know of what it writes.
struct TapFormat {
    var samples: HALRenderSampleKind
    var channels: Int
    var bytesPerFrame: Int
    var sampleRateHz: Double
    /// From the IO proc taking a frame to the device playing it.
    var latencySeconds: Double
    /// What the device's ring buffer holds, all of which the producer may write ahead of the IO
    /// proc.
    var ringFrames: Int
}

/// One stream's tapped audio for one tap session: blocks of mono Float32 in a `RingBuffer`, each
/// headed by the written frame its first sample sits at, and the discards the producer has made
/// since, so the reader can tell what has played (ADR 0243).
///
/// Unchecked Sendable: the ring has one producer, the control thread, which alone uses the
/// decimator and `block`, and one reader; `lock` guards `discards`; the rest is immutable.
final class TapRing: @unchecked Sendable {
    struct Header {
        /// The written frame of the block's first sample.
        var frame: UInt64
        var count: UInt32
        var unused: UInt32 = 0
    }
    static let headerBytes = MemoryLayout<Header>.stride
    /// Discards kept for the reader. A seek's covers every one before it, so only discards ahead
    /// of the IO proc, as a next track replaced, pile up, a few at most between two reads.
    static let maxDiscards = 8
    /// Beyond what the device's ring holds, for a reader that falls behind.
    static let slackSeconds = 1.0

    let session: UInt64
    /// The stream it taps, kept for the reader, which reads the stream's count of bytes consumed.
    let owner: AnyObject
    let isStereo: Bool
    let factor: Int
    let sampleRateHz: Double
    let bytesPerFrame: Int
    let latencyFrames: Int64
    /// The IO proc's count of bytes consumed from the device's ring.
    let consumed: () -> UInt64
    private let ring: OpaquePointer
    private let decimator: TapDecimator
    private let block: UnsafeMutableRawPointer
    private let lock = NSLock()
    /// Written frames the IO proc skips.
    private var discards: [Range<UInt64>] = []

    /// Nil for a layout the IO proc copies opaque, or when the ring can't be allocated, which
    /// leaves the stream untapped.
    init?(
        _ format: TapFormat, session: UInt64, owner: AnyObject, stereo: Bool = false,
        consumed: @escaping () -> UInt64
    ) {
        guard
            let decimator = TapDecimator(
                samples: format.samples, channels: format.channels,
                bytesPerFrame: format.bytesPerFrame, sampleRateHz: format.sampleRateHz,
                stereo: stereo)
        else { return nil }
        let channelsPerSample = stereo ? 2 : 1
        let frames = format.ringFrames + Int(format.sampleRateHz * Self.slackSeconds)
        // A block per slice the decimator converts, and some for partial writes.
        let blocks = frames / TapDecimator.maxInputFrames * 2 + 64
        let bytes =
            (frames / decimator.factor + 1) * channelsPerSample * MemoryLayout<Float>.stride
            + blocks * Self.headerBytes
        guard let ring = RingBufferCreate(bytes) else { return nil }
        self.ring = ring
        self.decimator = decimator
        self.session = session
        self.owner = owner
        isStereo = stereo
        self.consumed = consumed
        factor = decimator.factor
        sampleRateHz = decimator.outputRateHz
        bytesPerFrame = format.bytesPerFrame
        latencyFrames = Int64(format.latencySeconds * format.sampleRateHz)
        block = .allocate(
            byteCount: Self.headerBytes
                + (TapDecimator.maxInputFrames / factor + 1) * channelsPerSample
                    * MemoryLayout<Float>.stride,
            alignment: 16)
    }

    /// Only once neither side uses it, which the last reference going says.
    deinit {
        RingBufferDestroy(ring)
        block.deallocate()
    }

    // MARK: The producer

    /// Copies `count` bytes the producer just wrote to the device's ring at written byte `byte`.
    /// A block that doesn't fit is dropped: the producer never waits for the reader.
    func write(_ bytes: UnsafeRawPointer, count: Int, atByte byte: UInt64) {
        let frames = count / bytesPerFrame
        let startFrame = byte / UInt64(bytesPerFrame)
        if isStereo {
            decimator.addStereo(bytes, frames: frames, at: startFrame) { left, right, frame in
                let channelBytes = left.count * MemoryLayout<Float>.stride
                let size = Self.headerBytes + channelBytes * 2
                guard RingBufferCapacity(ring) - RingBufferReadable(ring) >= size else { return }
                block.storeBytes(
                    of: Header(frame: frame, count: UInt32(left.count)), as: Header.self)
                (block + Self.headerBytes).copyMemory(
                    from: left.baseAddress!, byteCount: channelBytes)
                (block + Self.headerBytes + channelBytes).copyMemory(
                    from: right.baseAddress!, byteCount: channelBytes)
                writePreparedBlock(size: size)
            }
            return
        }
        decimator.add(bytes, frames: frames, at: startFrame) { samples, frame in
            let sampleBytes = samples.count * MemoryLayout<Float>.stride
            let size = Self.headerBytes + sampleBytes
            guard RingBufferCapacity(ring) - RingBufferReadable(ring) >= size else { return }
            block.storeBytes(
                of: Header(frame: frame, count: UInt32(samples.count)), as: Header.self)
            (block + Self.headerBytes).copyMemory(
                from: samples.baseAddress!, byteCount: sampleBytes)
            writePreparedBlock(size: size)
        }
    }

    private func writePreparedBlock(size: Int) {
        let written = RingBufferWrite(ring, block, size)
        precondition(written == size, "a block the ring had room for didn't fit")
    }

    /// The IO proc skips what's written from `fromByte` to `toByte`, the producer's count.
    func discard(fromByte: UInt64, toByte: UInt64) {
        let skipped = fromByte / UInt64(bytesPerFrame)..<toByte / UInt64(bytesPerFrame)
        lock.withLock {
            // Every discard ends where the producer is, so it covers any that starts later.
            discards.removeAll { $0.lowerBound >= skipped.lowerBound }
            discards.append(skipped)
            if discards.count > Self.maxDiscards { discards.removeFirst() }
        }
    }

    // MARK: The reader

    var currentDiscards: [Range<UInt64>] { lock.withLock { discards } }

    /// The next mono block into `samples`, which holds the most a block can, and the written
    /// frame of its first sample and its count; nil when none is waiting.
    func readBlock(into samples: UnsafeMutablePointer<Float>) -> (frame: UInt64, count: Int)? {
        precondition(!isStereo, "stereo ring read through mono readBlock")
        guard let header = readHeader() else { return nil }
        let bytes = Int(header.count) * MemoryLayout<Float>.stride
        readPayload(into: samples, bytes: bytes)
        return (header.frame, Int(header.count))
    }

    /// The next stereo block into `left` and `right`, each holding the most a block can, and
    /// the written frame of its first sample and its frame count; nil when none is waiting.
    func readStereoBlock(
        intoLeft left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>
    ) -> (frame: UInt64, count: Int)? {
        precondition(isStereo, "mono ring read through readStereoBlock")
        guard let header = readHeader() else { return nil }
        let bytes = Int(header.count) * MemoryLayout<Float>.stride
        readPayload(into: left, bytes: bytes)
        readPayload(into: right, bytes: bytes)
        return (header.frame, Int(header.count))
    }

    private func readHeader() -> Header? {
        guard RingBufferReadable(ring) >= Self.headerBytes else { return nil }
        var header = Header(frame: 0, count: 0)
        let read = withUnsafeMutableBytes(of: &header) {
            RingBufferRead(ring, $0.baseAddress!, Self.headerBytes)
        }
        precondition(read == Self.headerBytes, "a tap block header arrived in part")
        return header
    }

    private func readPayload(into target: UnsafeMutablePointer<Float>, bytes: Int) {
        // The producer writes a block in one call, so its samples came with its header.
        precondition(RingBufferRead(ring, target, bytes) == bytes, "a tap block arrived in part")
    }

    /// The most samples one block holds.
    var maxBlockSamples: Int { TapDecimator.maxInputFrames / factor + 1 }
}
