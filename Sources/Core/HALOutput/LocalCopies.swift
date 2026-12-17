import AudioToolbox
import Foundation
import Log

private let logger = moduleLogger()

/// The bytes of a local copy of a file as they are fetched into it (ADR 0427, ADR 0431).
/// Safe to use from any thread.
package protocol FetchedBytes: AnyObject, Sendable {
    /// The original's size, and the copy's once it is whole.
    var sizeBytes: Int64 { get }
    /// How many of the copy's bytes, from its start, are in so far.
    var copiedBytes: Int64 { get }
    /// Whether no more bytes will come: the fetch failed or was stopped.
    var hasFailed: Bool { get }
}

/// The local copies of files on a network volume being fetched for their song maps, by the
/// original's path, so playback can read the copy of the track it plays instead of reading the
/// share a second time (ADR 0431). A copy is listed from when its fetch starts until it is
/// removed. Safe to use from any thread; `copies` is guarded by `lock`.
public final class LocalCopies: @unchecked Sendable {
    package struct Copy: Sendable {
        package var url: URL
        package var bytes: any FetchedBytes
        /// When it was listed, on the uptime clock.
        package var listedSeconds: Double
    }

    private let lock = NSLock()
    private var copies: [String: Copy] = [:]

    public init() {}

    /// `listedSeconds` is for tests.
    package func add(
        _ copy: URL, of original: URL, _ bytes: any FetchedBytes,
        listedSeconds: Double = ProcessInfo.processInfo.systemUptime
    ) {
        lock.withLock {
            copies[original.path] = Copy(url: copy, bytes: bytes, listedSeconds: listedSeconds)
        }
    }

    /// Takes `copy` off the list, unless a later copy of `original` replaced it there.
    package func remove(_ copy: URL, of original: URL) {
        lock.withLock {
            if copies[original.path]?.url == copy { copies[original.path] = nil }
        }
    }

    package func copy(of original: URL) -> Copy? {
        lock.withLock { copies[original.path] }
    }
}

/// Decodes a track from the local copy of it being fetched for its map, and from the file
/// itself only where the copy can't serve, so the share is read once for both (ADR 0431). A
/// read never blocks on the copy: when the copy doesn't yet hold the bytes it needs but will
/// soon, it throws `CopyFirstWaiting`, and the output tries again on its next pass, playing
/// what it has queued meanwhile. Reading the file instead would put the decode ahead of the
/// fetch, which then reads the same bytes again behind it, and on a link not much faster than
/// the file neither would get ahead. The file is read when the queue is nearly empty and the
/// fetch isn't slow, for a place far past what the copy holds, as after a seek, and once the
/// fetch has failed or was stopped. Only lossless files read the copy: their frames decode the
/// same from either, so a switch between them is bit-exact. Use from one thread.
final class CopyFirstDecoder: TrackDecoder {
    /// How far past the copy's end, in its bytes, the decode may be and still wait for it:
    /// two of the fetch's reads, and the 8 s the ring buffer holds at the file's average rate.
    /// A track that starts playing just before its map is asked for has read about that much
    /// of the share by the time its copy is listed.
    static let catchUpReads: Int64 = 2 << 20
    static let catchUpSeconds = 8.0

    private let file: FileDecoder
    private let url: URL
    private let copies: LocalCopies
    /// Decoding the copy, while it serves.
    private var local: FileDecoder?
    /// The copy last found unable to serve, and how many of its bytes were in then: it is
    /// tried again only once more have come, or after a seek.
    private var refused: (url: URL, bytes: Int64)?
    private var format: AudioStreamBasicDescription?
    /// Whether `file` is at `nextFrame`: not after the copy was read.
    private var fileInPlace = true
    private(set) var nextFrame: Int64 = 0
    /// Whether a read may throw `CopyFirstWaiting`; not while a converter reads the track,
    /// which would lose the audio it made in a read that throws.
    var waitsForCopy = true
    /// The seconds of audio queued ahead of the playhead, which the output sets before each
    /// read: with less than `floorSeconds` a fetch faster than `slowRates` times the file is
    /// not waited for.
    var queuedSeconds = Double.infinity
    /// Below this much queued, a read takes the file rather than wait for a fetch that isn't
    /// slow, so a track that starts just before its copy is listed doesn't go silent.
    static let floorSeconds = 1.0
    /// A fetch slower than this many times the file's average rate is always waited for:
    /// reading the file beside it would leave it too little of the link to ever get ahead.
    static let slowRates = 2.0

    /// Nil for a file whose frames needn't decode the same from another read of it.
    init?(_ file: FileDecoder, url: URL, copies: LocalCopies) {
        let lossless: Set<AudioFormatID> = [
            kAudioFormatFLAC, kAudioFormatAppleLossless, kAudioFormatLinearPCM,
        ]
        guard lossless.contains(file.fileFormat.mFormatID) else { return nil }
        self.file = file
        self.url = url
        self.copies = copies
    }

    var lengthFrames: Int64 { file.lengthFrames }

    /// Whether the last read came from the copy; for tests.
    var readsCopy: Bool { local != nil }

    func setOutputFormat(_ format: AudioStreamBasicDescription) throws {
        try file.setOutputFormat(format)
        self.format = format
        if let local {
            do {
                try local.setOutputFormat(format)
            } catch {
                leave(error)
            }
        }
    }

    func seek(toFrame frame: Int64) throws {
        // The copy may hold the new place though it didn't hold the old one.
        refused = nil
        if let local {
            do {
                try local.seek(toFrame: frame)
                nextFrame = frame
                fileInPlace = false
                return
            } catch {
                leave(error)
            }
        }
        try file.seek(toFrame: frame)
        nextFrame = frame
        fileInPlace = true
    }

    func read(into buffer: UnsafeMutableRawPointer, frames: UInt32) throws -> UInt32 {
        if local == nil { takeCopy() }
        if let local {
            do {
                let read = try local.read(into: buffer, frames: frames)
                // AudioToolbox can take a read that failed for the end of the file.
                guard read > 0 || nextFrame >= lengthFrames else {
                    throw CopyFirstError.endedEarly(atFrame: nextFrame)
                }
                nextFrame += Int64(read)
                fileInPlace = false
                return read
            } catch {
                leave(error)
            }
        }
        if waitsForCopy, let copy = copies.copy(of: url), !copy.bytes.hasFailed,
            isNear(copy.bytes), queuedSeconds >= Self.floorSeconds || isSlow(copy)
        {
            throw CopyFirstWaiting()
        }
        if !fileInPlace {
            try file.seek(toFrame: nextFrame)
            fileInPlace = true
        }
        let read = try file.read(into: buffer, frames: frames)
        nextFrame += Int64(read)
        return read
    }

    /// Whether `copy` has come in slower than `slowRates` times the file's average rate since
    /// it was listed; not before its first bytes, when its rate isn't known.
    private func isSlow(_ copy: LocalCopies.Copy) -> Bool {
        let copied = Double(copy.bytes.copiedBytes)
        let seconds = ProcessInfo.processInfo.systemUptime - copy.listedSeconds
        guard copied > 0, seconds > 0, lengthFrames > 0 else { return false }
        let fileRate =
            Double(copy.bytes.sizeBytes) * file.fileFormat.mSampleRate / Double(lengthFrames)
        return copied / seconds < Self.slowRates * fileRate
    }

    /// Whether the copy will soon hold `nextFrame`: by the file's average rate, its bytes are
    /// at most `catchUpReads` and `catchUpSeconds` past the copy's end.
    private func isNear(_ bytes: any FetchedBytes) -> Bool {
        guard lengthFrames > 0 else { return false }
        let size = Double(bytes.sizeBytes)
        let at = Double(nextFrame) / Double(lengthFrames) * size
        let ahead = Self.catchUpSeconds * file.fileFormat.mSampleRate / Double(lengthFrames) * size
        return at <= Double(bytes.copiedBytes + Self.catchUpReads) + ahead
    }

    /// Opens the copy of the file at `nextFrame`, if one is listed and has more bytes than when
    /// it last couldn't serve.
    private func takeCopy() {
        guard let format, let copy = copies.copy(of: url), !copy.bytes.hasFailed else { return }
        let bytes = copy.bytes.copiedBytes
        if let refused, refused.url == copy.url, bytes <= refused.bytes { return }
        do {
            let size = copy.bytes.sizeBytes
            let decoder = try FileDecoder(url: copy.url, sizeBytes: size) { end in
                // No wait: the bytes are there, or the read fails and the copy is tried again.
                !copy.bytes.hasFailed && copy.bytes.copiedBytes >= end
            }
            try decoder.setOutputFormat(format)
            if nextFrame > 0 { try decoder.seek(toFrame: nextFrame) }
            local = decoder
            refused = nil
        } catch {
            refused = (copy.url, bytes)
        }
    }

    /// Goes back to the file at `nextFrame` until the copy has more, logging an error when the
    /// copy stopped for good.
    private func leave(_ error: any Error) {
        local = nil
        fileInPlace = false
        let copy = copies.copy(of: url)
        refused = copy.map { ($0.url, $0.bytes.copiedBytes) }
        guard copy == nil || copy?.bytes.hasFailed == true else { return }
        logger.error(
            "the local copy of \(self.url.path, privacy: .private(mask: .hash)) stopped at frame \(self.nextFrame), reading the file from there: \(logText(error, without: self.url.path), privacy: .public)"
        )
    }
}

/// The copy a track reads will hold the bytes the decode needs, but doesn't yet: the output
/// tries again on its next pass (ADR 0431).
struct CopyFirstWaiting: Error {}

enum CopyFirstError: Error, CustomStringConvertible {
    case endedEarly(atFrame: Int64)

    var description: String {
        switch self {
        case .endedEarly(let frame): "the copy's decode ended at frame \(frame)"
        }
    }
}
