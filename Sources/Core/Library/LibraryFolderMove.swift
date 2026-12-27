import Darwin
import Foundation
import Log
import Metadata

private let logger = moduleLogger()

/// The file system calls a move into the library folder makes, which tests replace to take the
/// fallback, fail a rename partway, or put the folders on two volumes.
struct MoveCalls: Sendable {
    /// `renamex_np` with `RENAME_EXCL`: 0, or the `errno` it set.
    var renameExclusive: @Sendable (String, String) -> Int32 = { from, to in
        renamex_np(from, to, UInt32(RENAME_EXCL)) == 0 ? 0 : errno
    }
    /// `rename(2)`: 0, or the `errno` it set.
    var rename: @Sendable (String, String) -> Int32 = { from, to in
        Darwin.rename(from, to) == 0 ? 0 : errno
    }
    /// The volume `path` is on, its `st_dev`; nil when it can't be stat'ed.
    var volume: @Sendable (String) -> dev_t? = { path in
        var info = stat()
        return stat(path, &info) == 0 ? info.st_dev : nil
    }
}

/// Renames a staged album's files into the library folder (ADR 0147), each at the path its
/// tags give it (ADR 0124), never over a file. Every step is in the index's ledger before it's
/// taken and can be worked out again from the file system, so a crash, or another Mac, resumes
/// it. Calls block on the volumes, so make them off the main thread.
package struct LibraryFolderMove: Sendable {
    /// One staged file's move.
    struct Planned: Equatable, Sendable {
        /// Relative to the staging folder.
        var stagedPath: String
        var source: String
        var destination: String
        /// What the file must measure, where it is and where it goes.
        var sizeBytes: Int
    }

    /// The staging folder as found.
    let stagingRoot: String
    /// `library.folder`.
    let libraryFolder: String
    /// Where the library's share is mounted: the ledger keeps library paths relative to it,
    /// as an upgrade job keeps its old files, so they resolve on any Mac.
    let shareRoot: String
    var calls = MoveCalls()

    package init(stagingRoot: String, libraryFolder: String, shareRoot: String) {
        self.stagingRoot = stagingRoot
        self.libraryFolder = libraryFolder
        self.shareRoot = shareRoot
    }

    init(stagingRoot: String, libraryFolder: String, shareRoot: String, calls: MoveCalls) {
        self.init(stagingRoot: stagingRoot, libraryFolder: libraryFolder, shareRoot: shareRoot)
        self.calls = calls
    }

    /// Where each of `files` of the staged folder `folder` goes, in the files' order, for the
    /// Approve sheet to list: a first run's checks, refusing as it would, with nothing moved.
    /// A destination taken by one of `replacing`, an upgrade's old files, isn't refused.
    package func destinations(
        folder: String, files: [(name: String, sizeBytes: Int)], replacing: Set<String> = []
    ) throws -> [String] {
        try plan(
            folder: folder, files: files, replacing: replacing, old: replacing,
            try checkedRoots()
        )
        .map(\.destination)
    }

    /// Moves the files `files` of the staged folder `folder` into the library folder, for the
    /// job `job` of the release `release`, and returns their new paths in the files' order.
    /// A first run works out every destination first and refuses the whole album, moving
    /// nothing, when any is taken; a run after that takes the destinations from the ledger and
    /// does what's left. A destination that's a key of `asides`, an upgrade's old file the new
    /// one replaces at its own path, isn't taken: the old file is renamed to its value first.
    /// `old` is every file an upgrade replaces, which the layout doesn't count as another
    /// release in the album's folder, as `destinations` didn't.
    func moveIn(
        job: Int, release: Int, folder: String, files: [(name: String, sizeBytes: Int)],
        asides: [String: String] = [:], old: Set<String> = [], ledger index: LibraryIndex
    ) throws -> [String] {
        let roots = try checkedRoots()
        let ledgered = try index.importSteps(job: job).filter { $0.kind == .moved }
        let planned: [Planned]
        if ledgered.isEmpty {
            planned = try plan(
                folder: folder, files: files, replacing: Set(asides.keys.map(nfc)),
                old: Set(old.map(nfc)), roots)
            try index.database.transaction {
                for move in planned {
                    try index.recordImportStep(
                        ImportStep(
                            jobID: job, releaseID: release, kind: .moved, path: move.stagedPath,
                            destination: try shareRelative(move.destination),
                            sizeBytes: move.sizeBytes))
                }
            }
        } else {
            planned = try resumed(folder: folder, files: files, ledgered)
        }
        let asides = Dictionary(
            asides.map { (nfc($0.key), $0.value) }, uniquingKeysWith: { one, _ in one })
        for move in planned { try take(move, aside: asides[nfc(move.destination)], roots) }
        return planned.map(\.destination)
    }

    /// The staging and library folders with every symbolic link followed, once each is found,
    /// apart and on one volume.
    private func checkedRoots() throws(MoveRefusal) -> (staging: String, library: String) {
        guard let staging = resolved(stagingRoot) else { throw .notFound(stagingRoot) }
        guard let library = resolved(libraryFolder) else { throw .notFound(libraryFolder) }
        if stagingOverlap(staging, [library]) != nil {
            throw .overlap(staging: stagingRoot, library: libraryFolder)
        }
        guard isPath(libraryFolder, under: shareRoot) else {
            throw .outsideShare(libraryFolder, shareRoot)
        }
        guard let one = calls.volume(staging), let other = calls.volume(library), one == other
        else { throw .otherVolume(staging: stagingRoot, library: libraryFolder) }
        return (staging, library)
    }

    /// Each file's move on a first run, refused whole when a destination is taken by a file
    /// not in `replacing`, two files share one, or a file isn't what was staged. The files
    /// `old` don't count as another release in the album's folder.
    private func plan(
        folder: String, files: [(name: String, sizeBytes: Int)], replacing: Set<String>,
        old: Set<String>, _ roots: (staging: String, library: String)
    ) throws -> [Planned] {
        var planned: [Planned] = []
        var taken: [TakenPath] = []
        var seen: Set<String> = []
        let listings = LibraryFolderListings(libraryFolder)
        for file in files {
            let stagedPath = folder + "/" + file.name
            let source = stagingRoot + "/" + stagedPath
            guard pathExists(source) else { throw MoveRefusal.notStaged(source) }
            try checkSource(source, roots.staging)
            let size = sizeOf(source)
            guard size == file.sizeBytes else {
                throw MoveRefusal.wrongSize(source, found: size, expected: file.sizeBytes)
            }
            let tags = layoutTags(of: source)
            let destination: String
            do throws(LayoutProblem) {
                destination = try layoutDestination(
                    of: source, in: listings, tags: tags, ignoring: old)
            } catch {
                switch error {
                case .unreadable(let detail): throw MoveRefusal.unreadable(source, detail)
                case .unlisted(let detail): throw MoveRefusal.failed(source, libraryFolder, detail)
                }
            }
            let key = nfc(destination)
            if seen.contains(key) {
                taken.append(TakenPath(path: destination, by: .anotherOfItsFiles))
            } else if pathExists(destination), !replacing.contains(key) {
                // Tags that don't read threw from `layoutDestination` above.
                let release = (try? tags.get()).flatMap(releaseID)
                taken.append(TakenPath(path: destination, by: holder(of: destination, release)))
            }
            seen.insert(key)
            planned.append(
                Planned(
                    stagedPath: stagedPath, source: source, destination: destination,
                    sizeBytes: file.sizeBytes))
        }
        guard taken.isEmpty else { throw MoveRefusal.taken(taken) }
        return planned
    }

    /// What the file at `path` is to a staged file of the release `release`, by its tags.
    private func holder(of path: String, _ release: String?) -> TakenPath.Holder {
        let found: String?
        do {
            let url = URL(fileURLWithPath: path, isDirectory: false)
            found = releaseID(of: try readMetadata(at: url).metadata.tags)
        } catch {
            return .unreadable
        }
        guard let found else { return .noRelease }
        return found == release ? .sameRelease(found) : .anotherRelease(found)
    }

    /// The moves the ledger holds, in the files' order; every file must have one.
    private func resumed(
        folder: String, files: [(name: String, sizeBytes: Int)], _ ledgered: [ImportStep]
    ) throws(MoveRefusal) -> [Planned] {
        let byPath = Dictionary(ledgered.map { ($0.path, $0) }, uniquingKeysWith: { one, _ in one })
        return try files.map { file throws(MoveRefusal) in
            let stagedPath = folder + "/" + file.name
            guard let step = byPath[stagedPath], let destination = step.destination else {
                throw .notLedgered(stagedPath)
            }
            return Planned(
                stagedPath: stagedPath, source: stagingRoot + "/" + stagedPath,
                destination: shareRoot + "/" + destination, sizeBytes: step.sizeBytes ?? -1)
        }
    }

    /// Renames `move`'s file unless it's already where it goes, as the file system says. With
    /// `aside`, a file at the destination is the old one it replaces, renamed there first.
    private func take(
        _ move: Planned, aside: String?, _ roots: (staging: String, library: String)
    ) throws(MoveRefusal) {
        let sourceThere = pathExists(move.source)
        var destinationThere = pathExists(move.destination)
        if sourceThere, destinationThere, let aside, !pathExists(aside) {
            try checkDestination((aside as NSString).deletingLastPathComponent, roots.library)
            try rename(move.destination, to: aside)
            destinationThere = false
        }
        switch (sourceThere, destinationThere) {
        case (false, true):
            // Moved by a run before.
            let size = sizeOf(move.destination)
            guard size == move.sizeBytes else {
                throw .wrongSize(move.destination, found: size, expected: move.sizeBytes)
            }
            return
        case (true, true): throw .collisions([move.destination])
        case (false, false): throw .lost(move.source, move.destination)
        case (true, false): break
        }
        try checkSource(move.source, roots.staging)
        let parent = (move.destination as NSString).deletingLastPathComponent
        try checkDestination(parent, roots.library)
        do {
            try FileManager.default.createDirectory(
                atPath: parent, withIntermediateDirectories: true)
        } catch {
            throw .failed(move.source, move.destination, error.localizedDescription)
        }
        try checkDestination(parent, roots.library)
        try rename(move.source, to: move.destination)
    }

    /// Renames `source` to `destination`, never over a file.
    private func rename(_ source: String, to destination: String) throws(MoveRefusal) {
        switch renameNeverOver(source, to: destination, calls) {
        case 0: return
        case EEXIST: throw .collisions([destination])
        case EXDEV: throw .otherVolume(staging: stagingRoot, library: libraryFolder)
        case let code: throw .failed(source, destination, errorText(code))
        }
    }

    /// Refuses `source` unless it's inside the staging folder once its links are followed.
    private func checkSource(_ source: String, _ staging: String) throws(MoveRefusal) {
        guard let real = resolved(source), isPath(real, under: staging) else {
            throw .outsideStaging(source)
        }
    }

    /// Refuses the folder `parent` unless it's in the library folder `library`.
    private func checkDestination(_ parent: String, _ library: String) throws(MoveRefusal) {
        guard isFolder(parent, in: library) else { throw .outsideLibrary(parent) }
    }

    /// `path` relative to the share's mount point.
    private func shareRelative(_ path: String) throws(MoveRefusal) -> String {
        guard isPath(path, under: shareRoot) else { throw .outsideShare(path, shareRoot) }
        return String(path.dropFirst(stem(shareRoot).count + 1))
    }
}

/// A destination a first run found taken, and by what, for the Approve sheet to say.
struct TakenPath: Equatable, Sendable {
    enum Holder: Equatable, Sendable {
        /// A file tagged with this Discogs release id, which isn't the staged file's.
        case anotherRelease(String)
        /// A file of the staged file's own release that the import doesn't replace.
        case sameRelease(String)
        case noRelease
        case unreadable
        /// An earlier file of the staged album goes there too.
        case anotherOfItsFiles
    }

    var path: String
    var by: Holder

    var description: String {
        switch by {
        case .anotherRelease(let release):
            "\(path) is already in the library, tagged as another release of the album,"
                + " Discogs release \(release)"
        case .sameRelease(let release):
            "\(path) is already in the library, tagged as this release, Discogs release"
                + " \(release), and isn't a file this download replaces"
        case .noRelease:
            "\(path) is already in the library, with no Discogs release in its tags"
        case .unreadable:
            "\(path) is already in the library, and its tags don't read"
        case .anotherOfItsFiles: "two of the download's files go to \(path)"
        }
    }
}

/// Why an album wasn't moved, or was moved only in part, into the library folder.
enum MoveRefusal: Error, Equatable, CustomStringConvertible {
    /// Files already at these destinations: one that turned up after the plan, or an old
    /// file a new one crosses.
    case collisions([String])
    /// The destinations a first run found taken.
    case taken([TakenPath])
    case otherVolume(staging: String, library: String)
    case overlap(staging: String, library: String)
    case notFound(String)
    case outsideStaging(String)
    case outsideLibrary(String)
    /// The library folder, or a destination, isn't under where the share is mounted.
    case outsideShare(String, String)
    case wrongSize(String, found: Int?, expected: Int)
    case unreadable(String, String)
    /// The ledger has no destination for a staged file.
    case notLedgered(String)
    /// A first run found a file gone from the staging folder: a run on another Mac, whose
    /// ledger this one doesn't have, may have moved it.
    case notStaged(String)
    /// The file is neither where it was staged nor where it went.
    case lost(String, String)
    case failed(String, String, String)

    var description: String {
        switch self {
        case .collisions(let paths):
            "already in the library: " + paths.joined(separator: ", ")
        case .taken(let paths): paths.map(\.description).joined(separator: "; ")
        case .otherVolume(let staging, let library):
            "the staging folder \(staging) and the library folder \(library) are on different"
                + " volumes, so a move would be a copy and a delete"
        case .overlap(let staging, let library):
            "the staging folder \(staging) and the library folder \(library) overlap"
        case .notFound(let path): "\(path) can't be found"
        case .outsideStaging(let path): "\(path) isn't inside the staging folder"
        case .outsideLibrary(let path): "\(path) isn't inside the library folder"
        case .outsideShare(let path, let share): "\(path) isn't under the share at \(share)"
        case .wrongSize(let path, let found, let expected):
            "\(path) is \(found.map { "\($0) bytes" } ?? "missing"), not \(expected) bytes"
        case .unreadable(let path, let detail): "\(path)'s tags don't read: \(detail)"
        case .notLedgered(let path): "the import's steps don't say where \(path) goes"
        case .notStaged(let path):
            "\(path) is no longer staged, and this Mac has no record of where it went; resume"
                + " on the Mac that started the import"
        case .lost(let source, let destination):
            "\(source) is neither in the staging folder nor at \(destination)"
        case .failed(let source, let destination, let detail):
            "couldn't move \(source) to \(destination): \(detail)"
        }
    }
}

/// Renames `source` to `destination` with `calls`, never over a file: 0, else the `errno`, with
/// `EEXIST` for a file in the way. A share that refuses `RENAME_EXCL` (`ENOTSUP` or `EINVAL`)
/// gets the name reserved first: an empty file made with `O_CREAT | O_EXCL`, which the server
/// refuses when the name is taken, whichever Mac or app took it, then a plain rename onto that
/// file, which this call made. Another Mac, or Approve and Keep Files Organized on one, can't
/// both have the name (ADR 0147, ADR 0164). A rename that fails removes the empty file, if it's
/// still the one made here.
func renameNeverOver(_ source: String, to destination: String, _ calls: MoveCalls) -> Int32 {
    let exclusive = calls.renameExclusive(source, destination)
    guard exclusive == ENOTSUP || exclusive == EINVAL else { return exclusive }
    logger.notice(
        "the volume refused RENAME_EXCL for \(destination); reserving the name and renaming")
    let reserved = open(destination, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0o600)
    guard reserved >= 0 else { return errno }
    var placeholder = stat()
    let described = fstat(reserved, &placeholder) == 0 ? 0 : errno
    // An SMB create can fail as late as the close.
    let closed = close(reserved) == 0 ? 0 : errno
    guard described == 0 else {
        logger.error("couldn't read back the empty file that reserves \(destination), so it stays")
        return described
    }
    let code = closed == 0 ? calls.rename(source, destination) : closed
    if code != 0 { removePlaceholder(destination, placeholder) }
    return code
}

/// Removes the empty file `renameNeverOver` made at `destination`, unless something else is
/// there now.
private func removePlaceholder(_ destination: String, _ placeholder: stat) {
    var there = stat()
    guard lstat(destination, &there) == 0, there.st_dev == placeholder.st_dev,
        there.st_ino == placeholder.st_ino, there.st_size == 0
    else { return }
    if unlink(destination) != 0 {
        logger.error(
            "couldn't remove the empty file that reserved \(destination): \(errorText(errno))")
    }
}

/// `relative`, a path in the library folder of `listings`, with each part that's there named
/// as its folder lists it. On a volume that ignores case, such as the NAS, a part the tags
/// spell in another case is the same file or folder, and the index and the move list know it
/// by the name it has.
func listedPath(_ relative: String, in listings: LibraryFolderListings) throws -> String {
    var path = listings.libraryFolder
    var listing = listings.ignoresCase
    let parts = relative.split(separator: "/").map(String.init)
    for (place, part) in parts.enumerated() {
        if listing {
            if let listed = try listings.name(matching: part, in: path) {
                path += "/" + listed
                // What the last part is doesn't matter, so it isn't asked.
                listing = place < parts.count - 1 && listings.isDirectory(path)
                continue
            }
            listing = false
        }
        path += "/" + part
    }
    return path
}

/// What `listedPath` reads of a library folder, each folder listed once in a run (an Organize,
/// an Approve, a drop's copies) rather than once a file: on the NAS each listing is a round
/// trip or more, and an album's files share all three folders. A run tells it of each file and
/// folder it makes, renames or removes, so a later file finds them as the volume lists them.
/// Another Mac's changes meanwhile aren't seen, as they weren't between one file's listings
/// and its rename; the renames refuse a name that's taken all the same.
/// Its listings are guarded by `lock`.
public final class LibraryFolderListings: @unchecked Sendable {
    let libraryFolder: String
    private let lock = NSLock()
    private var caseIgnored: Bool?
    /// Each folder listed, by path: its names, by `folded`, the first listed of any two alike.
    private var listings: [String: [String: String]] = [:]
    /// Whether each path asked about is a folder.
    private var folders: [String: Bool] = [:]
    /// Each album folder asked about: the Discogs release id of each audio file in it that
    /// has one, by path.
    private var releases: [String: [String: String]] = [:]
    /// The release ids of the files the run is putting in each folder.
    private var placed: [String: Set<String>] = [:]

    /// Asks nothing of the volume, so make it on any thread.
    public init(_ libraryFolder: String) {
        self.libraryFolder = libraryFolder
    }

    /// What each listing, and each other question to the volume, waits first, for the bench's
    /// slow simulated NAS.
    package struct Latency: Sendable {
        var listingSeconds: Double
        var callSeconds: Double

        package init(listingSeconds: Double, callSeconds: Double) {
            self.listingSeconds = listingSeconds
            self.callSeconds = callSeconds
        }
    }

    /// Nil, as the app leaves it, waits nothing.
    package static var latency: Latency? {
        get { latencyLock.withLock { storedLatency } }
        set { latencyLock.withLock { storedLatency = newValue } }
    }
    private static let latencyLock = NSLock()
    // Guarded by `latencyLock`.
    nonisolated(unsafe) private static var storedLatency: Latency?

    private static func wait(_ seconds: KeyPath<Latency, Double>) {
        if let latency { Thread.sleep(forTimeInterval: latency[keyPath: seconds]) }
    }

    /// Whether the volume ignores case; listings are only read when it does.
    var ignoresCase: Bool {
        lock.withLock {
            if let caseIgnored { return caseIgnored }
            Self.wait(\.callSeconds)
            let sensitive = pathconf(libraryFolder, _PC_CASE_SENSITIVE)
            // A folder not there yet is asked again once a copy has made it.
            if sensitive >= 0 { caseIgnored = sensitive == 0 }
            return sensitive == 0
        }
    }

    /// The name `folder` lists that's `part` but for case, nil when none is.
    func name(matching part: String, in folder: String) throws -> String? {
        try lock.withLock { try names(in: folder)[folded(part)] }
    }

    /// The names `folder` lists, by `folded`. Call it with `lock` held.
    private func names(in folder: String) throws -> [String: String] {
        if let listed = listings[folder] { return listed }
        Self.wait(\.listingSeconds)
        let listed = Dictionary(
            try FileManager.default.contentsOfDirectory(atPath: folder).map { (folded($0), $0) },
            uniquingKeysWith: { first, _ in first })
        listings[folder] = listed
        return listed
    }

    /// Whether `folder` holds, or the run is putting there, a file tagged with a Discogs
    /// release id other than `release`; the files `ignoring` don't count. Reads the tags of
    /// the folder's audio files, once a run. A file with no id, or whose tags don't read, is
    /// of no release.
    func holdsAnotherRelease(than release: String, in folder: String, ignoring: Set<String>)
        throws -> Bool
    {
        let there = isDirectory(folder)
        return try lock.withLock {
            if placed[folder]?.contains(where: { $0 != release }) == true { return true }
            if releases[folder] == nil {
                releases[folder] = there ? readReleases(try names(in: folder).values, folder) : [:]
            }
            return releases[folder]?.contains { !ignoring.contains($0.key) && $0.value != release }
                ?? false
        }
    }

    /// Notes that the run is putting a file of the release `release` in `folder`.
    func placing(_ release: String, in folder: String) {
        lock.withLock { _ = placed[folder, default: []].insert(release) }
    }

    private func readReleases(_ names: some Sequence<String>, _ folder: String)
        -> [String: String]
    {
        let paths = names.filter { name in
            !name.hasPrefix(".")
                && audioFileExtensions.contains((name as NSString).pathExtension.lowercased())
        }.map { folder + "/" + $0 }
        let read = readEach(paths) { path -> String? in
            do {
                let url = URL(fileURLWithPath: path, isDirectory: false)
                return releaseID(of: try readMetadata(at: url).metadata.tags)
            } catch {
                logger.error("\(path)'s tags don't read, so it counts as no release: \(error)")
                return nil
            }
        }
        return Dictionary(
            zip(paths, read).compactMap { path, release in release.map { (nfc(path), $0) } },
            uniquingKeysWith: { first, _ in first })
    }

    func isDirectory(_ path: String) -> Bool {
        lock.withLock {
            if let known = folders[path] { return known }
            Self.wait(\.callSeconds)
            let found = pathIsDirectory(path)
            folders[path] = found
            return found
        }
    }

    /// Notes that the run made a file or folder at `path`, and any folders above it it lacked,
    /// `made` among them: folders it made empty, so they needn't be listed.
    func added(_ path: String, making made: [String] = []) {
        lock.withLock {
            for folder in made { listings[folder] = [:] }
            folders[path] = nil
            var child = path
            while child.count > libraryFolder.count {
                let parent = (child as NSString).deletingLastPathComponent
                let name = (child as NSString).lastPathComponent
                // Something is in it now, so it's a folder.
                folders[parent] = true
                if listings[parent] != nil, listings[parent]?[folded(name)] == nil {
                    listings[parent]?[folded(name)] = name
                }
                child = parent
            }
        }
    }

    /// Notes that the run removed or renamed away the file or folder at `path`.
    func removed(_ path: String) {
        lock.withLock {
            let parent = (path as NSString).deletingLastPathComponent
            let name = (path as NSString).lastPathComponent
            folders[path] = nil
            listings[path] = nil
            releases[path] = nil
            releases[parent]?[nfc(path)] = nil
            // The volume holds no other name alike but for case, so none is listed in its place.
            if listings[parent]?[folded(name)] == name { listings[parent]?[folded(name)] = nil }
        }
    }

    /// `name` as a volume that ignores case compares it, as `Spelling.key` does a path: a
    /// name the tags spell another way but for case or composition finds the folder that's
    /// there.
    func folded(_ name: String) -> String {
        nfc(name).folding(options: .caseInsensitive, locale: nil)
    }
}

/// Whether the part of the folder `folder` that exists, its links followed, is `library` (the
/// library folder, resolved) or inside it. The rest are names `libraryFolderPath` made, which
/// hold no `..`.
func isFolder(_ folder: String, in library: String) -> Bool {
    var existing = folder
    while !pathExists(existing), existing != "/" {
        existing = (existing as NSString).deletingLastPathComponent
    }
    guard let real = resolved(existing) else { return false }
    return real == library || isPath(real, under: library)
}

func nfc(_ path: String) -> String { path.precomposedStringWithCanonicalMapping }

func pathIsDirectory(_ path: String) -> Bool {
    var info = stat()
    return lstat(path, &info) == 0 && info.st_mode & S_IFMT == S_IFDIR
}

/// Whether anything is at `path`, a symbolic link included.
func pathExists(_ path: String) -> Bool {
    var info = stat()
    return lstat(path, &info) == 0
}

func sizeOf(_ path: String) -> Int? {
    var info = stat()
    return lstat(path, &info) == 0 ? Int(info.st_size) : nil
}

/// `path` with every symbolic link followed and `.` and `..` gone; nil when it doesn't exist.
func resolved(_ path: String) -> String? {
    guard let real = realpath(path, nil) else { return nil }
    defer { free(real) }
    return String(cString: real)
}

func errorText(_ code: Int32) -> String { String(cString: strerror(code)) }
