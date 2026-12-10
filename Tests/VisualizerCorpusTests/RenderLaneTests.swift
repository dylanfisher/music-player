import Foundation
import Testing

@testable import VisualizerCorpus

/// The second render lane (ADR 0273): a track loaded from its lane is the track loaded from the
/// corpus, with its seed, and the lane holds no music.
struct RenderLaneTests {
    @Test(arguments: [false, true])
    func aLanesTrackIsTheCorpussTrack(secondSeed: Bool) throws {
        let folder = try GeneratedTrack.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let made = try GeneratedTrack.make(rateHz: 44_100, seconds: 20, in: folder)
        let track = CorpusManifest.Track(
            id: "generated", source: "generated.flac", why: "a test", character: .hard,
            windows: [])
        try FileManager.default.moveItem(
            at: made, to: folder.appendingPathComponent(track.fileName))
        let lane = folder.appendingPathComponent("lane", isDirectory: true)

        try RenderLane.export(track, folder: folder, hash: "a", into: lane)
        try RenderLane.export(track, folder: folder, hash: "a", into: lane)
        let fromCorpus = try CorpusRun.load(
            track, folder: folder, hash: "a", secondSeed: secondSeed)
        let fromLane = try RenderLane.load(track, lane: lane, hash: "a", secondSeed: secondSeed)

        #expect(fromLane.identity == fromCorpus.identity)
        #expect(fromLane.seed == fromCorpus.seed)
        #expect(fromLane.cache.features == fromCorpus.cache.features)
        let names = try FileManager.default.contentsOfDirectory(atPath: lane.path).sorted()
        #expect(names.count == 3)
        #expect(!names.contains { $0.hasSuffix(".flac") })
    }
}
