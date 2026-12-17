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
/// before the first copy. A copy's name is hidden, so a folder scan never lists it. At most `filesAtOnce` are
/// kept at a time; an ask past that waits.
/// A file on a local volume is read where it is. Safe to use from any thread.
package final class ScratchCopies: Sendable {
    /// The track playing and one more: one ahead, or one skipped that runs on to its store.
    static let filesAtOnce = 2
    /// Each read from the share. Playback waits on the fetch (ADR 0431), so a read takes no
    /// longer than the ring buffer holds even on a link near the file's rate: 5 s at 0.2 MB/s,
    /// where a 4 MB read took 20 s.
    static let readBytes = 1 << 20

    let directory: URL
    /// Whether a file's volume is local, nil where the system doesn't say.
    private let isLocal: @Sendable (URL) throws -> Bool?
    /// Makes every copy wait as on a network volume, for benchmarks; a file is copied then
    /// wherever it is.
    private let latency: FileLatency?
    /// Hears each read of an original: its URL and the bytes it gave; for tests.
    private let readOriginal: @Sendable (URL, Int) -> Void
    /// How long a reader of a copy waits with no bytes coming before it fails
    /// (`ScratchFetch.available(through:)`).
    private let stallSeconds: Double
    /// The priority of its steps on tasks of their own: utility, under playback and the UI.
    private let priority: TaskPriority
    private let turns = Turns(limit: filesAtOnce)
    private let sweeping = Sweeping()
    /// Where each copy is listed while it exists, so playback can read it (ADR 0431).
    private let listed: LocalCopies?

    /// `listed` hears each copy for as long as it exists.
    package convenience init(
        directory: URL, listed: LocalCopies? = nil, latency: FileLatency? = nil
    ) {
        self.init(
            directory: directory,
            isLocal: { try $0.resourceValues(forKeys: [.volumeIsLocalKey]).volumeIsLocal },
            listed: listed, latency: latency, readOriginal: { _, _ in })
    }

    init(
        directory: URL, isLocal: @escaping @Sendable (URL) throws -> Bool?,
        listed: LocalCopies? = nil, latency: FileLatency?,
        readOriginal: @escaping @Sendable (URL, Int) -> Void,
        stallSeconds: Double = ScratchFetch.stallSeconds, priority: TaskPriority = .utility
    ) {
        self.directory = directory
        self.isLocal = isLocal
        self.listed = listed
        self.latency = latency
        self.readOriginal = readOriginal
        self.stallSeconds = stallSeconds
        self.priority = priority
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
    /// volume, the file itself on a local one. `body` hears the URL to read and, for a copy,
    /// the fetch that fills it, which runs beside `body` (ADR 0427): `body` reads the copy as
    /// its bytes arrive (`ScratchFetch.available(through:)`) or waits for it whole. `fetched`
    /// hears the seconds the copy took on `clock`, once it is whole; nothing for a local file.
    /// `progress` hears the share copied. The fetch is stopped when `body` throws or the task
    /// is cancelled, and the copy is deleted once both have ended. Throws what the copy throws,
    /// or what `body` throws; a copy that is whole only when `body` returns, or a failed copy.
    func reading<T: Sendable>(
        _ file: URL, clock: @escaping @Sendable () -> Double,
        progress: @escaping @Sendable (Double) -> Void,
        fetched: @escaping @Sendable (Double) -> Void,
        _ body: @escaping @Sendable (URL, ScratchFetch?) async throws -> T
    ) async throws -> T {
        if latency == nil,
            try await offMain(priority: priority, { try self.isLocal(file) }) != false
        {
            return try await body(file, nil)
        }
        await sweeping.done()
        return try await turns.take {
            let started = clock()
            let opened = try await offMain(priority: priority) { try self.open(file) }
            let fetch = opened.fetch
            listed?.add(opened.copy, of: file, fetch)
            // On a thread of its own, started before anything waits for it: its readers block
            // threads of the tasks' pool and of the dispatch queues, and a fetch queued behind
            // them could find none free and never run (ADR 0427).
            let pumping = Thread {
                let outcome = Result { try self.pump(file, opened, progress: progress) }
                if case .success = outcome { fetched(clock() - started) }
                fetch.end(outcome)
            }
            pumping.name = "scratch copy fetch"
            pumping.qualityOfService = .utility
            pumping.start()
            do {
                let value = try await withTaskCancellationHandler {
                    try await body(opened.copy, fetch)
                } onCancel: {
                    fetch.stop()
                }
                await fetch.ended()
                remove(opened.copy, of: file)
                if let failure = fetch.failure { throw failure }
                return value
            } catch {
                // A fetch that failed, or was stopped by a cancel, is why `body` failed.
                let failure = fetch.failure
                fetch.stop()
                await fetch.ended()
                remove(opened.copy, of: file)
                throw failure ?? error
            }
        }
    }

    /// An original opened for its copy, and the new scratch file it is copied into.
    private struct Opened: Sendable {
        var copy: URL
        var source: Int32
        var target: Int32
        var fetch: ScratchFetch
    }

    /// Opens `file` and a new scratch file for its copy.
    private func open(_ file: URL) throws -> Opened {
        if let latency { Thread.sleep(forTimeInterval: latency.openSeconds) }
        let source = Darwin.open(file.path, O_RDONLY | O_NOFOLLOW)
        guard source >= 0 else { throw posixError() }
        do {
            var status = stat()
            guard fstat(source, &status) == 0 else { throw posixError() }
            guard status.st_mode & S_IFMT == S_IFREG else { throw POSIXError(.EINVAL) }
            try FileManager.default.createDirectory(
                at: directory, withIntermediateDirectories: true)
            let copy = directory.appendingPathComponent(
                "." + UUID().uuidString
                    + (file.pathExtension.isEmpty ? "" : "." + file.pathExtension),
                isDirectory: false)
            let target = Darwin.open(copy.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0o600)
            guard target >= 0 else { throw posixError() }
            return Opened(
                copy: copy, source: source, target: target,
                fetch: ScratchFetch(
                    file: file, sizeBytes: Int64(status.st_size), stallSeconds: stallSeconds))
        } catch {
            Darwin.close(source)
            throw error
        }
    }

    /// Reads the original into its copy in `readBytes` reads, telling the fetch of each,
    /// checking between them whether it was stopped, and closes both.
    private func pump(_ file: URL, _ opened: Opened, progress: (Double) -> Void) throws {
        defer {
            Darwin.close(opened.source)
            Darwin.close(opened.target)
        }
        let size = Int(opened.fetch.sizeBytes)
        let buffer = UnsafeMutableRawPointer.allocate(byteCount: Self.readBytes, alignment: 16)
        defer { buffer.deallocate() }
        var copied = 0
        while true {
            if opened.fetch.isStopped { throw CancellationError() }
            let got = Darwin.read(opened.source, buffer, Self.readBytes)
            if got < 0, errno == EINTR { continue }
            guard got >= 0 else { throw posixError() }
            guard got > 0 else { break }
            latency?.wait(
                blocks: (got + Int(FileLatency.blockBytes) - 1) / Int(FileLatency.blockBytes))
            readOriginal(file, got)
            var written = 0
            while written < got {
                let wrote = Darwin.write(opened.target, buffer + written, got - written)
                if wrote < 0, errno == EINTR { continue }
                guard wrote > 0 else { throw posixError() }
                written += wrote
            }
            copied += got
            opened.fetch.add(Int64(got))
            if size > 0 { progress(min(1, Double(copied) / Double(size))) }
        }
        guard copied == size else { throw ScratchCopyError.changedWhileCopied(file.path) }
    }

    /// Takes `copy` off the list and removes it, logging a failure: the next sweep takes a file
    /// left behind. A reader that has it open, as playback may, reads on to its end.
    private func remove(_ copy: URL, of file: URL) {
        listed?.remove(copy, of: file)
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

/// A file's size changed while it was copied, so the copy isn't the file the map is keyed by;
/// or a reader of the copy waited `seconds` with no bytes coming (ADR 0427).
enum ScratchCopyError: Error, CustomStringConvertible {
    case changedWhileCopied(String)
    case stalled(String, awaited: Int64, copied: Int64, seconds: Double)

    var description: String {
        switch self {
        case .changedWhileCopied(let path): "\(path) changed while it was copied"
        case .stalled(let path, let awaited, let copied, let seconds):
            "no bytes of \(path) came for \(Int(seconds)) s while a reader waited for its first "
                + "\(awaited) bytes, \(copied) copied"
        }
    }
}

/// A scratch copy being fetched (ADR 0427): how many of its bytes are in so far, which a
/// reader may read up to as they come, and how the fetch ended. Safe to use from any thread;
/// every field is guarded by `condition`.
package final class ScratchFetch: FetchedBytes, @unchecked Sendable {
    /// How long a reader waits with no bytes coming before it fails: a share that hangs, or
    /// a fetch that never started, fails the map loudly rather than holding it for ever.
    static let stallSeconds = 120.0

    /// The original's size, and the copy's once it is whole.
    package let sizeBytes: Int64
    private let file: URL
    private let stallSeconds: Double
    private let condition = NSCondition()
    private var copied: Int64 = 0
    private var outcome: Result<Void, any Error>?
    /// Why a reader gave up waiting, which stops the fetch.
    private var stall: ScratchCopyError?
    private var stopped = false
    private var waiting: [UUID: CheckedContinuation<Void, any Error>] = [:]
    private var endings: [CheckedContinuation<Void, Never>] = []

    init(file: URL, sizeBytes: Int64, stallSeconds: Double) {
        self.file = file
        self.sizeBytes = sizeBytes
        self.stallSeconds = stallSeconds
    }

    /// Blocks until the copy holds the bytes up to `end`: true then, false once the fetch has
    /// failed or was stopped, or when no bytes have come for `stallSeconds`, which stops the
    /// fetch and makes `failure` say so.
    func available(through end: Int64) -> Bool {
        condition.lock()
        defer { condition.unlock() }
        var progress = (copied: copied, at: steadySeconds())
        while true {
            if case .failure = outcome { return false }
            if stall != nil { return false }
            if copied >= end || outcome != nil { return true }
            let now = steadySeconds()
            if copied != progress.copied { progress = (copied, now) }
            let left = progress.at + stallSeconds - now
            guard left > 0 else {
                stall = .stalled(
                    file.path, awaited: end, copied: copied, seconds: stallSeconds)
                stopped = true
                condition.broadcast()
                return false
            }
            condition.wait(until: Date(timeIntervalSinceNow: left))
        }
    }

    package var copiedBytes: Int64 {
        condition.lock()
        defer { condition.unlock() }
        return copied
    }

    /// Whether no more bytes are coming short of the whole copy: the fetch failed, or was
    /// stopped or stalled before it ended. A copy that came whole stays readable until it is
    /// removed, though a map that fails or is cancelled after the fetch stops it (ADR 0431).
    package var hasFailed: Bool {
        condition.lock()
        defer { condition.unlock() }
        switch outcome {
        case .success: return false
        case .failure: return true
        case nil: return stopped
        }
    }

    /// Whether the copy is whole.
    var isWhole: Bool {
        condition.lock()
        defer { condition.unlock() }
        if case .success = outcome { return true }
        return false
    }

    /// Why the fetch failed, or a reader gave up on it; nil while it runs and once it is
    /// whole.
    var failure: (any Error)? {
        condition.lock()
        defer { condition.unlock() }
        if let stall { return stall }
        if case .failure(let error) = outcome { return error }
        return nil
    }

    /// Waits for the copy to be whole. Throws what the fetch threw, or `CancellationError`
    /// when the task is cancelled first.
    func whole() async throws {
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation {
                (done: CheckedContinuation<Void, any Error>) in
                condition.lock()
                if let outcome {
                    condition.unlock()
                    done.resume(with: outcome)
                } else if Task.isCancelled {
                    condition.unlock()
                    done.resume(throwing: CancellationError())
                } else {
                    waiting[id] = done
                    condition.unlock()
                }
            }
        } onCancel: {
            condition.lock()
            let done = waiting.removeValue(forKey: id)
            condition.unlock()
            done?.resume(throwing: CancellationError())
        }
    }

    /// Waits for the fetch to end, however it ends.
    func ended() async {
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            condition.lock()
            if outcome == nil {
                endings.append(done)
                condition.unlock()
            } else {
                condition.unlock()
                done.resume()
            }
        }
    }

    /// Asks the fetch to stop before its next read.
    func stop() {
        condition.lock()
        stopped = true
        condition.unlock()
    }

    fileprivate var isStopped: Bool {
        condition.lock()
        defer { condition.unlock() }
        return stopped
    }

    fileprivate func add(_ bytes: Int64) {
        condition.lock()
        copied += bytes
        condition.broadcast()
        condition.unlock()
    }

    fileprivate func end(_ ended: Result<Void, any Error>) {
        condition.lock()
        outcome = ended
        let (done, ending) = (waiting.values, endings)
        (waiting, endings) = ([:], [])
        condition.broadcast()
        condition.unlock()
        for done in done { done.resume(with: ended) }
        for ending in ending { ending.resume() }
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
