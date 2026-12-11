import Foundation

/// The owner's marks (ADR 0274): the times the owner heard the music change, tapped with M in
/// the visualizer's window while listening, the ground truth a track's map is read against.
/// The file only grows: a mark is a line appended, and taking the last one back is another
/// line, `unmark`, never a rewrite, so nothing the owner marked is lost to a bug or a slip.
///
/// The file is tab-separated: a header, then a line for each mark or unmark, with when it was
/// written, the seconds into the track, and the track's path, artist and title. An unmark has
/// only when it was written; it takes back the latest mark not already taken back.
public struct ListeningMarks: Sendable {
    static let header = "written\taction\tseconds\tpath\tartist\ttitle"
    static let markAction = "mark"
    static let undoAction = "unmark"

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

    /// Appends a mark `seconds` into the track at `path`, by `artist`, called `title`.
    public func mark(
        seconds: Double, path: String?, artist: String?, title: String, at now: Date = Date()
    ) throws {
        precondition(seconds.isFinite, "a mark's time is a number")
        try append(
            [
                Self.stamp(now), Self.markAction, String(format: "%.3f", seconds),
                Self.field(path), Self.field(artist), Self.field(title),
            ])
    }

    /// Takes back the latest mark not already taken back, by appending an unmark; returns the
    /// mark it took back. Throws `nothingToUndo` when there is none.
    @discardableResult
    public func undo(at now: Date = Date()) throws -> Mark {
        guard let last = try read().last else { throw Problem.nothingToUndo }
        try append([Self.stamp(now), Self.undoAction, "", "", "", ""])
        return last
    }

    /// The marks not taken back, in the order they were made; none when the file isn't there.
    package func read() throws -> [Mark] {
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
            guard fields.count == 6, let written = Self.date(fields[0]) else { throw bad }
            switch fields[1] {
            case Self.markAction:
                guard let seconds = Double(fields[2]), seconds.isFinite, !fields[5].isEmpty else {
                    throw bad
                }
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

    private static func stamp(_ date: Date) -> String {
        ISO8601DateFormatter.string(
            from: date, timeZone: .current, formatOptions: [.withInternetDateTime])
    }

    private static func date(_ field: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: field)
    }
}
