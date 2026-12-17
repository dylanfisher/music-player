import Foundation
import Metadata
import Testing

@testable import Analysis
@testable import Fixtures

private func scratchDirectory() throws -> URL {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("song-maps-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    return directory
}

/// A small map: twenty seconds of a groove, its voice heard by SoundAnalysis from 4 s, its
/// drums and bass absent.
private let groove: SongMap = {
    var audio = SongAudio(seconds: 20)
    audio.groove(bars: 0..<10, bpm: 128, kick: 0.5, hat: 0.1)
    var map = audio.map
    map.layers = try! SoundLayers(
        voiceWindows: SoundLayersTests.voiceWindows(22) { $0 >= 3 ? 0.9 : 0.1 },
        durationSeconds: map.durationSeconds)
    return map
}()

private let stamp = FileStamp(sizeBytes: 1000, modifiedSeconds: 1_700_000_000)

@Test func aStoredMapComesBack() throws {
    let store = SongMapStore(directory: try scratchDirectory())
    store.store(groove, path: "/music/a.flac", stamp: stamp)
    #expect(store.map(path: "/music/a.flac", stamp: stamp) == groove)
    #expect(store.map(path: "/music/b.flac", stamp: stamp) == nil)
}

/// The sound layers come back with the map, a layer no reader gave still absent (ADR 0279).
@Test func theLayersComeBackWithTheMap() throws {
    let store = SongMapStore(directory: try scratchDirectory())
    store.store(groove, path: "/music/a.flac", stamp: stamp)
    let layers = try #require(store.map(path: "/music/a.flac", stamp: stamp)?.layers)
    #expect(layers == groove.layers)
    #expect(layers.voice?.reader == .soundAnalysis)
    #expect(layers.voice?.isPresent(at: 10) == true && layers.voice?.isPresent(at: 2) == false)
    #expect(layers.drums == nil && layers.bass == nil)
}

/// A map of the revision before the layers is never read, so it is made again with them. A
/// map whose layers weren't read, or whose reader failed, comes back as it was stored.
@Test func theRevisionBeforeTheLayersIsNotReadAndEachStageComesBack() throws {
    let directory = try scratchDirectory()
    SongMapStore(directory: directory, capacityBytes: SongMapStore.capacityBytes, revision: 1)
        .store(groove, path: "/music/a.flac", stamp: stamp)
    let store = SongMapStore(directory: directory)
    #expect(store.map(path: "/music/a.flac", stamp: stamp) == nil)
    var unread = groove
    unread.layers = nil
    var failed = unread
    failed.layersFailed = true
    for map in [unread, failed] {
        store.store(map, path: "/music/a.flac", stamp: stamp)
        #expect(store.map(path: "/music/a.flac", stamp: stamp) == map)
    }
}

@Test func aChangedStampFindsNoMap() throws {
    let store = SongMapStore(directory: try scratchDirectory())
    store.store(groove, path: "/music/a.flac", stamp: stamp)
    let changed = FileStamp(sizeBytes: 1001, modifiedSeconds: stamp.modifiedSeconds)
    #expect(store.map(path: "/music/a.flac", stamp: changed) == nil)
}

/// A map made by another revision of the analysis is never found.
@Test func aMapOfAnotherRevisionIsNotFound() throws {
    let directory = try scratchDirectory()
    let older = SongMapStore(
        directory: directory, capacityBytes: SongMapStore.capacityBytes, revision: 1)
    let newer = SongMapStore(
        directory: directory, capacityBytes: SongMapStore.capacityBytes, revision: 2)
    older.store(groove, path: "/music/a.flac", stamp: stamp)
    #expect(older.map(path: "/music/a.flac", stamp: stamp) == groove)
    #expect(newer.map(path: "/music/a.flac", stamp: stamp) == nil)
}

/// Bytes that don't decode, or decode to a map with a key it doesn't know, are discarded.
@Test(arguments: ["garbage", "unknown key", "unknown layer key", "short frames"])
func aDamagedMapIsDiscarded(damage: String) throws {
    let store = SongMapStore(directory: try scratchDirectory())
    store.store(groove, path: "/music/a.flac", stamp: stamp)
    let url = store.fileURL(path: "/music/a.flac", stamp: stamp)
    var plist = try #require(
        try PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil)
            as? [String: Any])
    switch damage {
    case "garbage":
        try Data("not a map".utf8).write(to: url)
    case "unknown key":
        var character = try #require(plist["character"] as? [String: Any])
        character["mood"] = 1.0
        plist["character"] = character
        try PropertyListSerialization.data(fromPropertyList: plist, format: .binary, options: 0)
            .write(to: url)
    case "unknown layer key":
        var layers = try #require(plist["layers"] as? [String: Any])
        var voice = try #require(layers["voice"] as? [String: Any])
        voice["mood"] = 1.0
        layers["voice"] = voice
        plist["layers"] = layers
        try PropertyListSerialization.data(fromPropertyList: plist, format: .binary, options: 0)
            .write(to: url)
    default:
        plist["level"] = Data([1, 2, 3])
        try PropertyListSerialization.data(fromPropertyList: plist, format: .binary, options: 0)
            .write(to: url)
    }
    #expect(store.map(path: "/music/a.flac", stamp: stamp) == nil)
    #expect(!FileManager.default.fileExists(atPath: url.path))
}

/// The store keeps within its capacity, dropping the least recently used.
@Test func theStoreIsBounded() throws {
    let directory = try scratchDirectory()
    let size = try PropertyListEncoder().encode(groove).count
    let store = SongMapStore(
        directory: directory, capacityBytes: 3 * size, revision: SongMapStore.analysisRevision)
    for index in 0..<6 { store.store(groove, path: "/music/\(index).flac", stamp: stamp) }
    store.trim()
    let kept = try FileManager.default.contentsOfDirectory(atPath: directory.path)
    #expect(kept.count <= 3)
}

/// A store at `revision` in `directory`.
private func store(_ directory: URL, revision: Int) -> SongMapStore {
    SongMapStore(
        directory: directory, capacityBytes: SongMapStore.capacityBytes, revision: revision)
}

/// A map of one of the `keptRevisions` revisions before comes back from `olderMap`, the newest
/// first, marked stale, and never from `map`; one further back isn't looked for (ADR 0436).
/// Fails if the older revisions looked at go back further, or not newest first.
@Test func anOlderRevisionsMapComesBackMarkedStale() throws {
    let directory = try scratchDirectory()
    let now = 2 + SongMapStore.keptRevisions
    var unread = groove
    unread.layers = nil
    store(directory, revision: now - 1).store(unread, path: "/music/a.flac", stamp: stamp)
    store(directory, revision: now - 2).store(groove, path: "/music/a.flac", stamp: stamp)
    store(directory, revision: 1).store(groove, path: "/music/b.flac", stamp: stamp)
    let current = store(directory, revision: now)
    #expect(current.map(path: "/music/a.flac", stamp: stamp) == nil)
    var stale = unread
    stale.stale = true
    #expect(current.olderMap(path: "/music/a.flac", stamp: stamp) == stale)
    #expect(current.olderMap(path: "/music/b.flac", stamp: stamp) == nil)
}

/// An older revision's map that doesn't decode as a map of this revision does is a miss, and
/// is discarded (ADR 0436). Fails if `olderMap` hands on bytes that don't decode, or leaves
/// them stored.
@Test func anOlderMapThatDoesntDecodeIsAMiss() throws {
    let directory = try scratchDirectory()
    let older = store(directory, revision: 1)
    older.store(groove, path: "/music/a.flac", stamp: stamp)
    let url = older.fileURL(path: "/music/a.flac", stamp: stamp)
    var plist = try #require(
        try PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil)
            as? [String: Any])
    plist["mood"] = 1.0
    try PropertyListSerialization.data(fromPropertyList: plist, format: .binary, options: 0)
        .write(to: url)
    #expect(store(directory, revision: 2).olderMap(path: "/music/a.flac", stamp: stamp) == nil)
    #expect(!FileManager.default.fileExists(atPath: url.path))
}
