import Analysis
import CryptoKit
import Foundation
import Metadata

/// A track's live features at the frame rate and its song map, decoded once and kept beside the
/// corpus (ADR 0273), so a run replays them into the director with no decoding. A cache is
/// named by its track, the file's stamp and a hash of the sources that make features, so a
/// retagged file or a change to the analysis makes a new one. One made for an older stamp is
/// deleted; ones made by other sources stay, for the worktrees that have them, up to
/// `keptPerTrack`.
///
/// The features file is a header, then each frame's `LiveFeatures` as it lies in memory: a
/// plain struct of floats, so the frames come back bit for bit, which is what makes a replay's
/// timeline the decode's. The header says the layout's stride, and the source hash covers the
/// struct's definition.
struct FeatureCache {
    var features: [LiveFeatures]
    var map: SongMap
    var framesPerSecond: Double

    struct Header: Codable, Equatable {
        var framesPerSecond: Double
        var frameStride: Int
        var frameCount: Int
        var sourceHash: String
    }

    static let magic = Data("VCF1".utf8)
    /// What a features file's name ends in.
    static let featuresSuffix = ".features"

    /// The folders and files whose Swift sources make the features: the analysis, the
    /// decoder, the tap's decimator, and this module's decoding and file format.
    static let sources = [
        "Sources/Core/Analysis", "Sources/Core/HALOutput/FileDecoder.swift",
        "Sources/Core/HALOutput/TapDecimator.swift",
        "Sources/Tools/VisualizerCorpus/TrackFeatures.swift",
        "Sources/Tools/VisualizerCorpus/FeatureCache.swift",
    ]

    /// A SHA-256 of `sources` under `root`, each file's path then its bytes, in path order, as
    /// 16 hex digits.
    static func sourceHash(root: URL = CorpusPaths.repository) throws -> String {
        var files: [String] = []
        for source in sources {
            let url = root.appendingPathComponent(source)
            var isFolder: ObjCBool = false
            guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder) else {
                throw CorpusError.unreadable(url.path)
            }
            if isFolder.boolValue {
                let names = try FileManager.default.subpathsOfDirectory(atPath: url.path)
                files += names.filter { $0.hasSuffix(".swift") }.map { source + "/" + $0 }
            } else {
                files.append(source)
            }
        }
        var hash = SHA256()
        for file in files.sorted() {
            hash.update(data: Data(file.utf8) + [0])
            hash.update(data: try Data(contentsOf: root.appendingPathComponent(file)))
        }
        return hash.finalize().prefix(8).map { String(format: "%02x", $0) }.joined()
    }

    /// The name both files of `id` share, for the file's `stamp` and `hash`.
    static func baseName(_ id: String, stamp: FileStamp, hash: String) -> String {
        "\(id)-\(stamp.sizeBytes)-\(Int64(stamp.modifiedSeconds))-\(hash)"
    }

    /// The features' and the map's files of the cache named `base` in `folder`.
    static func urls(_ base: String, in folder: URL) -> (features: URL, map: URL) {
        (
            folder.appendingPathComponent(base + featuresSuffix, isDirectory: false),
            folder.appendingPathComponent(base + ".map.json", isDirectory: false)
        )
    }

    /// How many caches of one track, each made by other sources, are kept: one for each
    /// worktree at work on other analysis code at once. The least recently used goes first.
    static let keptPerTrack = 4

    /// The cache of the corpus file `file`, as `id`, in `folder`: the one kept there for its
    /// stamp and `hash`, marked as just used, or else made from the file at `framesPerSecond`
    /// and written, after `evict`. `made` says which.
    static func cache(
        of file: URL, id: String, in folder: URL, hash: String, framesPerSecond: Double
    ) throws -> (cache: FeatureCache, made: Bool) {
        let stamp = try fileStamp(file.path)
        let base = baseName(id, stamp: stamp, hash: hash)
        let (featuresURL, mapURL) = urls(base, in: folder)
        let manager = FileManager.default
        if manager.fileExists(atPath: featuresURL.path), manager.fileExists(atPath: mapURL.path) {
            let kept = try read(features: featuresURL, map: mapURL, hash: hash)
            if kept.framesPerSecond == framesPerSecond {
                try manager.setAttributes(
                    [.modificationDate: Date()], ofItemAtPath: featuresURL.path)
                return (kept, false)
            }
        }
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        try evict(id, making: base, stamp: stamp, in: folder)
        let made = try decode(file, framesPerSecond: framesPerSecond)
        try made.write(features: featuresURL, map: mapURL, hash: hash)
        return (made, true)
    }

    /// Deletes `id`'s caches in `folder` made for another stamp of its file, which no sources
    /// can use, and of the others, made by other sources, all but the `keptPerTrack - 1` most
    /// recently used, so that `base` is the last of `keptPerTrack`. Another run may delete one
    /// first.
    static func evict(_ id: String, making base: String, stamp: FileStamp, in folder: URL) throws {
        let manager = FileManager.default
        let current = baseName(id, stamp: stamp, hash: "")
        var others: [(base: String, used: Date)] = []
        for name in try manager.contentsOfDirectory(atPath: folder.path)
        where name.hasSuffix(featuresSuffix) {
            let entry = String(name.dropLast(featuresSuffix.count))
            let parts = entry.dropFirst(id.count + 1).split(separator: "-")
            guard entry.hasPrefix(id + "-"), parts.count == 3, Int(parts[0]) != nil,
                Int(parts[1]) != nil, entry != base
            else { continue }
            guard entry.hasPrefix(current) else {
                try remove(entry, in: folder)
                continue
            }
            let path = folder.appendingPathComponent(name).path
            let attributes: [FileAttributeKey: Any]
            do {
                attributes = try manager.attributesOfItem(atPath: path)
            } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
                continue  // another run deleted it
            }
            guard let used = attributes[.modificationDate] as? Date else {
                throw CorpusError.badCache("\(path) has no modification date")
            }
            others.append((entry, used))
        }
        for stale in others.sorted(by: { $0.used > $1.used }).dropFirst(keptPerTrack - 1) {
            try remove(stale.base, in: folder)
        }
    }

    /// Deletes both files of the cache named `base` in `folder`, unless already gone.
    static func remove(_ base: String, in folder: URL) throws {
        let (features, map) = urls(base, in: folder)
        for url in [features, map] {
            do {
                try FileManager.default.removeItem(at: url)
            } catch let error as CocoaError where error.code == .fileNoSuchFile {
                continue  // another run deleted it
            }
        }
    }

    /// The features of `file` at `framesPerSecond`, frame by frame as a run reads them, and its
    /// map.
    static func decode(_ file: URL, framesPerSecond: Double) throws -> FeatureCache {
        let source = try TrackFeatures(url: file)
        var features: [LiveFeatures] = []
        features.reserveCapacity(Int(source.durationSeconds * framesPerSecond) + 1)
        var frame = 0
        while true {
            frame += 1
            guard let live = try source.features(through: Double(frame) / framesPerSecond) else {
                break
            }
            features.append(live)
        }
        return FeatureCache(
            features: features, map: try mapFile(at: file), framesPerSecond: framesPerSecond)
    }

    func write(features featuresURL: URL, map mapURL: URL, hash: String) throws {
        let header = Header(
            framesPerSecond: framesPerSecond, frameStride: MemoryLayout<LiveFeatures>.stride,
            frameCount: features.count, sourceHash: hash)
        let headerData = try JSONEncoder().encode(header)
        var data = Self.magic
        withUnsafeBytes(of: UInt32(headerData.count).littleEndian) { data.append(contentsOf: $0) }
        data.append(headerData)
        features.withUnsafeBytes { data.append(contentsOf: $0) }
        try data.write(to: featuresURL, options: .atomic)
        try JSONEncoder().encode(map).write(to: mapURL, options: .atomic)
    }

    /// The cache in `featuresURL` and `mapURL`, made by `hash`; with `map` given, that map
    /// in place of the file's, which an older analysis's map may not decode as.
    static func read(
        features featuresURL: URL, map mapURL: URL, hash: String, madeNow map: SongMap? = nil
    ) throws -> FeatureCache {
        let data = try Data(contentsOf: featuresURL, options: .mappedIfSafe)
        guard data.count >= 8, data.prefix(4) == magic else {
            throw CorpusError.badCache("\(featuresURL.path) isn't a feature cache")
        }
        let length = data.subdata(in: 4..<8).withUnsafeBytes {
            Int(UInt32(littleEndian: $0.loadUnaligned(as: UInt32.self)))
        }
        guard data.count >= 8 + length else {
            throw CorpusError.badCache("\(featuresURL.path) is cut short")
        }
        let header = try JSONDecoder().decode(Header.self, from: data.subdata(in: 8..<(8 + length)))
        let stride = MemoryLayout<LiveFeatures>.stride
        guard header.sourceHash == hash, header.frameStride == stride,
            data.count == 8 + length + header.frameCount * stride
        else {
            throw CorpusError.badCache("\(featuresURL.path) doesn't match its header or name")
        }
        let features = [LiveFeatures](unsafeUninitializedCapacity: header.frameCount) {
            buffer, count in
            data.withUnsafeBytes { bytes in
                UnsafeMutableRawPointer(buffer.baseAddress!).copyMemory(
                    from: bytes.baseAddress! + 8 + length, byteCount: header.frameCount * stride)
            }
            count = header.frameCount
        }
        return FeatureCache(
            features: features,
            map: try map ?? JSONDecoder().decode(SongMap.self, from: Data(contentsOf: mapURL)),
            framesPerSecond: header.framesPerSecond)
    }
}
