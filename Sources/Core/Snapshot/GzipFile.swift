import Foundation
import zlib

/// Whole files to and from gzip with the system zlib, a chunk at a time, for the index's
/// snapshots (ADR 0142). The Discogs dumps' reader stays in `Discogs`: it hashes, counts and
/// resumes as it reads, which a snapshot needs none of.
enum GzipFile {
    /// How much is read from a file, and written, at a time.
    static let chunkBytes = 1 << 20
    /// The most a snapshot may unpack to, 4 GiB: about forty times this library's index, and
    /// short of filling the disk with a few kilobytes that expand without end.
    static let maxUnpackedBytes = 4 << 30
    /// zlib's default level: most of the size of level 9 at a fraction of the time.
    private static let level: Int32 = 6
    /// 15 + 16: the largest window, with gzip's header and trailer rather than zlib's.
    private static let gzipWindowBits: Int32 = 15 + 16

    /// Writes `source` compressed to a new file at `destination`.
    static func compress(_ source: URL, to destination: URL) throws(SnapshotError) {
        var stream = z_stream()
        let started = deflateInit2_(
            &stream, level, Z_DEFLATED, gzipWindowBits, 8, Z_DEFAULT_STRATEGY, ZLIB_VERSION,
            Int32(MemoryLayout<z_stream>.size))
        guard started == Z_OK else { preconditionFailure("deflateInit2 returned \(started)") }
        defer { deflateEnd(&stream) }
        let files = try FilePair(source, destination)
        var finishing = false
        while !finishing {
            let count = try files.read()
            finishing = count < chunkBytes
            stream.next_in = files.input
            stream.avail_in = UInt32(count)
            // Until deflate leaves room in the output: it has taken all the input then, and
            // when finishing, written the trailer.
            repeat {
                stream.next_out = files.output
                stream.avail_out = UInt32(chunkBytes)
                let result = deflate(&stream, finishing ? Z_FINISH : Z_NO_FLUSH)
                guard result != Z_STREAM_ERROR else {
                    preconditionFailure("deflate returned Z_STREAM_ERROR")
                }
                try files.write(chunkBytes - Int(stream.avail_out))
            } while stream.avail_out == 0
        }
        try files.finish()
    }

    /// Writes `source`, a gzip file, uncompressed to a new file at `destination`. zlib checks
    /// the trailer's CRC and length; a file that ends early, has bytes after its trailer, or
    /// unpacks to more than `limit` bytes throws, and the caller deletes what was written.
    static func decompress(
        _ source: URL, to destination: URL, limit: Int = maxUnpackedBytes
    ) throws(SnapshotError) {
        var stream = z_stream()
        let started = inflateInit2_(
            &stream, gzipWindowBits, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size))
        guard started == Z_OK else { preconditionFailure("inflateInit2 returned \(started)") }
        defer { inflateEnd(&stream) }
        let name = source.lastPathComponent
        let files = try FilePair(source, destination)
        var ended = false
        var written = 0
        while true {
            let read = try files.read()
            if read == 0 { break }
            guard !ended else { throw .gzip(name, "it has data after its end") }
            stream.next_in = files.input
            stream.avail_in = UInt32(read)
            repeat {
                stream.next_out = files.output
                stream.avail_out = UInt32(chunkBytes)
                let result = inflate(&stream, Z_NO_FLUSH)
                switch result {
                case Z_OK, Z_BUF_ERROR: break
                case Z_STREAM_END: ended = true
                default:
                    let reason = stream.msg.map { String(cString: $0) }
                    throw .gzip(name, reason ?? "inflate returned \(result)")
                }
                let count = chunkBytes - Int(stream.avail_out)
                written += count
                guard written <= limit else {
                    throw .file(source.path, "it's too large: it unpacks to over \(limit) bytes")
                }
                try files.write(count)
            } while stream.avail_out == 0 && !ended
            if ended, stream.avail_in > 0 { throw .gzip(name, "it has data after its end") }
        }
        guard ended else { throw .gzip(name, "it ends early") }
        try files.finish()
    }
}

/// The file a gzip pass reads and the new one it writes, and the buffers between, each used
/// again for every chunk.
private final class FilePair {
    let input = UnsafeMutablePointer<UInt8>.allocate(capacity: GzipFile.chunkBytes)
    let output = UnsafeMutablePointer<UInt8>.allocate(capacity: GzipFile.chunkBytes)
    private let source: URL
    private let destination: URL
    private let reader: FileHandle
    private let writer: FileHandle
    /// Set by `finish` once the writer is closed: it closes the reader too, and says if either
    /// close failed.
    private var closed = false

    init(_ source: URL, _ destination: URL) throws(SnapshotError) {
        self.source = source
        self.destination = destination
        do {
            reader = try FileHandle(forReadingFrom: source)
        } catch {
            input.deallocate()
            output.deallocate()
            throw .file(source.path, error.localizedDescription)
        }
        guard FileManager.default.createFile(atPath: destination.path, contents: nil),
            let writer = FileHandle(forWritingAtPath: destination.path)
        else {
            input.deallocate()
            output.deallocate()
            throw .file(destination.path, "it couldn't be made")
        }
        self.writer = writer
    }

    deinit {
        input.deallocate()
        output.deallocate()
        guard !closed else { return }
        // Reached only after a throw, which says what went wrong, and the caller deletes the
        // file written; a close that fails too changes neither.
        try? reader.close()
        try? writer.close()  // As the reader's, above.
    }

    /// Reads the next chunk of the source into `input` and returns its length, short of
    /// `chunkBytes` only at the end.
    func read() throws(SnapshotError) -> Int {
        var count = 0
        while count < GzipFile.chunkBytes {
            let read = Darwin.read(
                reader.fileDescriptor, input + count, GzipFile.chunkBytes - count)
            if read == 0 { break }
            guard read > 0 else {
                if errno == EINTR { continue }
                // As FileHandle words it.
                throw .file(
                    source.path,
                    POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO).localizedDescription)
            }
            count += read
        }
        return count
    }

    /// Appends the first `count` bytes of `output` to the destination.
    func write(_ count: Int) throws(SnapshotError) {
        guard count > 0 else { return }
        do {
            try writer.write(
                contentsOf: Data(bytesNoCopy: output, count: count, deallocator: .none))
        } catch {
            throw .file(destination.path, error.localizedDescription)
        }
    }

    /// Flushes the destination to the disk, so a rename after it can't leave a short file, and
    /// closes both files. A close that fails, as one can when the disk is full, throws, so the
    /// file isn't taken for whole.
    func finish() throws(SnapshotError) {
        do {
            try writer.synchronize()
            try writer.close()
        } catch {
            throw .file(destination.path, error.localizedDescription)
        }
        closed = true
        do {
            try reader.close()
        } catch {
            throw .file(source.path, error.localizedDescription)
        }
    }
}
