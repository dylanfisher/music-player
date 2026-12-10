import Foundation

/// Where the corpus and its runs live (ADR 0273). The copies and their cached features are
/// outside the repository, every watched folder, the sync folder and Caches; the manifest and
/// the baseline are in the repository; the results are under `.build/visualizer-corpus/`.
enum CorpusPaths {
    /// The repository, from this file's place in it.
    static let repository = URL(fileURLWithPath: #filePath, isDirectory: false)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent()
    static let fixtures = repository.appendingPathComponent(
        "Tests/VisualizerCorpusTests/Fixtures", isDirectory: true)
    static let manifest = fixtures.appendingPathComponent(
        "corpus-manifest.json", isDirectory: false)
    static let baseline = fixtures.appendingPathComponent(
        "corpus-baseline.json", isDirectory: false)
    static let results = repository.appendingPathComponent(
        ".build/visualizer-corpus", isDirectory: true)

    /// `~/Library/Application Support/MusicPlayerDev/visualizer-corpus`, the owner's choice.
    static var folder: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
            "Library/Application Support/MusicPlayerDev/visualizer-corpus", isDirectory: true)
    }

    /// The cached features, beside the copies.
    static func features(in folder: URL) -> URL {
        folder.appendingPathComponent("features", isDirectory: true)
    }
}
