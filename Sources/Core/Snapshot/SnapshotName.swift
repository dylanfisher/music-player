import Foundation
import Settings

/// A snapshot's folder name, by the local day it was written (ADR 0142, 0226): the day's,
/// `YYYY-MM-DD`, one a day, a second replacing the first; or one a restore writes of the index
/// it replaces, `YYYY-MM-DD-before-restore-HHMMSS`, which never takes a day's name. The folder
/// holds the index's copy, `library.sqlite.gz`, and the state and config files' (ADR 0181).
struct SnapshotName: Hashable, Comparable, Sendable {
    /// `YYYY-MM-DD`, which sorts as the days do.
    let day: String
    /// `HHMMSS` for a snapshot before a restore; nil for the day's.
    let beforeRestoreTime: String?

    private static let beforeRestore = "-before-restore-"
    /// The start of a folder's name while a write has it, hidden as Finder shows the folder.
    private static let partialPrefix = ".snapshot-"
    /// The end of a folder's name while a write has it, and of a file's while it's replaced.
    static let partialSuffix = ".partial"
    /// The index's copy in a snapshot's folder.
    static let indexFileName = "library.sqlite.gz"
    /// Every file a snapshot's folder holds, the index's last.
    static let fileNames = SnapshotPart.allCases.map(\.fileName) + [indexFileName]

    /// The name for the local day `date` falls on, or with `beforeRestore`, for its second.
    init(of date: Date, beforeRestore: Bool = false, calendar: Calendar = .current) {
        day = Self.formatter("yyyy-MM-dd", calendar.timeZone).string(from: date)
        beforeRestoreTime =
            beforeRestore ? Self.formatter("HHmmss", calendar.timeZone).string(from: date) : nil
    }

    /// The name `folderName` is, or nil for anything else.
    init?(folderName: String) {
        let parts = folderName.components(separatedBy: Self.beforeRestore)
        // Each part formats back the same, so `2026-1-5` isn't one. In UTC, which has a
        // midnight every day; some zones skip one for daylight saving time.
        func exact(_ text: String, _ format: String) -> Bool {
            let formatter = Self.formatter(format, utc)
            return formatter.date(from: text).map(formatter.string) == text
        }
        guard parts.count <= 2, exact(parts[0], "yyyy-MM-dd"),
            parts.count == 1 || exact(parts[1], "HHmmss")
        else { return nil }
        day = parts[0]
        beforeRestoreTime = parts.count == 2 ? parts[1] : nil
    }

    /// The day, and the time for a snapshot before a restore.
    var folderName: String { day + (beforeRestoreTime.map { Self.beforeRestore + $0 } ?? "") }

    /// The folder one write, `token`, fills before renaming it to `folderName`, or moves the
    /// day's earlier snapshot to while it replaces it. The write's own, so two writes never
    /// share one.
    func partialFolderName(_ token: String) -> String {
        Self.partialPrefix + folderName + "-" + token + Self.partialSuffix
    }

    /// Whether `name` is a folder a write makes and renames or deletes, left only when it's
    /// stopped partway.
    static func isPartial(_ name: String) -> Bool {
        name.hasPrefix(partialPrefix) && name.hasSuffix(partialSuffix)
    }

    /// The start of the day in `calendar`.
    func date(in calendar: Calendar) -> Date {
        guard let midnight = Self.formatter("yyyy-MM-dd", utc).date(from: day) else {
            preconditionFailure("\(day) was checked as a day when the name was made")
        }
        var utcCalendar = Calendar(identifier: .gregorian)
        utcCalendar.timeZone = utc
        let parts = utcCalendar.dateComponents([.year, .month, .day], from: midnight)
        guard let date = calendar.date(from: parts) else {
            preconditionFailure("\(day) has no start in \(calendar.identifier)")
        }
        return date
    }

    /// By day, then a day's before its snapshots before a restore, by time.
    static func < (lhs: SnapshotName, rhs: SnapshotName) -> Bool {
        (lhs.day, lhs.beforeRestoreTime ?? "") < (rhs.day, rhs.beforeRestoreTime ?? "")
    }

    /// `format` in `timeZone`, whatever the user's locale and calendar.
    private static func formatter(_ format: String, _ timeZone: TimeZone) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        formatter.dateFormat = format
        return formatter
    }
}

/// A file a snapshot keeps a copy of beside the index's (ADR 0181).
enum SnapshotPart: CaseIterable, Sendable {
    /// The state file: the window layout and the rest of what the app remembers.
    case state
    /// The config file, kept without its secrets.
    case config

    /// The copy's name in a snapshot's folder: the file's own.
    var fileName: String {
        switch self {
        case .state: stateFileName
        case .config: configFileName
        }
    }

    /// The app's own file, which the copy is of and a restore puts it back as.
    func liveFile(_ paths: AppPaths) -> URL {
        switch self {
        case .state: paths.stateFile
        case .config: paths.configFile
        }
    }
}

/// Every day has a midnight in UTC.
private let utc = TimeZone(secondsFromGMT: 0)!
