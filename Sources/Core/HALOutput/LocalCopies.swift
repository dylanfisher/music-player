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
/// fetch has failed or was stopped. A copy that holds a fetch's read or more and still can't
/// be opened isn't waited for, and one that can't be opened once whole, differs from the file
/// opened, or is waited for `startLimitSeconds` with nothing decoded since the track opened or
/// last seeked is given up for the rest of the track. Only lossless files read the copy: their
/// frames decode the same from either, so a switch between them is bit-exact. Use from one
/// thread.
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
    /// Whether a read may throw `CopyFirstWaiting`: not while a converter reads the track,
    /// which would lose the audio it made in a read that throws, nor while the output decodes
    /// the track ahead of a switch, which decodes again at the switch what that can't.
    var waitsForCopy = true
    /// The seconds of audio queued ahead of the playhead: with less than `floorSeconds` a
    /// fetch faster than `slowRates` times the file is not waited for.
    var queuedSeconds = Double.infinity
    /// Below this much queued, a read takes the file rather than wait for a fetch that isn't
    /// slow, so a track that starts just before its copy is listed doesn't go silent.
    static let floorSeconds = 1.0
    /// A fetch slower than this many times the file's average rate is always waited for:
    /// reading the file beside it would leave it too little of the link to ever get ahead.
    static let slowRates = 2.0
    /// A copy this many bytes long that can't be opened isn't waited for: one of the fetch's
    /// reads is more than a lossless file's header needs, so it is a file that needs bytes
    /// from further on to open, as an MP4 with its index at the end does.
    static let openBytes: Int64 = 1 << 20
    /// The longest the decode waits for the copy with nothing decoded since the track opened
    /// or last seeked, before it reads the file for the rest of the track: silence that long
    /// is the copy failing playback, whatever the reason (ADR 0431).
    var startLimitSeconds = 2.0
    /// Since when the decode has waited with nothing decoded since the track opened or seeked.
    private var waitingSince: Double?
    /// Whether a frame was decoded since the track opened or last seeked.
    private var decoded = false
    /// The copy last found unable to open, and how many of its bytes were in then.
    private var unopenable: (url: URL, bytes: Int64)?
    /// Set once the copy is given up for the track: the file is read from then on.
    private var givenUp = false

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

    /// Set by the output before each read into its queue: how much the queue holds, and
    /// whether a converter reads the track.
    func filling(_ queuedSeconds: Double, converts: Bool) {
        self.queuedSeconds = queuedSeconds
        waitsForCopy = !converts
    }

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
        waitingSince = nil
        decoded = false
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
                decoded = decoded || read > 0
                return read
            } catch {
                leave(error)
            }
        }
        if waits() { throw CopyFirstWaiting() }
        if !fileInPlace {
            try file.seek(toFrame: nextFrame)
            fileInPlace = true
        }
        let read = try file.read(into: buffer, frames: frames)
        nextFrame += Int64(read)
        decoded = decoded || read > 0
        return read
    }

    /// Whether this read waits for the copy rather than read the file.
    private func waits() -> Bool {
        guard waitsForCopy, !givenUp, let copy = copies.copy(of: url), !copy.bytes.hasFailed,
            isNear(copy.bytes)
        else { return false }
        // Unable to open at the bytes it holds now, with a read's worth or more: more bytes
        // may not help, so they aren't waited for (an MP4 with its index at the end).
        if let unopenable, unopenable.url == copy.url, unopenable.bytes >= Self.openBytes,
            unopenable.bytes >= copy.bytes.copiedBytes
        {
            return false
        }
        guard queuedSeconds >= Self.floorSeconds || isSlow(copy) else { return false }
        guard !decoded else { return true }
        let now = ProcessInfo.processInfo.systemUptime
        let since = waitingSince ?? now
        waitingSince = since
        guard now - since < startLimitSeconds else {
            giveUp("held the track silent for \(String(format: "%.1f", now - since)) s")
            return false
        }
        return true
    }

    /// Reads the file for the rest of the track, logging why once.
    private func giveUp(_ why: String) {
        guard !givenUp else { return }
        givenUp = true
        local = nil
        fileInPlace = false
        logger.error(
            "the local copy of \(self.url.path, privacy: .private(mask: .hash)) \(why, privacy: .public), reading the file for the rest of the track"
        )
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
        guard !givenUp, let format, let copy = copies.copy(of: url), !copy.bytes.hasFailed
        else { return }
        let bytes = copy.bytes.copiedBytes
        if let refused, refused.url == copy.url, bytes <= refused.bytes { return }
        let decoder: FileDecoder
        do {
            let size = copy.bytes.sizeBytes
            decoder = try FileDecoder(url: copy.url, sizeBytes: size) { end in
                // No wait: the bytes are there, or the read fails and the copy is tried again.
                !copy.bytes.hasFailed && copy.bytes.copiedBytes >= end
            }
        } catch {
            unopenable = (copy.url, bytes)
            refuse(copy, bytes, error)
            return
        }
        // A file replaced on the share after playback opened it isn't spliced in.
        let ours = file.fileFormat
        let theirs = decoder.fileFormat
        guard decoder.lengthFrames == file.lengthFrames, theirs.mFormatID == ours.mFormatID,
            theirs.mSampleRate == ours.mSampleRate,
            theirs.mChannelsPerFrame == ours.mChannelsPerFrame,
            theirs.mBitsPerChannel == ours.mBitsPerChannel
        else {
            giveUp("isn't the file playback opened")
            return
        }
        do {
            try decoder.setOutputFormat(format)
        } catch {
            unopenable = (copy.url, bytes)
            refuse(copy, bytes, error)
            return
        }
        unopenable = nil
        do {
            if nextFrame > 0 { try decoder.seek(toFrame: nextFrame) }
            local = decoder
            refused = nil
        } catch {
            refuse(copy, bytes, error)
        }
    }

    /// Notes that `copy` couldn't serve at `bytes`; a whole one never will.
    private func refuse(_ copy: LocalCopies.Copy, _ bytes: Int64, _ error: any Error) {
        refused = (copy.url, bytes)
        guard bytes >= copy.bytes.sizeBytes else { return }
        giveUp("can't be read: \(logText(error, without: url.path))")
    }

    /// Goes back to the file at `nextFrame` until the copy has more, logging an error when the
    /// copy stopped for good.
    private func leave(_ error: any Error) {
        local = nil
        fileInPlace = false
        let copy = copies.copy(of: url)
        refused = copy.map { ($0.url, $0.bytes.copiedBytes) }
        if let copy, copy.bytes.copiedBytes >= copy.bytes.sizeBytes {
            giveUp("can't be read: \(logText(error, without: url.path))")
            return
        }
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
