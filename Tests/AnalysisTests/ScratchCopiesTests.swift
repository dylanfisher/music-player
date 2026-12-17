import Foundation
import HALOutput
import Testing

@testable import Analysis

/// The scratch copies of tracks on a network volume (ADR 0419): a temporary folder stands in
/// for the share and for the Caches folder.
struct ScratchCopiesTests {
    private let unheard: @Sendable (Double) -> Void = { _ in }

    /// A folder of its own with one file in it, and copies into a subfolder.
    private struct Folder {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("scratch-copies-\(UUID().uuidString)", isDirectory: true)
        var copies: URL { directory.appendingPathComponent("Copies", isDirectory: true) }
        var file: URL { directory.appendingPathComponent("track.flac", isDirectory: false) }

        init() throws {
            try FileManager.default.createDirectory(
                at: directory, withIntermediateDirectories: true)
            try Data(repeating: 7, count: 100_000).write(to: file)
        }

        func scratch() -> ScratchCopies {
            ScratchCopies(
                directory: copies, isLocal: { _ in false }, latency: nil,
                readOriginal: { _, _ in })
        }

        func left() -> [String] {
            (try? FileManager.default.contentsOfDirectory(atPath: copies.path)) ?? []
        }
    }

    /// Whether the bodies may end, from any thread. `open` is guarded by `lock`.
    private final class Gate: @unchecked Sendable {
        private let lock = NSLock()
        private var open = false
        private var inside = 0

        var entered: Int { lock.withLock { inside } }
        func release() { lock.withLock { open = true } }

        /// Counts the body in, then waits, up to 60 s, until released.
        func pass() async throws {
            lock.withLock { inside += 1 }
            for _ in 0..<6000 where !lock.withLock({ open }) {
                try await Task.sleep(nanoseconds: 10_000_000)
            }
        }
    }

    /// Waits, up to 60 s, for `done`.
    private func waitFor(_ done: () async -> Bool) async throws {
        for _ in 0..<6000 where await !done() { try await Task.sleep(nanoseconds: 10_000_000) }
    }

    /// Two copies at a time: a third ask waits, without a copy, until one of them ends, and
    /// every copy is gone once they have. Fails if `filesAtOnce` isn't kept or a copy is kept.
    @Test func atMostTwoCopiesAreKeptAtOnce() async throws {
        let folder = try Folder()
        let scratch = folder.scratch()
        let gate = Gate()
        let tasks = (0..<3).map { _ in
            Task {
                try await scratch.reading(
                    folder.file, clock: steadySeconds, progress: unheard, fetched: unheard
                ) { copy, fetch in
                    #expect(fetch != nil)
                    try await fetch?.whole()
                    #expect(try Data(contentsOf: copy) == Data(contentsOf: folder.file))
                    try await gate.pass()
                    return copy
                }
            }
        }
        try await waitFor {
            let waiting = await scratch.waitingCount
            return gate.entered == 2 && waiting == 1
        }
        #expect(gate.entered == 2 && folder.left().count == 2)
        gate.release()
        var copies: Set<URL> = []
        for task in tasks { copies.insert(try await task.value) }
        #expect(copies.count == 3 && gate.entered == 3)
        #expect(folder.left().isEmpty)
    }

    /// Copies of a file in several reads, slowed as on a share, with `readOriginal` hearing
    /// each read.
    private func slowScratch(
        _ folder: Folder, readOriginal: @escaping @Sendable (URL, Int) -> Void = { _, _ in }
    ) throws -> ScratchCopies {
        try Data(repeating: 7, count: 3 * ScratchCopies.readBytes).write(to: folder.file)
        return ScratchCopies(
            directory: folder.copies, isLocal: { _ in false },
            latency: FileLatency(openSeconds: 0, readSeconds: 0.02), readOriginal: readOriginal)
    }

    /// The body runs while the copy is fetched, and reads its first bytes before the rest
    /// have come (ADR 0427). Fails if the body waits for the whole copy, as it once did.
    @Test(.timeLimit(.minutes(1))) func theBodyReadsTheCopyAsItIsFetched() async throws {
        let folder = try Folder()
        let scratch = try slowScratch(folder)
        let wholeAtFirstBytes = try await scratch.reading(
            folder.file, clock: steadySeconds, progress: unheard, fetched: unheard
        ) { copy, fetch in
            let fetch = try #require(fetch)
            #expect(fetch.available(through: 1))
            let whole = fetch.isWhole
            try await fetch.whole()
            #expect(try Data(contentsOf: copy) == Data(contentsOf: folder.file))
            return whole
        }
        #expect(!wholeAtFirstBytes)
        #expect(folder.left().isEmpty)
    }

    private struct Unread: Error {}

    /// A file that shrinks while it is copied fails the copy: a reader waiting for bytes past
    /// its new end hears it at once, and the copy's error is what the ask throws, not the
    /// reader's (ADR 0427). Fails if `reading` throws the body's error over the fetch's.
    @Test(.timeLimit(.minutes(1))) func aCopyThatFailsIsWhyItsReaderFails() async throws {
        let folder = try Folder()
        let scratch = try slowScratch(folder) { file, _ in
            // The test's own temporary file, cut after its first read.
            truncate(file.path, off_t(ScratchCopies.readBytes + 1000))
        }
        await #expect(throws: ScratchCopyError.self) {
            try await scratch.reading(
                folder.file, clock: steadySeconds, progress: unheard, fetched: unheard
            ) { _, fetch in
                guard let fetch, fetch.available(through: fetch.sizeBytes) else { throw Unread() }
                return true
            }
        }
        #expect(folder.left().isEmpty)
    }

    /// A sweep removes what an earlier run left in the folder, and a copy asked for after it
    /// starts waits for it, so the sweep never takes a copy in use.
    @Test func theSweepRemovesLeftoversBeforeTheFirstCopy() async throws {
        let folder = try Folder()
        try FileManager.default.createDirectory(
            at: folder.copies, withIntermediateDirectories: true)
        for name in [".left.flac", ".other.wav"] {
            try Data([1, 2, 3]).write(
                to: folder.copies.appendingPathComponent(name, isDirectory: false))
        }
        let scratch = folder.scratch()
        scratch.sweepInBackground()
        let seen = try await scratch.reading(
            folder.file, clock: steadySeconds, progress: unheard, fetched: unheard
        ) { copy, _ in folder.left() == [copy.lastPathComponent] }
        #expect(seen)
        #expect(folder.left().isEmpty)
    }
}
