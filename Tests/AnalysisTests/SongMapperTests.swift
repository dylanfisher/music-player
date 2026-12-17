import Foundation
import HALOutput
import Metadata
import Testing

@testable import Analysis
@testable import Fixtures

/// A folder of its own holding a WAV of `audio` at `factor` times its rate, and a mapper that
/// counts the files it maps and records the URLs it maps and the reads of the originals. With
/// `network`, or `latency`, the file is taken as on a network volume and copied to `copies`
/// (ADR 0419).
private struct Scratch {
    let directory: URL
    let file: URL
    let store: SongMapStore
    let copies: URL
    let mapper: SongMapper
    let mappings = Count()
    let mapped = URLs()
    let originalReads = OriginalReads()

    init(
        _ audio: SongAudio, factor: Int = 1, latency: FileLatency? = nil, network: Bool = false,
        readers: LayerReaders = .none, clock: @escaping @Sendable () -> Double = steadySeconds,
        beforeMapping: (@Sendable () -> Void)? = nil,
        readOriginal: @escaping @Sendable (URL, Int) -> Void = { _, _ in }
    ) throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("song-mapper-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        file = directory.appendingPathComponent("track.wav", isDirectory: false)
        try audio.writeWAV(to: file, factor: factor)
        store = SongMapStore(
            directory: directory.appendingPathComponent("SongMaps", isDirectory: true))
        copies = directory.appendingPathComponent("Scratch", isDirectory: true)
        let mappings = mappings
        let mapped = mapped
        let originalReads = originalReads
        mapper = SongMapper(
            store: store,
            scratch: ScratchCopies(
                directory: copies, isLocal: { _ in !network }, latency: latency,
                readOriginal: {
                    originalReads.add($0, bytes: $1)
                    readOriginal($0, $1)
                }, priority: .high),
            // Not utility, where the suite's long analyses fill every thread the pool has, and
            // a map's steps queued behind them for minutes in a whole run on a 10-core Mac.
            readers: readers, clock: clock, priority: .high,
            mapping: { file, fetch, progress, first, spent in
                mappings.add()
                mapped.add(file)
                if let beforeMapping {
                    // It holds a map once its file is fetched: on this thread, as a task waiting
                    // here could find no thread free to run on.
                    let until = Date(timeIntervalSinceNow: 60)
                    while let fetch, !fetch.isWhole, fetch.failure == nil, Date() < until {
                        usleep(1000)
                    }
                    beforeMapping()
                }
                return try mapFile(
                    at: file, fetch: fetch, clock: clock, progress: progress, first: first,
                    spent: spent)
            })
    }

    /// The scratch copies left in their folder.
    func copiesLeft() -> [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: copies.path)) ?? []
    }

    /// The map the store holds for `file`.
    func stored() throws -> SongMap? {
        store.map(path: file.path, stamp: try fileStamp(file.path))
    }

    func storedFiles() -> [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: store.directory.path)) ?? []
    }
}

private final class Shares: @unchecked Sendable {
    private let lock = NSLock()
    private var all: [Double] = []

    func append(_ share: Double) { lock.withLock { all.append(share) } }
    var values: [Double] { lock.withLock { all } }
}

private func clicks(bpm: Double, seconds: Double) -> SongAudio {
    var audio = SongAudio(seconds: seconds)
    for kick in stride(from: 0.5, to: seconds - 1, by: 60 / bpm) { audio.kick(at: kick, gain: 0.5) }
    return audio
}

/// The file's map is the samples' map, and a second ask comes from the store.
@Test func aFileIsMappedOnceAndThenFromTheStore() async throws {
    let audio = clicks(bpm: 128, seconds: 30)
    let scratch = try Scratch(audio)
    let first = Shares()
    let mapped = try await scratch.mapper.map(of: scratch.file.path) { first.append($0) }
    #expect(first.values.count > 10 && first.values.last == 1)
    #expect(scratch.storedFiles().count == 1)
    let beats = try #require(mapped.beats)
    #expect(abs(beats.bpm - 128) < 0.1)
    #expect(abs(beats.firstSeconds - 0.5) < 0.015)
    let second = Shares()
    #expect(try await scratch.mapper.map(of: scratch.file.path) { second.append($0) } == mapped)
    #expect(second.values == [1])
}

/// URLs handed to a reader, from any thread. `all` is guarded by `lock`.
private final class URLs: @unchecked Sendable {
    private let lock = NSLock()
    private var all: [URL] = []

    func add(_ url: URL) { lock.withLock { all.append(url) } }
    var values: [URL] { lock.withLock { all } }
}

/// The reads of original files by the scratch copies, each with its bytes. `all` is guarded
/// by `lock`.
private final class OriginalReads: @unchecked Sendable {
    private let lock = NSLock()
    private var all: [(url: URL, bytes: Int)] = []

    func add(_ url: URL, bytes: Int) { lock.withLock { all.append((url, bytes)) } }
    var count: Int { lock.withLock { all.count } }
    var bytes: Int { lock.withLock { all.map(\.bytes).reduce(0, +) } }
    var paths: Set<String> { lock.withLock { Set(all.map(\.url.path)) } }
}

/// What `first` was handed, in order. `handed` is guarded by `lock`.
private final class Handed: @unchecked Sendable {
    private let lock = NSLock()
    private var handed: [SongMap] = []

    func hand(_ map: SongMap) { lock.withLock { handed.append(map) } }
    var maps: [SongMap] { lock.withLock { handed } }
    var map: SongMap? { maps.last }
}

/// A clock that moves on a second each time it is read. `now` is guarded by `lock`.
private final class Ticks: @unchecked Sendable {
    private let lock = NSLock()
    private var now = 0.0

    var clock: @Sendable () -> Double {
        { [self] in
            lock.withLock {
                now += 1
                return now
            }
        }
    }
}

/// Each step of a map is timed on the mapper's clock, and the times kept for the panel
/// (ADR 0418): the reads, the analysis between them, the first part, the whole and each layer
/// reader, then a second ask from the store with nothing read.
@Test func aMapsStepsAreTimed() async throws {
    let readers = LayerReaders(
        instruments: { _ in SoundLayersTests.instrumentsJSON },
        sounds: { _ in SoundLayersTests.voiceWindows(8) { _ in 0.9 } })
    let ticks = Ticks()
    let scratch = try Scratch(
        clicks(bpm: 128, seconds: 6), readers: readers, clock: ticks.clock)
    let path = scratch.file.path
    _ = try await scratch.mapper.map(of: path)
    let timings = try #require(scratch.mapper.timings(of: path))
    #expect(timings.fileBytes == (try fileStamp(path)).sizeBytes)
    #expect(!timings.cached)
    // Every read and every hop's analysis is at least one tick.
    let read = try #require(timings.readSeconds)
    let analysis = try #require(timings.analysisSeconds)
    #expect(read >= 2 && analysis >= 1)
    let first = try #require(timings.firstSeconds)
    let whole = try #require(timings.wholeSeconds)
    let done = try #require(timings.doneSeconds)
    #expect(read + analysis < first && first < whole && whole < done)
    // The map's own reads tick the clock too while the readers run beside it.
    #expect((timings.instrumentsSeconds ?? 0) >= 1 && (timings.soundsSeconds ?? 0) >= 1)
    #expect(timings.line.contains("reads \(String(format: "%.1f", read)) s"))
    _ = try await scratch.mapper.map(of: path)
    let again = try #require(scratch.mapper.timings(of: path))
    #expect(again.cached && again.readSeconds == nil && again.firstSeconds == nil)
    #expect(again.line.hasSuffix("from the store"))
}

/// A map from the store goes to `first` whole, its deep map with it, as no part of it is
/// left to make.
@Test func aStoredMapIsHandedOnFirstWhole() async throws {
    let scratch = try Scratch(clicks(bpm: 128, seconds: 20))
    let mapped = try await scratch.mapper.map(of: scratch.file.path)
    let handed = Handed()
    let kept = try await scratch.mapper.map(of: scratch.file.path, first: { handed.hand($0) })
    #expect(kept == mapped)
    #expect(handed.map == mapped)
    #expect(handed.map?.deep != nil)
}

/// Counts, from any thread. `value` is guarded by `lock`.
private final class Count: @unchecked Sendable {
    private let lock = NSLock()
    private var counted = 0

    func add(_ amount: Int = 1) { lock.withLock { counted += amount } }
    var value: Int { lock.withLock { counted } }
}

/// A voice reader that holds until released or cancelled, up to 60 s, and on a cancel
/// takes 0.1 s more to stop, as a framework winding down does; it counts its calls and the
/// most running at once. Every field is guarded by `lock`.
private final class HeldReader: @unchecked Sendable {
    private let lock = NSLock()
    private var holding = true
    private var calls = 0
    private var running = 0
    private var most = 0
    private var cancels = 0

    var readers: LayerReaders {
        LayerReaders(instruments: nil, sounds: { [self] _ in try await read() })
    }
    var callCount: Int { lock.withLock { calls } }
    var mostAtOnce: Int { lock.withLock { most } }
    var runningCount: Int { lock.withLock { running } }
    var sawCancel: Bool { lock.withLock { cancels > 0 } }
    func release() { lock.withLock { holding = false } }

    private func read() async throws -> [SoundLabels.Window] {
        lock.withLock {
            calls += 1
            running += 1
            most = max(most, running)
        }
        defer { lock.withLock { running -= 1 } }
        do {
            for _ in 0..<6000 where lock.withLock({ holding }) {
                try await Task.sleep(nanoseconds: 10_000_000)
            }
        } catch {
            lock.withLock { cancels += 1 }
            usleep(100_000)
            throw error
        }
        return SoundLayersTests.voiceWindows(8) { _ in 0.9 }
    }
}

/// Waits for `done`, up to 60 s, which a Mac under load can need to map the file.
/// `body` on a task of its own at high priority, as the test's mapper runs its maps: a test
/// that times its own steps against the map's, or against a limit, isn't held up by the
/// suite's long analyses, which fill every thread the medium and utility pools have.
private func aboveTheSuite(_ body: @escaping @Sendable () async throws -> Void) async throws {
    try await Task(priority: .high) { try await body() }.value
}

private func waitFor(_ done: () throws -> Bool) async throws {
    for _ in 0..<6000 where try !done() { try await Task.sleep(nanoseconds: 10_000_000) }
}

/// The voice layer is read beside the map. `first` hears the map's first part, then the map
/// with its deep map before its layers, which is stored then and stored again with its layers
/// and names (ADR 0279, ADR 0310).
@Test func theLayersAreReadBesideTheMapAndStoredAgain() async throws {
    let reader = HeldReader()
    let scratch = try Scratch(clicks(bpm: 128, seconds: 6), readers: reader.readers)
    let handed = Handed()
    let task = Task {
        try await scratch.mapper.map(of: scratch.file.path) { _ in
        } first: {
            handed.hand($0)
        }
    }
    try await waitFor { handed.maps.count == 2 }
    #expect(handed.maps.map { $0.deep != nil } == [false, true])
    #expect(handed.maps.allSatisfy { $0.layers == nil })
    let early = try #require(try scratch.stored())
    #expect(early.deep != nil && early.layers == nil && !early.layersFailed)
    #expect(early.sounds == nil)
    reader.release()
    let mapped = try await task.value
    #expect(mapped.layers?.voice?.reader == .soundAnalysis)
    #expect(mapped.layers?.voice?.isPresent(at: 3) == true)
    // With them what SoundAnalysis names (ADR 0310): fails if `withLayers` stores no names.
    #expect(mapped.sounds.map { abs($0.score("rapping", at: 3) - 0.9) < 0.01 } == true)
    #expect(try scratch.stored() == mapped)
    #expect(scratch.storedFiles().count == 1)
}

/// A track skipped while its layers are read: the read stops at once, the deep map stays
/// stored, and the next ask maps nothing and reads only the layers.
@Test func aSkipDuringTheLayersKeepsTheDeepMap() async throws {
    try await aboveTheSuite {
        let reader = HeldReader()
        let scratch = try Scratch(clicks(bpm: 128, seconds: 6), readers: reader.readers)
        let task = Task { try await scratch.mapper.map(of: scratch.file.path) }
        try await waitFor { try scratch.stored() != nil && reader.callCount == 1 }
        let cancelled = Date()
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(Date().timeIntervalSince(cancelled) < 1)
        #expect(reader.sawCancel)
        reader.release()
        let again = try await scratch.mapper.map(of: scratch.file.path)
        #expect(scratch.mappings.value == 1)
        #expect(reader.callCount == 2)
        #expect(again.layers?.voice != nil)
    }
}

/// The next track's reader starts only once the last one's has stopped. Tracks skipped while
/// they wait for their turn leave at once and never start a reader. Three tracks, since asks
/// for one file wait for one map (ADR 0421).
@Test func successiveTracksDontReadAtOnce() async throws {
    let reader = HeldReader()
    let scratch = try Scratch(clicks(bpm: 128, seconds: 6), readers: reader.readers)
    let nexts = try (0..<3).map { index in
        let next = scratch.directory.appendingPathComponent(
            "next\(index).wav", isDirectory: false)
        try clicks(bpm: 100 + Double(index), seconds: 6).writeWAV(to: next)
        return next
    }
    let next = nexts[0]
    func waiting(_ count: Int) async throws {
        for _ in 0..<6000 where await scratch.mapper.waitingReaders != count {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
    }
    let playing = Task { try await scratch.mapper.map(of: scratch.file.path) }
    try await waitFor { reader.callCount == 1 }
    let skipped = nexts.map { next in Task { try await scratch.mapper.map(of: next.path) } }
    try await waiting(3)
    for task in skipped { task.cancel() }
    for task in skipped {
        await #expect(throws: CancellationError.self) { try await task.value }
    }
    #expect(reader.runningCount == 1 && reader.callCount == 1)
    let last = Task { try await scratch.mapper.map(of: next.path) }
    try await waiting(1)
    playing.cancel()
    reader.release()
    #expect(try await last.value.layers?.voice != nil)
    #expect(reader.callCount == 2 && reader.mostAtOnce == 1)
}

/// A reader that fails leaves the map whole without its layers, stored as failed, and isn't
/// asked again.
@Test func aFailedReaderIsStoredAndNotAskedAgain() async throws {
    let asks = Count()
    let readers = LayerReaders(
        instruments: { _ in
            asks.add()
            throw SoundReadingError.musicUnderstanding("written to fail")
        }, sounds: nil)
    let scratch = try Scratch(clicks(bpm: 128, seconds: 6), readers: readers)
    let mapped = try await scratch.mapper.map(of: scratch.file.path)
    #expect(mapped.deep != nil && mapped.layers == nil && mapped.layersFailed)
    #expect(try scratch.stored() == mapped)
    #expect(try await scratch.mapper.map(of: scratch.file.path) == mapped)
    #expect(asks.value == 1 && scratch.mappings.value == 1)
}

/// A 88.2 kHz file is brought down to the tap's rate first, and keeps its tempo and beats.
@Test func aHighRateFileIsDecimatedFirst() async throws {
    let scratch = try Scratch(clicks(bpm: 140, seconds: 30), factor: 2)
    let beats = try #require(try await scratch.mapper.map(of: scratch.file.path).beats)
    #expect(abs(beats.bpm - 140) < 0.1)
    #expect(abs(beats.firstSeconds - 0.5) < 0.015)
}

@Test func aChangedFileIsMappedAgain() async throws {
    let scratch = try Scratch(clicks(bpm: 128, seconds: 20))
    _ = try await scratch.mapper.map(of: scratch.file.path)
    try clicks(bpm: 100, seconds: 20).writeWAV(to: scratch.file)
    try FileManager.default.setAttributes(
        [.modificationDate: Date(timeIntervalSinceNow: 60)], ofItemAtPath: scratch.file.path)
    let again = try await scratch.mapper.map(of: scratch.file.path)
    #expect(abs((again.beats?.bpm ?? 0) - 100) < 0.1)
    #expect(scratch.storedFiles().count == 2)
}

/// Cancelling the task that awaits a map stops the read and stores nothing.
@Test func mappingIsCancelled() async throws {
    try await aboveTheSuite {
        let scratch = try Scratch(
            clicks(bpm: 128, seconds: 60), latency: FileLatency(openSeconds: 0, readSeconds: 0.05))
        let started = AsyncStream<Void>.makeStream()
        let task = Task {
            try await scratch.mapper.map(of: scratch.file.path) { share in
                if share > 0 { started.continuation.yield() }
            }
        }
        // Ends the wait if the map is done, or failed, before any share was read.
        Task {
            _ = try? await task.value
            started.continuation.finish()
        }
        for await _ in started.stream { break }
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(scratch.storedFiles().isEmpty)
        // The latency makes the file a network one: the cancel came during its fetch, which
        // stopped short of the whole file.
        #expect(scratch.originalReads.bytes < (try fileStamp(scratch.file.path)).sizeBytes)
        #expect(scratch.copiesLeft().isEmpty)
    }
}

@Test func aFileThatIsntAudioThrows() async throws {
    let scratch = try Scratch(clicks(bpm: 128, seconds: 5))
    try Data("not audio".utf8).write(to: scratch.file)
    await #expect(throws: (any Error).self) { try await scratch.mapper.map(of: scratch.file.path) }
    #expect(scratch.storedFiles().isEmpty)
}

/// The bytes and modification time of `file`, to show it untouched.
private func fingerprint(_ file: URL) throws -> (Data, FileStamp) {
    (try Data(contentsOf: file), try fileStamp(file.path))
}

/// A file on a network volume is read from it once, in large reads, into a scratch copy that
/// the map and both layer readers read; the copy is gone once the map is stored, and the
/// original is untouched (ADR 0419). Fails if a reader is handed the original, if the copy is
/// kept, or if the copy is read in small pieces or twice.
@Test func aNetworkFileIsFetchedOnceAndEveryReaderReadsTheCopy() async throws {
    let handed = URLs()
    let readers = LayerReaders(
        instruments: { file in
            handed.add(file)
            return SoundLayersTests.instrumentsJSON
        },
        sounds: { file in
            handed.add(file)
            return SoundLayersTests.voiceWindows(8) { _ in 0.9 }
        })
    let scratch = try Scratch(clicks(bpm: 128, seconds: 30), network: true, readers: readers)
    let (bytes, stamp) = try fingerprint(scratch.file)
    let mapped = try await scratch.mapper.map(of: scratch.file.path)
    #expect(mapped.layers?.voice != nil)
    #expect(scratch.originalReads.paths == [scratch.file.path])
    #expect(scratch.originalReads.bytes == bytes.count)
    let reads = (bytes.count + ScratchCopies.readBytes - 1) / ScratchCopies.readBytes
    #expect(scratch.originalReads.count == reads)
    let read = scratch.mapped.values + handed.values
    #expect(read.count == 3 && Set(read.map(\.path)).count == 1)
    #expect(read.first?.deletingLastPathComponent().path == scratch.copies.path)
    #expect(read.first?.lastPathComponent.hasPrefix(".") == true)
    #expect(read.first?.pathExtension == "wav")
    #expect(scratch.copiesLeft().isEmpty)
    let (after, afterStamp) = try fingerprint(scratch.file)
    #expect(after == bytes && afterStamp == stamp)
    #expect(try scratch.stored() == mapped)
    #expect(scratch.mapper.timings(of: scratch.file.path)?.fetchSeconds != nil)
}

/// A file on a local volume is read where it is: nothing is copied.
@Test func aLocalFileIsNotCopied() async throws {
    let scratch = try Scratch(clicks(bpm: 128, seconds: 6))
    _ = try await scratch.mapper.map(of: scratch.file.path)
    #expect(scratch.originalReads.count == 0)
    #expect(scratch.mapped.values.map(\.path) == [scratch.file.path])
    #expect(scratch.copiesLeft().isEmpty)
    #expect(scratch.mapper.timings(of: scratch.file.path)?.fetchSeconds == nil)
}

/// A copy whose map fails, and one of a file that can't be opened, leave no scratch file and
/// store nothing; the original is untouched.
@Test func aFailedMapOrFetchLeavesNoCopy() async throws {
    let scratch = try Scratch(clicks(bpm: 128, seconds: 5), network: true)
    try Data("not audio".utf8).write(to: scratch.file)
    let (bytes, stamp) = try fingerprint(scratch.file)
    await #expect(throws: (any Error).self) { try await scratch.mapper.map(of: scratch.file.path) }
    #expect(scratch.mappings.value == 1)
    #expect(scratch.copiesLeft().isEmpty && scratch.storedFiles().isEmpty)
    let (after, afterStamp) = try fingerprint(scratch.file)
    #expect(after == bytes && afterStamp == stamp)

    try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: scratch.file.path)
    defer {
        try? FileManager.default.setAttributes(  // try?: the folder is temporary
            [.posixPermissions: 0o644], ofItemAtPath: scratch.file.path)
    }
    await #expect(throws: POSIXError.self) { try await scratch.mapper.map(of: scratch.file.path) }
    #expect(scratch.mappings.value == 1)
    #expect(scratch.copiesLeft().isEmpty && scratch.storedFiles().isEmpty)
}

/// Holds each map, once its file is fetched, until released, up to 60 s, and counts the maps
/// that reached it. Every field is guarded by `lock`.
private final class MappingGate: @unchecked Sendable {
    private let lock = NSLock()
    private var open = false
    private var reached = 0

    var entered: Int { lock.withLock { reached } }
    func release() { lock.withLock { open = true } }

    /// Called on the map's own thread, which it holds.
    func pass() {
        lock.withLock { reached += 1 }
        for _ in 0..<6000 where !lock.withLock({ open }) { usleep(10_000) }
    }
}

/// A skip after the fetch lets the map run on to its store while the skipped ask returns at
/// once; coming back to the track waits for it and then finds its map stored, with no second
/// decode (ADR 0421). Fails if a cancel past the fetch stops the map, or if the ask waits
/// for it.
@Test func aSkipAfterTheFetchRunsOnToTheStore() async throws {
    let gate = MappingGate()
    let scratch = try Scratch(
        clicks(bpm: 128, seconds: 20), network: true, beforeMapping: gate.pass)
    let path = scratch.file.path
    let skipped = Task { try await scratch.mapper.map(of: path) }
    try await waitFor { gate.entered == 1 }
    skipped.cancel()
    // It returns while its map is still held at the gate.
    await #expect(throws: CancellationError.self) { try await skipped.value }
    #expect(scratch.mapper.stragglerCount == 1)
    let back = Task { try await scratch.mapper.map(of: path) }
    gate.release()
    let map = try await back.value
    #expect(map.deep != nil && scratch.mappings.value == 1)
    #expect(scratch.mapper.stragglerCount == 0)
    try await waitFor { scratch.copiesLeft().isEmpty }
    #expect(scratch.copiesLeft().isEmpty)
}

/// One skipped map runs on at a time: a second skipped past its fetch while the first runs
/// on is cancelled, waits for its map to stop, and stores nothing.
@Test func onlyOneSkippedMapRunsOn() async throws {
    let gate = MappingGate()
    let scratch = try Scratch(
        clicks(bpm: 128, seconds: 20), network: true, beforeMapping: gate.pass)
    let other = scratch.directory.appendingPathComponent("other.wav", isDirectory: false)
    try clicks(bpm: 100, seconds: 20).writeWAV(to: other)
    let first = Task { try await scratch.mapper.map(of: scratch.file.path) }
    try await waitFor { gate.entered == 1 }
    first.cancel()
    await #expect(throws: CancellationError.self) { try await first.value }
    let second = Task { try await scratch.mapper.map(of: other.path) }
    try await waitFor { gate.entered == 2 }
    second.cancel()
    #expect(scratch.mapper.stragglerCount == 1)
    gate.release()
    await #expect(throws: CancellationError.self) { try await second.value }
    try await waitFor { scratch.mapper.stragglerCount == 0 }
    #expect(try scratch.stored()?.deep != nil)
    #expect(scratch.storedFiles().count == 1)
    #expect(scratch.copiesLeft().isEmpty)
}

/// Two asks for one file wait for one map, and one of them cancelled leaves the other's.
@Test func asksForOneFileWaitForOneMap() async throws {
    let gate = MappingGate()
    let scratch = try Scratch(
        clicks(bpm: 128, seconds: 20), network: true, beforeMapping: gate.pass)
    let path = scratch.file.path
    let handed = Handed()
    let asks = [
        Task { try await scratch.mapper.map(of: path) },
        Task { try await scratch.mapper.map(of: path, first: { handed.hand($0) }) },
    ]
    try await waitFor { gate.entered == 1 && scratch.mapper.waitingAsks == 2 }
    asks[0].cancel()
    await #expect(throws: CancellationError.self) { try await asks[0].value }
    gate.release()
    let map = try await asks[1].value
    #expect(scratch.mappings.value == 1 && scratch.mapper.stragglerCount == 0)
    #expect(handed.maps.map { $0.deep != nil } == [false, true])
    #expect(map == (try scratch.stored()))
}

/// A file on a network volume is decoded as its copy's bytes arrive, and maps of the audio
/// decoded so far are handed on before the fetch ends, each partial and longer than the last;
/// the map stored and returned is the whole one (ADR 0427). Fails if no partial map is handed
/// on while the fetch runs (the `PartialMaps.hand` call dropped), or if the decoder doesn't
/// wait for the bytes it reads (`available` made to say yes at once: the decode reads a file
/// cut short).
@Test(.timeLimit(.minutes(2))) func aNetworkFileIsMappedInPartsWhileItIsFetched() async throws {
    try await aboveTheSuite {
        let handed = Handed()
        let copied = Count()
        // The fetch's last read waits, up to 90 s, for a partial map, so the decode is given
        // the time it needs beside the other tests.
        let scratch = try Scratch(
            clicks(bpm: 128, seconds: 50), network: true,
            readOriginal: { file, bytes in
                copied.add(bytes)
                let size = try? FileManager.default.attributesOfItem(atPath: file.path)[.size]
                guard copied.value == size as? Int else { return }
                let until = Date(timeIntervalSinceNow: 90)
                while !handed.maps.contains(where: \.partial), Date() < until { usleep(10_000) }
            })
        let map = try await scratch.mapper.map(of: scratch.file.path, first: { handed.hand($0) })
        let partials = handed.maps.filter(\.partial)
        #expect(!partials.isEmpty)
        let lengths = partials.map(\.durationSeconds)
        #expect(handed.maps.prefix(partials.count).map(\.partial) == partials.map { _ in true })
        #expect(partials.map(\.deep) == partials.map { _ in nil })
        #expect(lengths.first.map { $0 >= PartialMaps.firstSeconds } == true)
        #expect(lengths == lengths.sorted() && Set(lengths).count == lengths.count)
        #expect(lengths.last.map { $0 < map.durationSeconds } == true)
        #expect(!map.partial && map.deep != nil && abs(map.durationSeconds - 50) < 0.1)
        #expect(try scratch.stored() == map)
        let timings = try #require(scratch.mapper.timings(of: scratch.file.path))
        #expect(timings.firstPartialSeconds != nil)
        #expect(timings.line.contains("first partial at"))
        #expect(scratch.copiesLeft().isEmpty)
    }
}

/// A file that grows while its copy is fetched isn't the file its stamp describes: its map
/// is decoded from the bytes it had, but not stored, and the ask fails (ADR 0419, ADR 0427).
/// Fails if the map is stored before the fetch has checked the size (the `fetch?.whole()`
/// before the store dropped), or the ask throws anything else, as a reader's stall bound
/// does for a fetch that hangs. Its time limit is a last guard, as long as the remote
/// watchdog's: in a whole run of the suite on mbp2021 every thread of the tasks' pool was held
/// by other tests' synthetic audio and analyses, and this test waited minutes for one.
@Test(.timeLimit(.minutes(10))) func aFileThatGrowsWhileFetchedIsntStored() async throws {
    try await aboveTheSuite {
        let grown = Count()
        let scratch = try Scratch(
            clicks(bpm: 128, seconds: 20), latency: FileLatency(openSeconds: 0, readSeconds: 0.3),
            readOriginal: { file, _ in
                guard grown.value == 0 else { return }
                grown.add()
                // try!: the test's own temporary file
                let handle = try! FileHandle(forWritingTo: file)
                handle.seekToEndOfFile()
                handle.write(Data(count: 1 << 20))
                try! handle.close()
            })
        let error = await #expect(throws: ScratchCopyError.self) {
            try await scratch.mapper.map(of: scratch.file.path)
        }
        guard case .changedWhileCopied = error else {
            Issue.record("expected the copy to be found changed, got \(String(describing: error))")
            return
        }
        #expect(scratch.mappings.value == 1)
        #expect(scratch.storedFiles().isEmpty && scratch.copiesLeft().isEmpty)
    }
}

/// Partial maps come once `firstSeconds` of audio are decoded, then each `stepSeconds` more,
/// never sooner than `gapSeconds` after the last nor than `costShare` times what the last
/// took (ADR 0427). Fails if the gap or the cost share isn't kept.
@Test func partialMapsComeAtTheirCadence() {
    final class Now: @unchecked Sendable {
        var seconds = 0.0
    }
    let now = Now()
    var partials = PartialMaps(startedAt: 0)
    var made: [Double] = []
    let map = clicksMap
    func at(_ seconds: Double, decoded: Double, taking cost: Double = 0) {
        now.seconds = seconds
        partials.hand(
            decodedSeconds: decoded, clock: { now.seconds },
            make: {
                made.append(decoded)
                now.seconds += cost
                return map
            }, { _ in })
    }
    at(0, decoded: 29)
    at(1, decoded: 30, taking: 0.01)
    at(2, decoded: 39)
    at(3, decoded: 45)
    at(6, decoded: 46, taking: 1)
    at(12, decoded: 70)
    at(27, decoded: 80)
    #expect(made == [30, 46, 80])
}

/// A short map, made once, for what only needs a map to hand on.
private let clicksMap: SongMap = {
    var audio = SongAudio(seconds: 2)
    audio.kick(at: 0.5, gain: 0.5)
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("clicks-\(UUID().uuidString).wav", isDirectory: false)
    // try!: the temporary file is the test's own
    try! audio.writeWAV(to: url)
    defer { try? FileManager.default.removeItem(at: url) }  // try?: a temporary file
    return try! mapFile(at: url)
}()

/// Stores, for `scratch`'s file as it is, the map of clicks at 100 BPM, as the revision of
/// the analysis `back` revisions before this one made it, and returns it as handed on.
private func storeOlderMap(_ scratch: Scratch, back: Int = 1) throws -> SongMap {
    let other = scratch.directory.appendingPathComponent("older.wav", isDirectory: false)
    try clicks(bpm: 100, seconds: 20).writeWAV(to: other)
    var map = try mapFile(at: other)
    SongMapStore(
        directory: scratch.store.directory, capacityBytes: SongMapStore.capacityBytes,
        revision: SongMapStore.analysisRevision - back
    ).store(map, path: scratch.file.path, stamp: try fileStamp(scratch.file.path))
    map.stale = true
    return map
}

/// A file with only an older revision's map stored hands that map on at once, marked stale,
/// before this revision's is decoded (ADR 0436). Fails if `joined` doesn't hand on the older
/// map (its `first(older)` dropped).
@Test func anOlderRevisionsMapIsHandedOnAtOnce() async throws {
    try await aboveTheSuite {
        let gate = MappingGate()
        let scratch = try Scratch(clicks(bpm: 128, seconds: 20), beforeMapping: gate.pass)
        let older = try storeOlderMap(scratch)
        let handed = Handed()
        let ask = Task {
            try await scratch.mapper.map(of: scratch.file.path, first: { handed.hand($0) })
        }
        try await waitFor { gate.entered == 1 }
        // The map of this revision is held before its decode.
        #expect(handed.maps == [older])
        #expect(abs((handed.map?.beats?.bpm ?? 0) - 100) < 0.1)
        gate.release()
        _ = try await ask.value
    }
}

/// This revision's map, made once the older one is handed on, is what the ask returns and
/// what the store keeps, and the older map is removed (ADR 0436); the next ask is a hit with
/// nothing older handed on. Fails if the store keeps the older map (the removal in `store`
/// dropped) or if the ask returns the older map.
@Test func thisRevisionsMapReplacesTheOlderOne() async throws {
    let scratch = try Scratch(clicks(bpm: 128, seconds: 20))
    _ = try storeOlderMap(scratch)
    let handed = Handed()
    let map = try await scratch.mapper.map(of: scratch.file.path, first: { handed.hand($0) })
    #expect(!map.stale && abs((map.beats?.bpm ?? 0) - 128) < 0.1)
    #expect(handed.maps.map(\.stale) == [true] + handed.maps.dropFirst().map { _ in false })
    #expect(try scratch.stored() == map)
    #expect(scratch.storedFiles().count == 1)
    let stamp = try fileStamp(scratch.file.path)
    #expect(scratch.store.olderMap(path: scratch.file.path, stamp: stamp) == nil)
    let again = Handed()
    _ = try await scratch.mapper.map(of: scratch.file.path, first: { again.hand($0) })
    #expect(again.maps == [map])
}

/// An ask that hears no parts, as the follower's maps of the tracks ahead ask (ADR 0420),
/// still maps a file that has only an older revision's map, and stores this revision's.
/// Fails if `joined` returns the older map as a hit.
@Test func aFileWithOnlyAnOlderMapIsStillMappedAhead() async throws {
    let scratch = try Scratch(clicks(bpm: 128, seconds: 20))
    _ = try storeOlderMap(scratch)
    let map = try await scratch.mapper.map(of: scratch.file.path)
    #expect(scratch.mappings.value == 1)
    #expect(!map.stale)
    #expect(try scratch.stored() == map)
}
