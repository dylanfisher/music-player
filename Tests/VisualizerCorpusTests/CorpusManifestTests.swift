import Foundation
import Testing

@testable import VisualizerCorpus

/// The manifest, the corpus folder's proof and a missing track (ADR 0273).
struct CorpusManifestTests {
    @Test func theManifestLists30TracksWithWindows() throws {
        let manifest = try CorpusManifest.load()
        #expect(manifest.tracks.count == 30)
        #expect(Set(manifest.tracks.map(\.fileName)).count == 30)
        for track in manifest.tracks {
            #expect(!track.why.isEmpty, "\(track.id)")
            #expect(!track.windows.isEmpty, "\(track.id)")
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
        // A Mac where the app has no config, as mbp2021: Caches and the repository only.
        let none = try CorpusFolderCheck.fences(
            config: home.appendingPathComponent("absent/config.json"))
        #expect(none.map(\.role) == ["Caches folder", "repository"])
    }
}
