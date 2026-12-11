import Foundation

/// The owner's marks (ADR 0274): the times the owner heard the music change, tapped with M in
/// the visualizer's window while listening, the ground truth a track's map is read against.
/// The file only grows: a mark is a line appended, and taking the last one back is another
/// line, `unmark`, never a rewrite, so nothing the owner marked is lost to a bug or a slip.
///
/// The file is tab-separated: a header, then a line for each mark or unmark, with when it was
/// written, the seconds into the track, and the track's path, artist and title. An unmark has
/// only when it was written; it takes back the latest mark not already taken back.
///
/// Every write runs on one serial queue, in the order asked: so an unmark asked for after a mark
/// takes back that mark, nothing lands between an unmark's read and its append, and a new file
/// gets one header.
public struct ListeningMarks: Sendable {
    static let header = "written\taction\tseconds\tpath\tartist\ttitle"
    static let markAction = "mark"
    static let undoAction = "unmark"
    private static let queue = DispatchQueue(label: "ListeningMarks")
    /// When a line was written, to the second, with the local offset. Used only on `queue`,
    /// which every read and write runs on.
    private nonisolated(unsafe) static let stamps: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        formatter.timeZone = .current
        return formatter
    }()

    /// One mark the owner made and didn't take back.
    public struct Mark: Equatable, Sendable {
        public var seconds: Double
        /// The file played, nil for a stream.
        package var path: String?
        package var artist: String?
        public var title: String
        package var written: Date
    }

    enum Problem: Error, CustomStringConvertible, Equatable {
        /// An unmark with no mark left to take back.
        case nothingToUndo
        /// A line that isn't a mark or an unmark, by its number from 1.
        case badLine(Int, String)
        case unwritable(String)

        var description: String {
            switch self {
            case .nothingToUndo: "there is no mark to take back"
            case .badLine(let number, let line): "line \(number) of the marks isn't a mark: \(line)"
            case .unwritable(let path): "couldn't append to \(path)"
            }
        }
    }

    /// `~/Library/Application Support/MusicPlayerDev`, the development folder the
    /// visualizer's corpus, its clips and the marks share (ADR 0273, ADR 0274): outside every
    /// watched folder, the sync folder and the repository, and apart from the app's own data.
    package static var developmentFolder: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
            "Library/Application Support/MusicPlayerDev", isDirectory: true)
    }

    /// The marks the visualizer's M key appends to, beside the corpus.
    public static var standard: ListeningMarks {
        ListeningMarks(
            file: developmentFolder.appendingPathComponent(
                "visualizer-marks.tsv", isDirectory: false))
    }

    package let file: URL

    /// Appends a mark `seconds` into the track at `path`, by `artist`, called `title`, after
    /// every write asked for before it, and tells `done` how it went, on the queue.
    public func mark(
        seconds: Double, path: String?, artist: String?, title: String, at now: Date = Date(),
        then done: @escaping @Sendable (Result<Void, any Error>) -> Void
    ) {
        Self.queue.async {
            done(Result { try appendMark(seconds, path, artist, title, now) })
        }
    }

    /// Takes back the latest mark not already taken back, by appending an unmark, after every
    /// write asked for before it, and tells `done` the mark it took back, on the queue; fails
    /// with `nothingToUndo` when there is none.
    public func undo(
        at now: Date = Date(), then done: @escaping @Sendable (Result<Mark, any Error>) -> Void
    ) {
        Self.queue.async { done(Result { try appendUndo(now) }) }
    }

    /// `mark(…)`, waiting for it.
    func mark(
        seconds: Double, path: String?, artist: String?, title: String, at now: Date = Date()
    ) throws {
        try Self.queue.sync { try appendMark(seconds, path, artist, title, now) }
    }

    /// `undo(…)`, waiting for it.
    @discardableResult
    func undo(at now: Date = Date()) throws -> Mark {
        try Self.queue.sync { try appendUndo(now) }
    }

    private func appendMark(
        _ seconds: Double, _ path: String?, _ artist: String?, _ title: String, _ now: Date
    ) throws {
        precondition(seconds.isFinite, "a mark's time is a number")
        try append(
            [
                Self.stamps.string(from: now), Self.markAction, String(format: "%.3f", seconds),
                Self.field(path), Self.field(artist), Self.field(title),
            ])
    }

    private func appendUndo(_ now: Date) throws -> Mark {
        guard let last = try readFile().last else { throw Problem.nothingToUndo }
        try append([Self.stamps.string(from: now), Self.undoAction, "", "", "", ""])
        return last
    }

    /// The marks not taken back, in the order they were made, after every write asked for
    /// before; none when the file isn't there.
    package func read() throws -> [Mark] {
        try Self.queue.sync { try readFile() }
    }

    /// `read()`, on `queue`.
    private func readFile() throws -> [Mark] {
        guard FileManager.default.fileExists(atPath: file.path) else { return [] }
        let text = try String(contentsOf: file, encoding: .utf8)
        var lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        if lines.last == "" { lines.removeLast() }
        guard lines.first.map(String.init) == Self.header else {
            throw Problem.badLine(1, lines.first.map(String.init) ?? "")
        }
        var marks: [Mark] = []
        for (index, line) in lines.enumerated().dropFirst() {
            let bad = Problem.badLine(index + 1, String(line))
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false).map(
                String.init)
            guard fields.count == 6, let written = Self.stamps.date(from: fields[0]) else {
                throw bad
            }
            switch fields[1] {
            case Self.markAction:
                // A track with no title has an empty one, as the writer wrote it.
                guard let seconds = Double(fields[2]), seconds.isFinite else { throw bad }
                marks.append(
                    Mark(
                        seconds: seconds, path: Self.value(fields[3]),
                        artist: Self.value(fields[4]), title: fields[5], written: written))
            case Self.undoAction:
                guard marks.popLast() != nil else { throw bad }
            default: throw bad
            }
        }
        return marks
    }

    /// Writes `fields` as one line at the end of the file, the header first into a new one.
    /// The file is opened to append, so nothing already in it can be overwritten.
    private func append(_ fields: [String]) throws {
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let descriptor = open(file.path, O_WRONLY | O_APPEND | O_CREAT, 0o644)
        guard descriptor >= 0 else { throw Problem.unwritable(file.path) }
        defer { close(descriptor) }
        var status = stat()
        guard fstat(descriptor, &status) == 0 else { throw Problem.unwritable(file.path) }
        let line = fields.joined(separator: "\t") + "\n"
        let text = status.st_size == 0 ? Self.header + "\n" + line : line
        let bytes = Array(text.utf8)
        let written = bytes.withUnsafeBytes { write(descriptor, $0.baseAddress, $0.count) }
        guard written == bytes.count else { throw Problem.unwritable(file.path) }
    }

    /// A tag as a field: tabs and line breaks made spaces, so a line stays one mark.
    private static func field(_ value: String?) -> String {
        (value ?? "").map { $0 == "\t" || $0.isNewline ? " " : $0 }.reduce(into: "") {
            $0.append($1)
        }
    }

    private static func value(_ field: String) -> String? { field.isEmpty ? nil : field }
}
