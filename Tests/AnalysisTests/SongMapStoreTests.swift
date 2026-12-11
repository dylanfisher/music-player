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

/// A small map: twenty seconds of a groove.
private let groove: SongMap = {
    var audio = SongAudio(seconds: 20)
    audio.groove(bars: 0..<10, bpm: 128, kick: 0.5, hat: 0.1)
    return audio.map
}()

private let stamp = FileStamp(sizeBytes: 1000, modifiedSeconds: 1_700_000_000)

@Test func aStoredMapComesBack() throws {
    let store = SongMapStore(directory: try scratchDirectory())
    store.store(groove, path: "/music/a.flac", stamp: stamp)
    #expect(store.map(path: "/music/a.flac", stamp: stamp) == groove)
    #expect(store.map(path: "/music/b.flac", stamp: stamp) == nil)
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
@Test(arguments: ["garbage", "unknown key", "short frames"])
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
