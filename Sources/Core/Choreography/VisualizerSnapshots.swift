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
    /// The Info.plist key `scripts/bundle` records the build's commit under, which reads it
    /// from here.
    public static let commitKey = "MusicPlayerCommit"
    private static let queue = DispatchQueue(label: "VisualizerSnapshots")

    enum Problem: Error, CustomStringConvertible, Equatable {
        case unmade(String, Int32)

        var description: String {
            switch self {
            case .unmade(let path, let code):
                "couldn't make \(path): \(String(cString: strerror(code)))"
            }
        }
    }

    /// The folder each snapshot gets a folder in.
    package let folder: URL
    /// The commit the build was made from, which each snapshot records; nil for a build
    /// `scripts/bundle` didn't make.
    package let commit: String?

    /// `visualizer-snapshots` in the development folder, beside the corpus and the marks
    /// (ADR 0273, ADR 0274).
    public static func standard(commit: String?) -> VisualizerSnapshots {
        VisualizerSnapshots(
            folder: ListeningMarks.developmentFolder.appendingPathComponent(
                "visualizer-snapshots", isDirectory: true),
            commit: commit)
    }

    /// Writes `snapshot` and `png` into a new folder, after every save asked for before it,
    /// and tells `done` the folder, on the queue.
    package func save(
        _ snapshot: VisualizerSnapshot, png: Data,
        then done: @escaping @Sendable (Result<URL, any Error>) -> Void
    ) {
        Self.queue.async { done(Result { try write(snapshot, png) }) }
    }

    /// `save(…)`, waiting for it.
    func save(_ snapshot: VisualizerSnapshot, png: Data) throws -> URL {
        try Self.queue.sync { try write(snapshot, png) }
    }

    /// The snapshot's folder with both files in it, or nothing: a folder whose files didn't
    /// write is removed, so a reader never finds half a snapshot.
    private func write(_ snapshot: VisualizerSnapshot, _ png: Data) throws -> URL {
        let json = try snapshot.encoded()
        let made = try makeFolder(for: snapshot.taken)
        do {
            try png.write(
                to: made.appendingPathComponent(Self.pngName, isDirectory: false),
                options: .withoutOverwriting)
            try json.write(
                to: made.appendingPathComponent(Self.jsonName, isDirectory: false),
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
