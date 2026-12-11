import Foundation
import HALOutput
import Testing

@testable import Analysis
@testable import Fixtures

/// A folder of its own holding a WAV of `audio` at `factor` times its rate, and a mapper.
private struct Scratch {
    let directory: URL
    let file: URL
    let store: SongMapStore
    let mapper: SongMapper

    init(_ audio: SongAudio, factor: Int = 1, latency: FileLatency? = nil) throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("song-mapper-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        file = directory.appendingPathComponent("track.wav", isDirectory: false)
        try audio.writeWAV(to: file, factor: factor)
        store = SongMapStore(
            directory: directory.appendingPathComponent("SongMaps", isDirectory: true))
        mapper = SongMapper(store: store, latency: latency)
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

/// What `first` was handed. `handed` is guarded by `lock`.
private final class Handed: @unchecked Sendable {
    private let lock = NSLock()
    private var handed: SongMap?

    func hand(_ map: SongMap) { lock.withLock { handed = map } }
    var map: SongMap? { lock.withLock { handed } }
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
}

@Test func aFileThatIsntAudioThrows() async throws {
    let scratch = try Scratch(clicks(bpm: 128, seconds: 5))
    try Data("not audio".utf8).write(to: scratch.file)
    await #expect(throws: (any Error).self) { try await scratch.mapper.map(of: scratch.file.path) }
    #expect(scratch.storedFiles().isEmpty)
}
