import Foundation
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography
@testable import VisualizerCorpus

/// The cached features (ADR 0273): a replay gives the decode's timeline, a cache is kept for
/// its file and sources, and a change to either makes a new one.
@Suite(.largeStack) struct FeatureCacheTests {
    static let framesPerSecond = 120.0
    static let track = VisualizedTrack(title: "generated", artist: nil, genre: "techno")

    /// At 44.1 kHz, as the tap keeps it, and at 96 kHz, which it decimates.
    @Test(arguments: [44_100, 96_000])
    func aReplayGivesTheDecodesTimeline(rateHz: Int) throws {
        let folder = try GeneratedTrack.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = try GeneratedTrack.make(rateHz: rateHz, seconds: 20, in: folder)
        let source = try TrackFeatures(url: file)
        let decoded = try DirectorTimeline.run(
            track: Self.track, seed: 7, map: mapFile(at: file),
            framesPerSecond: Self.framesPerSecond
        ) { try source.features(through: Double($0) / Self.framesPerSecond) }

        let features = CorpusPaths.features(in: folder)
        let made = try FeatureCache.cache(
            of: file, id: "generated", in: features, hash: "a",
            framesPerSecond: Self.framesPerSecond)
        #expect(made.made)
        let kept = try FeatureCache.cache(
            of: file, id: "generated", in: features, hash: "a",
            framesPerSecond: Self.framesPerSecond)
        #expect(!kept.made)
        let cache = kept.cache
        let replayed = DirectorTimeline.run(
            track: Self.track, seed: 7, map: cache.map, framesPerSecond: Self.framesPerSecond
        ) { $0 <= cache.features.count ? cache.features[$0 - 1] : nil }

        #expect(!decoded.causes.filter { $0.kind == .hit }.isEmpty)
        #expect(CauseLog.text(replayed.causes) == CauseLog.text(decoded.causes))
        #expect(FlaggedMoments.text(replayed.moments) == FlaggedMoments.text(decoded.moments))
        #expect(replayed.recorder.rows == decoded.recorder.rows)
        #expect(replayed.log == decoded.log)
        #expect(Scorecard.row(replayed) == Scorecard.row(decoded))
    }

    @Test func aChangedSourceOrFileMakesANewCache() throws {
        let root = try GeneratedTrack.folder()
        defer { try? FileManager.default.removeItem(at: root) }
        for source in FeatureCache.sources {
            let url = root.appendingPathComponent(source)
            let file = source.hasSuffix(".swift") ? url : url.appendingPathComponent("A.swift")
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("let a = 1\n".utf8).write(to: file)
        }
        let before = try FeatureCache.sourceHash(root: root)
        #expect(try FeatureCache.sourceHash(root: root) == before)
        try Data("let a = 2\n".utf8).write(
            to: root.appendingPathComponent("Sources/Core/Analysis/A.swift"))
        let after = try FeatureCache.sourceHash(root: root)
        #expect(after != before)

        let file = try GeneratedTrack.make(rateHz: 44_100, seconds: 2, in: root)
        let features = CorpusPaths.features(in: root)
        _ = try FeatureCache.cache(
            of: file, id: "g", in: features, hash: before, framesPerSecond: Self.framesPerSecond)
        let stale = try FeatureCache.cache(
            of: file, id: "g", in: features, hash: after, framesPerSecond: Self.framesPerSecond)
        #expect(stale.made)

        // A retag changes the file's stamp, and no sources can use the caches of the old one.
        try FileManager.default.setAttributes(
            [.modificationDate: Date(timeIntervalSince1970: 1_000_000)], ofItemAtPath: file.path)
        let retagged = try FeatureCache.cache(
            of: file, id: "g", in: features, hash: after, framesPerSecond: Self.framesPerSecond)
        #expect(retagged.made)
        let names = try FileManager.default.contentsOfDirectory(atPath: features.path)
        #expect(names.count == 2)
        #expect(names.allSatisfy { $0.contains("-1000000-\(after)") })
    }

    /// Worktrees on other analysis code share the corpus's caches: each keeps its own, and the
    /// least recently used goes once a track has `keptPerTrack`.
    @Test func twoSourcesKeepTheirOwnCaches() throws {
        let root = try GeneratedTrack.folder()
        defer { try? FileManager.default.removeItem(at: root) }
        let file = try GeneratedTrack.make(rateHz: 44_100, seconds: 1, in: root)
        let features = CorpusPaths.features(in: root)
        let stamp = try fileStamp(file.path)
        // Another track whose id begins with this one's.
        try FileManager.default.createDirectory(at: features, withIntermediateDirectories: true)
        try Data().write(to: features.appendingPathComponent("g-two-1-1-a.features"))
        func cache(_ hash: String) throws -> (cache: FeatureCache, made: Bool) {
            try FeatureCache.cache(
                of: file, id: "g", in: features, hash: hash, framesPerSecond: Self.framesPerSecond)
        }
        func files(_ hash: String) -> (features: URL, map: URL) {
            FeatureCache.urls(FeatureCache.baseName("g", stamp: stamp, hash: hash), in: features)
        }
        let a = try cache("a")
        #expect(a.made)
        #expect(try cache("b").made)
        #expect(try !cache("a").made)
        #expect(try !cache("b").made)
        // Each cache says the sources that made it, which a read checks.
        #expect(throws: CorpusError.self) {
            try FeatureCache.read(features: files("a").features, map: files("a").map, hash: "b")
        }

        // The other worktrees' caches, then the least recently used is "a".
        for index in 2..<FeatureCache.keptPerTrack {
            let hash = "h\(index)"
            try a.cache.write(features: files(hash).features, map: files(hash).map, hash: hash)
        }
        try FileManager.default.setAttributes(
            [.modificationDate: Date(timeIntervalSince1970: 1_000_000)],
            ofItemAtPath: files("a").features.path)
        #expect(try cache("c").made)
        #expect(try !cache("b").made)
        #expect(!FileManager.default.fileExists(atPath: files("a").features.path))
        #expect(!FileManager.default.fileExists(atPath: files("a").map.path))
        #expect(
            try FileManager.default.contentsOfDirectory(atPath: features.path).count
                == FeatureCache.keptPerTrack * 2 + 1)
    }

    /// A file's two channels read as the live tap's do (ADR 0320): the same samples in both have
    /// no width, one channel alone pans to its side, and an anti-phase pair is wide. At 44.1 kHz,
    /// read as it is, and at 96 kHz, through the tap's stereo decimator.
    @Test(arguments: [44_100, 96_000])
    func aFileReadsItsStereoImage(rateHz: Int) throws {
        let folder = try GeneratedTrack.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        var read: [GeneratedTrack.Image: StereoFeatures] = [:]
        for image in GeneratedTrack.Image.allCases {
            let file = try GeneratedTrack.stereo(image, seconds: 1, rateHz: rateHz, in: folder)
            read[image] = try #require(try TrackFeatures(url: file).features(through: 0.9)).stereo
        }
        let centre = try #require(read[.centre])
        #expect(centre.width < 0.01 && abs(centre.pan[1]) < 0.01, "\(centre)")
        let left = try #require(read[.left])
        #expect(left.pan[1] < -0.95 && abs(left.width - 0.5) < 0.05, "\(left)")
        let antiPhase = try #require(read[.antiPhase])
        #expect(antiPhase.width > 0.95 && abs(antiPhase.pan[1]) < 0.05, "\(antiPhase)")
    }

    @Test func theRealSourcesHash() throws {
        let hash = try FeatureCache.sourceHash()
        #expect(hash.count == 16)
        #expect(try FeatureCache.sourceHash() == hash)
    }
}
