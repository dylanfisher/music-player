import Analysis
import Foundation

/// Where the tuning panel's snapshots go (ADR 0377): a new folder for each, named by the
/// time it was taken, holding the frame's PNG and `snapshot.json`. A folder is made new or not
/// at all, so a snapshot never writes into another's; one taken in the same second as another
/// gets `-2`, `-3` and on after the time.
///
/// Every save runs on one serial queue, off the main thread.
public struct VisualizerSnapshots: Sendable {
    package static let pngName = "frame.png"
    package static let jsonName = "snapshot.json"
    /// A keep's JSON (ADR 0447), beside its frame's PNG.
    package static let keepName = "keep.json"
    /// The Info.plist key `scripts/bundle` records the build's commit under, which reads it
    /// from here.
    public static let commitKey = "MusicPlayerCommit"
    static let queue = DispatchQueue(label: "VisualizerSnapshots")

    enum Problem: Error, CustomStringConvertible, Equatable {
        case unmade(String, Int32)
        /// A keep's folder and why its JSON didn't read.
        case unreadKeep(String, String)

        var description: String {
            switch self {
            case .unmade(let path, let code):
                "couldn't make \(path): \(String(cString: strerror(code)))"
            case .unreadKeep(let name, let why): "couldn't read the keep \(name): \(why)"
            }
        }
    }

    /// The folder each snapshot gets a folder in.
    package let folder: URL
    /// The commit the build was made from, which each snapshot records; nil for a build
    /// `scripts/bundle` didn't make.
    package let commit: String?

    package init(folder: URL, commit: String?) {
        self.folder = folder
        self.commit = commit
    }

    /// `visualizer-snapshots` in the development folder, beside the corpus and the marks
    /// (ADR 0273, ADR 0274).
    public static func standard(commit: String?) -> VisualizerSnapshots {
        VisualizerSnapshots(
            folder: ListeningMarks.developmentFolder.appendingPathComponent(
                "visualizer-snapshots", isDirectory: true),
            commit: commit)
    }

    /// `visualizer-keeps` beside the snapshots' folder (ADR 0447), where the looks kept or
    /// rejected in the visualizer's audition go, each written as a snapshot is.
    package var keeps: VisualizerSnapshots {
        VisualizerSnapshots(
            folder: folder.deletingLastPathComponent().appendingPathComponent(
                "visualizer-keeps", isDirectory: true),
            commit: commit)
    }

    /// Writes `snapshot` and `png` into a new folder, after every save asked for before it,
    /// and tells `done` the folder, on the queue.
    package func save(
        _ snapshot: VisualizerSnapshot, png: Data,
        then done: @escaping @Sendable (Result<URL, any Error>) -> Void
    ) {
        Self.queue.async {
            done(Result { try write(snapshot.encoded(), Self.jsonName, snapshot.taken, png) })
        }
    }

    /// `save(…)`, waiting for it.
    func save(_ snapshot: VisualizerSnapshot, png: Data) throws -> URL {
        try Self.queue.sync { try write(snapshot.encoded(), Self.jsonName, snapshot.taken, png) }
    }

    /// Writes `keep` and `png` into a new folder named by the time of its snapshot, as a
    /// snapshot is saved, and tells `done` the folder, on the queue.
    package func save(
        _ keep: LookKeep, png: Data, then done: @escaping @Sendable (Result<URL, any Error>) -> Void
    ) {
        Self.queue.async {
            done(Result { try write(keep.encoded(), Self.keepName, keep.snapshot.taken, png) })
        }
    }

    /// `save(…)` of a keep, waiting for it.
    package func save(_ keep: LookKeep, png: Data) throws -> URL {
        try Self.queue.sync {
            try write(keep.encoded(), Self.keepName, keep.snapshot.taken, png)
        }
    }

    /// The `count` looks most recently kept here, verdict kept, newest first by their folders'
    /// names, which are times, with those names (ADR 0448); none before the first keep. Tells
    /// `done` on the queue, after every save asked for before it.
    package func recentKept(
        _ count: Int,
        then done: @escaping @Sendable (Result<[(name: String, keep: LookKeep)], any Error>) -> Void
    ) {
        Self.queue.async { done(Result { try readKept(count) }) }
    }

    /// `recentKept(…)`, read now; throws naming a keep it can't read.
    func readKept(_ count: Int) throws -> [(name: String, keep: LookKeep)] {
        guard FileManager.default.fileExists(atPath: folder.path) else { return [] }
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
            .filter { !$0.hasPrefix(".") }.sorted(by: >)
        var kept: [(name: String, keep: LookKeep)] = []
        for name in names where kept.count < count {
            let file = folder.appendingPathComponent(name, isDirectory: true)
                .appendingPathComponent(Self.keepName, isDirectory: false)
            let keep: LookKeep
            do { keep = try LookKeep.decoded(Data(contentsOf: file)) } catch {
                throw Problem.unreadKeep(name, "\(error)")
            }
            if keep.verdict == .kept { kept.append((name, keep)) }
        }
        return kept
    }

    /// The folder for a snapshot taken at `taken` with `json`, named `jsonName`, and the PNG in
    /// it, or nothing: a folder whose files didn't write is removed, so a reader never finds
    /// half a snapshot.
    private func write(_ json: Data, _ jsonName: String, _ taken: Date, _ png: Data) throws
        -> URL
    {
        let made = try makeFolder(for: taken)
        do {
            try png.write(
                to: made.appendingPathComponent(Self.pngName, isDirectory: false),
                options: .withoutOverwriting)
            try json.write(
                to: made.appendingPathComponent(jsonName, isDirectory: false),
                options: .withoutOverwriting)
        } catch {
            try FileManager.default.removeItem(at: made)
            throw error
        }
        return made
    }

    /// A folder made new for a snapshot taken at `date`. `mkdir` fails on a name already
    /// there, so two saves never share one.
    private func makeFolder(for date: Date) throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let stamp = Self.name(date)
        for count in 1... {
            let made = folder.appendingPathComponent(
                count == 1 ? stamp : "\(stamp)-\(count)", isDirectory: true)
            if mkdir(made.path, 0o755) == 0 { return made }
            guard errno == EEXIST else { throw Problem.unmade(made.path, errno) }
        }
        preconditionFailure("the counts run out")
    }

    /// A folder's name: the local time to the second, `2026-12-15T14-30-05`.
    static func name(_ date: Date) -> String {
        let time = Calendar(identifier: .gregorian).dateComponents(in: .current, from: date)
        // `dateComponents(in:from:)` fills in every unit.
        let parts = [time.year, time.month, time.day, time.hour, time.minute, time.second].map {
            $0!
        }
        return String(format: "%04d-%02d-%02dT%02d-%02d-%02d", arguments: parts)
    }
}
