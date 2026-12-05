import Metadata

/// One file system call the writer makes on a music file, its temp file or its folder. On a
/// NAS each is a round trip, and the bytes a read or write moves cross the network, so the
/// bench prices them as a NAS would and the tests count them (`WriteFaults.fileCall`).
package enum FileCall: Equatable, Sendable {
    /// `stat`, `access`, `ftruncate` or an attribute call.
    case metadata
    case open
    case close
    case read(bytes: Int)
    case write(bytes: Int)
    /// `fsync`, to the drive's cache.
    case flush
    /// `F_FULLFSYNC`, through the drive's cache, or `fsync` where the volume can't.
    case flushDrive
    /// A listing of a music file's folder.
    case list
    /// A clone of the whole file, which a volume that can't clone (SMB) has to copy instead.
    case clone(bytes: Int)
    case rename
    case remove
}

extension WriteFaults {
    func called(_ call: FileCall) { fileCall?(call) }
}

/// A music file read through `FileSource`, each read told to `faults`, so the parsers' reads
/// are counted with the writer's own. One that keeps its reads serves a range inside one it
/// already read from memory: the tag reader and the writer's parser each walk the same header
/// through readers of their own, and on a NAS each read is a round trip.
struct MeteredSource: ByteSource {
    let file: FileSource
    let faults: WriteFaults
    private let kept: KeptReads?

    init(path: String, faults: WriteFaults, keepsReads: Bool = false) throws(ParseFailure) {
        self.faults = faults
        faults.called(.open)
        // The descriptor closes when the source goes; on a NAS that's a round trip too.
        faults.called(.close)
        file = try FileSource(path: path)
        kept = keepsReads ? KeptReads() : nil
    }

    var size: Int { file.size }

    func read(_ range: Range<Int>) throws(ParseFailure) -> [UInt8] {
        if let bytes = kept?.bytes(range) { return bytes }
        faults.called(.read(bytes: range.count))
        let bytes = try file.read(range)
        kept?.keep(bytes, at: range.lowerBound)
        return bytes
    }
}

/// The reads a `MeteredSource` keeps, until they hold as much as one `ByteReader` reads at
/// once; later ones aren't kept.
private final class KeptReads {
    private var reads: [(start: Int, bytes: [UInt8])] = []
    private var total = 0

    func bytes(_ range: Range<Int>) -> [UInt8]? {
        for read in reads
        where read.start <= range.lowerBound && range.upperBound <= read.start + read.bytes.count {
            return Array(read.bytes[range.lowerBound - read.start..<range.upperBound - read.start])
        }
        return nil
    }

    func keep(_ bytes: [UInt8], at start: Int) {
        guard total + bytes.count <= ByteReader.maximumRangeBytes else { return }
        reads.append((start, bytes))
        total += bytes.count
    }
}
