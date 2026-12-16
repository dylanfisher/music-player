import Foundation
import Testing

@testable import VisualizerCorpus

/// The manifest, the corpus folder's proof and a missing track (ADR 0273).
struct CorpusManifestTests {
    @Test func theManifestLists37TracksWithWindows() throws {
        let manifest = try CorpusManifest.load()
        #expect(manifest.tracks.count == 37)
        #expect(Set(manifest.tracks.map(\.fileName)).count == 37)
        for track in manifest.tracks {
            #expect(!track.why.isEmpty, "\(track.id)")
            #expect(!track.windows.isEmpty, "\(track.id)")
            #expect(!track.expectedReading.isEmpty, "\(track.id)")
        }
        #expect(manifest.tracks.contains { $0.runsInto != nil })
    }

    @Test func aMissingTrackFailsTheRun() throws {
        let folder = try GeneratedTrack.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let track = try #require(CorpusManifest.load().tracks.first)
        #expect(
            throws: CorpusError.missingTrack(
                id: track.id, path: folder.appendingPathComponent(track.fileName).path)
        ) {
            try CorpusRun.run(track, folder: folder, hash: "a")
        }
        #expect(throws: CorpusError.unknownTrack("nothing")) {
            try CorpusManifest.load().tracks(["nothing"])
        }
    }

    @Test func theFolderMustBeOutsideEveryWatchedFolder() throws {
        let home = try GeneratedTrack.folder()
        defer { try? FileManager.default.removeItem(at: home) }
        let library = home.appendingPathComponent("library", isDirectory: true)
        let config = home.appendingPathComponent("config.json")
        // The config's JSON with comments and a trailing comma, as the app allows.
        try Data(
            """
            {
              // the library
              "library": { "watchedFolders": [
                { "path": "\(library.path)", "kind": "local", "include": [], "exclude": [],
                  "pollIntervalMinutes": null },
                { "path": "music", "share": "smb://nas/music", "kind": "network",
                  "include": [], "exclude": [], "pollIntervalMinutes": 60 },
              ] },
              "sync": { "folder": { "path": "\(home.path)/sync" } },
            }
            """.utf8
        ).write(to: config)
        let fences = try CorpusFolderCheck.fences(config: config)
        #expect(fences.map(\.role).contains("watched folder on a share"))
        try CorpusFolderCheck.prove(home.appendingPathComponent("corpus"), outside: fences)
        for inside in ["library/corpus", "sync/corpus"] {
            #expect(throws: CorpusError.self) {
                try CorpusFolderCheck.prove(home.appendingPathComponent(inside), outside: fences)
            }
        }
        #expect(throws: CorpusError.self) {
            try CorpusFolderCheck.prove(
                URL(fileURLWithPath: "/Volumes/music/corpus", isDirectory: true), outside: fences)
        }
        #expect(throws: CorpusError.self) {
            try CorpusFolderCheck.prove(
                CorpusPaths.repository.appendingPathComponent(".build/corpus"), outside: fences)
        }
        // A Mac where the app has never run, as mbp2021: Caches and the repository only, said.
        let absent = home.appendingPathComponent("absent", isDirectory: true)
        let data = home.appendingPathComponent("data", isDirectory: true)
        let none = try CorpusFolderCheck.fences(
            config: absent.appendingPathComponent("config.json"), data: data)
        #expect(none.fences.map(\.role) == ["Caches folder", "repository"])
        #expect(none.note == CorpusFolderCheck.neverRan)
        #expect(try CorpusFolderCheck.fences(config: config, data: data).note == nil)
        // The app's data without its config: it may watch folders this check can't see.
        try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)
        #expect(throws: CorpusError.self) {
            try CorpusFolderCheck.fences(
                config: absent.appendingPathComponent("config.json"), data: data)
        }
        // A config that is a dangling link isn't an absent one.
        let dangling = home.appendingPathComponent("dangling.json")
        try FileManager.default.createSymbolicLink(
            at: dangling, withDestinationURL: absent.appendingPathComponent("config.json"))
        #expect(throws: CorpusError.self) {
            try CorpusFolderCheck.fences(config: dangling, data: absent)
        }
    }
}
