import Foundation
import HALOutput
import Log

private let logger = moduleLogger()

/// Local copies of tracks on a network volume, for the song map's readers (ADR 0419): the
/// map's decode, Music Understanding and SoundAnalysis each read a file through, and on a share
/// each read is a trip over the link, so the file's bytes are fetched once, in large
/// sequential reads, into a scratch file of the app's own, and every reader reads that. The
/// original is only read: never written, renamed or deleted. A scratch file is deleted when
/// the work on it ends, however it ends, and the folder is swept of any a quit left behind
/// before the first copy. A copy's name is hidden, so a folder scan never lists it. At most `filesAtOnce` are kept at a time; an ask past that waits.
/// A file on a local volume is read where it is. Safe to use from any thread.
package final class ScratchCopies: Sendable {
    /// The track playing and one more: one ahead, or one skipped that runs on to its store.
    static let filesAtOnce = 2
    /// Each read from the share. macOS's SMB client asks for up to 8 MB at a time from a
    /// server that allows it, and a large read keeps the link busy between round trips.
    static let readBytes = 4 << 20

    let directory: URL
    /// Whether a file's volume is local, nil where the system doesn't say.
    private let isLocal: @Sendable (URL) throws -> Bool?
    /// Makes every copy wait as on a network volume, for benchmarks; a file is copied then
    /// wherever it is.
    private let latency: FileLatency?
    /// Hears each read of an original: its URL and the bytes it gave; for tests.
    private let readOriginal: @Sendable (URL, Int) -> Void
    private let turns = Turns(limit: filesAtOnce)
    private let sweeping = Sweeping()

    package convenience init(directory: URL, latency: FileLatency? = nil) {
        self.init(
            directory: directory,
            isLocal: { try $0.resourceValues(forKeys: [.volumeIsLocalKey]).volumeIsLocal },
            latency: latency, readOriginal: { _, _ in })
    }

    init(
        directory: URL, isLocal: @escaping @Sendable (URL) throws -> Bool?,
        latency: FileLatency?, readOriginal: @escaping @Sendable (URL, Int) -> Void
    ) {
        self.directory = directory
        self.isLocal = isLocal
        self.latency = latency
        self.readOriginal = readOriginal
    }

    /// How many asks wait for a copy.
    var waitingCount: Int {
        get async { await turns.waitingCount }
    }

    /// Removes, on a task of its own, every file in the folder: what a run that quit while it
    /// mapped left there. A copy asked for meanwhile waits for it.
    func sweepInBackground() {
        let directory = directory
        sweeping.start { Self.sweep(directory) }
    }

    /// Runs `body` on the bytes of `file`: a scratch copy of them when the file is on a network
    /// volume, the file itself on a local one. `body` hears the URL to read and whether it is a
    /// copy. `fetched` hears the seconds the copy took on `clock`, once it is whole; nothing
    /// for a local file. `progress` hears the share copied. The copy is deleted once `body`
    /// returns or throws, and when the copy fails or is cancelled. Throws what the copy throws,
    /// or what `body` throws.
    func reading<T: Sendable>(
        _ file: URL, clock: @escaping @Sendable () -> Double,
        progress: @escaping @Sendable (Double) -> Void,
        fetched: @escaping @Sendable (Double) -> Void,
        _ body: @escaping @Sendable (URL, _ copied: Bool) async throws -> T
    ) async throws -> T {
        if latency == nil, try await offMain({ try self.isLocal(file) }) != false {
            return try await body(file, false)
        }
        await sweeping.done()
        return try await turns.take {
            let started = clock()
            let copy = try await offMain { try self.copy(file, progress: progress) }
            defer { self.remove(copy) }
            fetched(clock() - started)
            return try await body(copy, true)
        }
    }

    /// Copies `file` into a new scratch file, in `readBytes` reads, checking for a cancel
    /// between them, and returns the copy. A copy that fails or is cancelled is removed.
    private func copy(_ file: URL, progress: (Double) -> Void) throws -> URL {
        if let latency { Thread.sleep(forTimeInterval: latency.openSeconds) }
        let source = Darwin.open(file.path, O_RDONLY | O_NOFOLLOW)
        guard source >= 0 else { throw posixError() }
        defer { Darwin.close(source) }
        var status = stat()
        guard fstat(source, &status) == 0 else { throw posixError() }
        guard status.st_mode & S_IFMT == S_IFREG else { throw POSIXError(.EINVAL) }
        let size = Int(status.st_size)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let copy = directory.appendingPathComponent(
            "." + UUID().uuidString
                + (file.pathExtension.isEmpty ? "" : "." + file.pathExtension),
            isDirectory: false)
        let target = Darwin.open(copy.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0o600)
        guard target >= 0 else { throw posixError() }
        do {
            defer { Darwin.close(target) }
            try pump(from: file, source, size: size, to: target, progress: progress)
        } catch {
            remove(copy)
            throw error
        }
        return copy
    }

    /// Reads `source`, `size` bytes, into `target`.
    private func pump(
        from file: URL, _ source: Int32, size: Int, to target: Int32,
        progress: (Double) -> Void
    ) throws {
        let buffer = UnsafeMutableRawPointer.allocate(byteCount: Self.readBytes, alignment: 16)
        defer { buffer.deallocate() }
        var copied = 0
        while true {
            try Task.checkCancellation()
            let got = Darwin.read(source, buffer, Self.readBytes)
            if got < 0, errno == EINTR { continue }
            guard got >= 0 else { throw posixError() }
            guard got > 0 else { break }
            if let latency {
                let blocks = (got + Int(FileLatency.blockBytes) - 1) / Int(FileLatency.blockBytes)
                Thread.sleep(forTimeInterval: latency.readSeconds * Double(blocks))
            }
            readOriginal(file, got)
            var written = 0
            while written < got {
                let wrote = Darwin.write(target, buffer + written, got - written)
                if wrote < 0, errno == EINTR { continue }
                guard wrote > 0 else { throw posixError() }
                written += wrote
            }
            copied += got
            if size > 0 { progress(min(1, Double(copied) / Double(size))) }
        }
        guard copied == size else { throw ScratchCopyError.changedWhileCopied(file.path) }
    }

    /// Removes `copy`, logging a failure: the next sweep takes a file left behind.
    private func remove(_ copy: URL) {
        do {
            try FileManager.default.removeItem(at: copy)
        } catch {
            logger.error("couldn't remove the scratch copy \(copy.lastPathComponent): \(error)")
        }
    }

    private func posixError() -> any Error {
        POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }

    static func sweep(_ directory: URL) {
        let names: [String]
        do {
            names = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        } catch CocoaError.fileReadNoSuchFile {
            return
        } catch {
            logger.error("couldn't list the scratch copies: \(error)")
            return
        }
        for name in names {
            do {
                try FileManager.default.removeItem(
                    at: directory.appendingPathComponent(name, isDirectory: false))
            } catch {
                logger.error("couldn't remove the scratch copy \(name): \(error)")
            }
        }
    }
}

/// A file's size changed while it was copied, so the copy isn't the file the map is keyed by.
enum ScratchCopyError: Error, CustomStringConvertible {
    case changedWhileCopied(String)

    var description: String {
        switch self {
        case .changedWhileCopied(let path): "\(path) changed while it was copied"
        }
    }
}

/// The sweep under way, which copies wait for. `task` is guarded by `lock`.
private final class Sweeping: @unchecked Sendable {
    private let lock = NSLock()
    private var task: Task<Void, Never>?

    func start(_ body: @escaping @Sendable () -> Void) {
        lock.withLock { task = Task.detached(priority: .utility) { body() } }
    }

    func done() async {
        await lock.withLock { task }?.value
    }
}
