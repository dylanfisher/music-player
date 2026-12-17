import AudioToolbox
import Foundation

/// Reads any file AudioToolbox can decode (FLAC, ALAC, WAV, AIFF, …) as PCM in a format the
/// caller chooses. Use from one thread. Analysis reads files through it too.
package final class FileDecoder {
    /// The format stored in the file. For compressed formats `mBitsPerChannel` is 0.
    package let fileFormat: AudioStreamBasicDescription
    /// Frames at the file's own rate.
    package let lengthFrames: Int64
    private let file: ExtAudioFileRef
    /// Set when the file is read through callbacks that wait, which it must outlive.
    private let waitingFile: WaitingFile?
    private let channels: ChannelReading
    private var bytesPerFrame: UInt32 = 0
    /// The frame the next `read` starts at. The client format keeps the file's rate, so a frame
    /// read is a frame of the file.
    private(set) var nextFrame: Int64 = 0

    /// With `latency`, every read AudioToolbox makes waits as on a network volume.
    package convenience init(url: URL, latency: FileLatency? = nil) throws {
        try self.init(
            url: url, waitingFile: try latency.map { try WaitingFile(url: url, latency: $0) })
    }

    /// Reads a file while it is still being written, as a scratch copy is fetched (ADR 0427):
    /// each read AudioToolbox makes first waits until `available` says the bytes up to where it
    /// ends are there, and fails when it returns false. `sizeBytes` is the size the file will
    /// have once it is whole.
    package convenience init(
        url: URL, sizeBytes: Int64, available: @escaping (_ end: Int64) -> Bool
    ) throws {
        try self.init(
            url: url,
            waitingFile: try WaitingFile(url: url, sizeBytes: sizeBytes, available: available))
    }

    private init(url: URL, waitingFile: WaitingFile?) throws {
        var file: ExtAudioFileRef?
        self.waitingFile = waitingFile
        if let waitingFile {
            do {
                try throwIfError(
                    "ExtAudioFileWrapAudioFileID",
                    ExtAudioFileWrapAudioFileID(try waitingFile.openAudioFile(), false, &file))
            } catch {
                waitingFile.close()
                throw error
            }
        } else {
            try throwIfError("ExtAudioFileOpenURL", ExtAudioFileOpenURL(url as CFURL, &file))
        }
        let opened = file!
        self.file = opened
        // `deinit` doesn't run for an init that throws from here, so close what's open.
        do {
            var format = AudioStreamBasicDescription()
            var size = UInt32(MemoryLayout.size(ofValue: format))
            try throwIfError(
                "ExtAudioFileGetProperty(FileDataFormat)",
                ExtAudioFileGetProperty(
                    opened, kExtAudioFileProperty_FileDataFormat, &size, &format)
            )
            var length: Int64 = 0
            size = UInt32(MemoryLayout.size(ofValue: length))
            try throwIfError(
                "ExtAudioFileGetProperty(FileLengthFrames)",
                ExtAudioFileGetProperty(
                    opened, kExtAudioFileProperty_FileLengthFrames, &size, &length)
            )
            channels = try ChannelReading(opened, channels: Int(format.mChannelsPerFrame))
            fileFormat = format
            lengthFrames = length
        } catch {
            ExtAudioFileDispose(opened)
            waitingFile?.close()
            throw error
        }
    }

    /// The order `read` hands the channels on in.
    var channelOrder: ChannelOrder { channels.order }

    deinit {
        ExtAudioFileDispose(file)
        waitingFile?.close()
    }

    /// Sets the format `read` produces. Must be interleaved PCM with the file's channel count.
    package func setOutputFormat(_ format: AudioStreamBasicDescription) throws {
        var format = format
        try throwIfError(
            "ExtAudioFileSetProperty(ClientDataFormat)",
            ExtAudioFileSetProperty(
                file, kExtAudioFileProperty_ClientDataFormat,
                UInt32(MemoryLayout.size(ofValue: format)), &format))
        try channels.apply(to: file)
        bytesPerFrame = format.mBytesPerFrame
    }

    /// Makes the next `read` start at `frame`, counted at the file's rate.
    func seek(toFrame frame: Int64) throws {
        try throwIfError("ExtAudioFileSeek", ExtAudioFileSeek(file, frame))
        nextFrame = frame
    }

    /// Decodes up to `frames` frames into `buffer`. Returns how many were decoded: 0 at the end.
    package func read(into buffer: UnsafeMutableRawPointer, frames: UInt32) throws -> UInt32 {
        precondition(bytesPerFrame > 0, "setOutputFormat must be called before read")
        var frames = frames
        var list = AudioBufferList(
            mNumberBuffers: 1,
            mBuffers: AudioBuffer(
                mNumberChannels: fileFormat.mChannelsPerFrame,
                mDataByteSize: frames * bytesPerFrame, mData: buffer))
        try throwIfError("ExtAudioFileRead", ExtAudioFileRead(file, &frames, &list))
        nextFrame += Int64(frames)
        return frames
    }
}

/// What reading a file costs on a network volume, for benchmarks: opening it takes
/// `openSeconds`, and each `blockBytes` of the file the decoder first reads `readSeconds`. An
/// SMB client reads ahead in large requests and keeps what it read while the file is open, so a
/// NAS's cost is per request, not per byte and not per small read AudioToolbox makes.
public struct FileLatency: Sendable {
    public var openSeconds: Double
    public var readSeconds: Double
    /// The largest read macOS's SMB client asks for.
    package static let blockBytes: Int64 = 1 << 20
    /// Called on the decoding thread after each block's wait, so a test can act while a refill
    /// is reading.
    var blockRead: @Sendable () -> Void = {}
    /// The one link every reader given this latency shares, as playback and a scratch copy's
    /// fetch share the owner's link to the NAS (ADR 0431); nil gives each reader a link of its
    /// own.
    package var link: SimulatedLink?

    public init(openSeconds: Double, readSeconds: Double) {
        self.openSeconds = openSeconds
        self.readSeconds = readSeconds
    }

    /// Waits as reading `blocks` blocks takes: on the shared link, behind every block asked for
    /// before them, or on a link of its own.
    package func wait(blocks: Int) {
        guard blocks > 0 else { return }
        if let link {
            link.carry(seconds: readSeconds * Double(blocks))
        } else {
            Thread.sleep(forTimeInterval: readSeconds * Double(blocks))
        }
    }
}

/// A link that carries one request at a time, in the order they were asked, for benchmarks
/// and tests: two readers on it each wait for the other's requests, as on a real share. Each
/// request ends at a time set when it is asked, on a strict timer: a utility thread's sleep
/// wakes about 100 ms late, which a read from a share doesn't. `freeAt` is guarded by `lock`.
package final class SimulatedLink: @unchecked Sendable {
    /// When the last request asked ends, on the uptime clock.
    private var freeAt = 0.0
    private let lock = NSLock()

    package init() {}

    /// Waits for the requests asked before this one, then holds the link for `seconds`.
    package func carry(seconds: Double) {
        let ends = lock.withLock {
            freeAt = max(freeAt, ProcessInfo.processInfo.systemUptime) + seconds
            return freeAt
        }
        let left = ends - ProcessInfo.processInfo.systemUptime
        guard left > 0 else { return }
        let done = DispatchSemaphore(value: 0)
        let timer = DispatchSource.makeTimerSource(
            flags: .strict, queue: .global(qos: .userInteractive))
        timer.schedule(deadline: .now() + left, leeway: .nanoseconds(0))
        timer.setEventHandler { done.signal() }
        timer.resume()
        done.wait()
        timer.cancel()
    }
}

/// A file AudioToolbox reads through callbacks, each of which first waits: `FileLatency`'s
/// time, or until the bytes it asks for have been written.
private final class WaitingFile {
    private let descriptor: Int32
    private let size: Int64
    /// Called before each read with where it starts and how many bytes it asks for, on the
    /// thread that reads the file; false fails the read.
    private let before: (_ position: Int64, _ count: Int64) -> Bool
    private var audioFile: AudioFileID?

    init(url: URL, latency: FileLatency) throws {
        Thread.sleep(forTimeInterval: latency.openSeconds)
        descriptor = try Self.open(url)
        var status = stat()
        guard fstat(descriptor, &status) == 0 else {
            Darwin.close(descriptor)
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        size = Int64(status.st_size)
        // The blocks read so far.
        var fetched: Set<Int64> = []
        before = { position, count in
            guard count > 0 else { return true }
            let blocks =
                position / FileLatency.blockBytes...(position + count - 1)
                / FileLatency.blockBytes
            for block in blocks where fetched.insert(block).inserted {
                latency.wait(blocks: 1)
                latency.blockRead()
            }
            return true
        }
    }

    init(url: URL, sizeBytes: Int64, available: @escaping (_ end: Int64) -> Bool) throws {
        descriptor = try Self.open(url)
        size = sizeBytes
        // AudioToolbox asks past the end at times; only what the file will hold is waited for.
        before = { position, count in available(min(sizeBytes, position + count)) }
    }

    private static func open(_ url: URL) throws -> Int32 {
        let descriptor = Darwin.open(url.path, O_RDONLY | O_NOFOLLOW)
        guard descriptor >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        var status = stat()
        guard fstat(descriptor, &status) == 0, status.st_mode & S_IFMT == S_IFREG else {
            Darwin.close(descriptor)
            throw POSIXError(.EINVAL)
        }
        return descriptor
    }

    /// Opens the file for AudioToolbox, which reads it through this object until `close()`.
    func openAudioFile() throws -> AudioFileID {
        let read: AudioFile_ReadProc = { client, position, count, buffer, actual in
            let file = Unmanaged<WaitingFile>.fromOpaque(client).takeUnretainedValue()
            guard file.before(position, Int64(count)) else {
                actual.pointee = 0
                return OSStatus(kAudioFileUnspecifiedError)
            }
            let bytes = pread(file.descriptor, buffer, Int(count), position)
            guard bytes >= 0 else {
                actual.pointee = 0
                return OSStatus(kAudioFileUnspecifiedError)
            }
            actual.pointee = UInt32(bytes)
            return noErr
        }
        let size: AudioFile_GetSizeProc = { client in
            Unmanaged<WaitingFile>.fromOpaque(client).takeUnretainedValue().size
        }
        var opened: AudioFileID?
        try throwIfError(
            "AudioFileOpenWithCallbacks",
            AudioFileOpenWithCallbacks(
                Unmanaged.passUnretained(self).toOpaque(), read, nil, size, nil, 0, &opened))
        audioFile = opened
        return opened!
    }

    func close() {
        if let audioFile { AudioFileClose(audioFile) }
        Darwin.close(descriptor)
    }
}
