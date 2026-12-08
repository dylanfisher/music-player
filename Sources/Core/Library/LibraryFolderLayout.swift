import Foundation
import Metadata

/// Where a file copied into the library folder goes, relative to it (ADR 0124):
/// `<album artist, else artist>/<album>/<disc-track title>.<extension>`, as Swinsian lays out
/// its library folder. The track number has two digits, after the disc number and a hyphen when
/// the album has more than one disc. A file with no track number is named by its title alone,
/// one with no title by its own file name, and a missing artist or album is "Unknown Artist" or
/// "Unknown Album". Every part, the extension too, goes through `safeName`, so tags and a
/// staged file's name give three components inside the library folder, none `.` or `..`.
/// `suffix`, one of `releaseSuffixes`, ends the album folder's name, for a release kept apart
/// from another of the same title.
func libraryFolderPath(for tags: TrackTags, of source: String, apart suffix: String = "")
    -> String
{
    let artist = folderName(tags.albumArtist ?? tags.artist, else: "Unknown Artist")
    let album = folderName(tags.album, else: "Unknown Album", suffix: suffix)
    let title = tags.title.flatMap(nonEmpty) ?? displayName(source)
    let number = tags.trackNumber.map { track in
        let digits = String(format: "%02d", track)
        let multiDisc = (tags.discTotal ?? 0) > 1 || (tags.discNumber ?? 1) > 1
        return multiDisc ? "\(tags.discNumber ?? 1)-\(digits) " : "\(digits) "
    }
    let ext = safeName((source as NSString).pathExtension, maxBytes: maxExtensionBytes)
    return artist + "/" + album + "/" + fileName(stem: (number ?? "") + title, extension: ext)
}

/// Why a file has no place in the library folder.
enum LayoutProblem: Error {
    /// Its tags don't read.
    case unreadable(String)
    /// A folder on the way to its place can't be listed.
    case unlisted(String)
}

/// The Discogs release id `tags` carry, trimmed as the index keeps it; nil for none.
func releaseID(of tags: TrackTags) -> String? {
    tags.custom[DiscogsKey.releaseID].flatMap(nonEmpty)
}

/// What can end the album folder's name of a file with `tags`, to keep its release apart from
/// another of the same artist and title (ADR 0243), in the order they're tried: the year, the
/// catalog number, the release id. None for a file with no release id, which can't be told
/// from another release.
func releaseSuffixes(_ tags: TrackTags) -> [String] {
    guard let release = releaseID(of: tags) else { return [] }
    let year = tags.date.map { String($0.prefix(4)) }.flatMap { year in
        year.count == 4 && year.allSatisfy { $0.isASCII && $0.isNumber } ? year : nil
    }
    return [year, tags.catalogNumber, release].compactMap { $0 }
        .map { safeName($0, maxBytes: maxSuffixBytes) }.filter { !$0.isEmpty }
        .map { " (\($0))" }
}

/// Where the file at `source` goes in the library folder of `listings` by its tags:
/// `libraryFolderPath`, with each part already there named as its folder lists it
/// (`listedPath`). A file with a Discogs release id whose album folder holds another release
/// goes to the first folder of `releaseSuffixes` that holds none, or the last when they all
/// do; one already in any of its folders stays in it, so a folder two releases shared before
/// keeps both, and Organize never moves a file back (ADR 0243). The files `ignoring`, an
/// upgrade's old files, don't count as another release. Reads the file, unless `tags` is what
/// `layoutTags` read of it, lists folders and reads the tags of an album folder's files, so
/// call it off the main thread.
func layoutDestination(
    of source: String, in listings: LibraryFolderListings,
    tags: Result<TrackTags, LayoutProblem>? = nil, ignoring: Set<String> = []
) throws(LayoutProblem) -> String {
    let tags = try (tags ?? layoutTags(of: source)).get()
    do {
        let plain = try listedPath(libraryFolderPath(for: tags, of: source), in: listings)
        guard let release = releaseID(of: tags) else { return plain }
        let places =
            [plain]
            + (try releaseSuffixes(tags).map {
                try listedPath(libraryFolderPath(for: tags, of: source, apart: $0), in: listings)
            })
        // As the volume compares names.
        let key = { (path: String) in listings.ignoresCase ? listings.folded(path) : nfc(path) }
        let home = key(parentOf(source))
        if let stays = places.first(where: { key(parentOf($0)) == home }) { return stays }
        for place in places {
            let folder = parentOf(place)
            if try !listings.holdsAnotherRelease(than: release, in: folder, ignoring: ignoring) {
                listings.placing(release, in: folder)
                return place
            }
        }
        return places.last ?? plain
    } catch {
        throw .unlisted("\(error)")
    }
}

private func parentOf(_ path: String) -> String { (path as NSString).deletingLastPathComponent }

/// The tags of the file at `source` that `layoutDestination` places it by.
func layoutTags(of source: String) -> Result<TrackTags, LayoutProblem> {
    do {
        return .success(
            try readMetadata(at: URL(fileURLWithPath: source, isDirectory: false)).metadata.tags)
    } catch {
        return .failure(.unreadable("\(error)"))
    }
}

/// The most bytes a name may have: APFS and HFS+ take 255 in UTF-8.
private let maxNameBytes = 255
/// The most bytes an extension keeps, so a name its source gave a long one still has room for
/// its stem. Audio files' extensions have four or five.
private let maxExtensionBytes = 16
/// The most bytes of a year, catalog number or release id an album folder's name ends with.
private let maxSuffixBytes = 64

private func nonEmpty(_ text: String) -> String? {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? nil : trimmed
}

/// `tag` as a folder's name, cut short so it fits with `suffix` after it.
private func folderName(_ tag: String?, else fallback: String, suffix: String = "") -> String {
    let name = safeName(tag ?? "", maxBytes: maxNameBytes - suffix.utf8.count)
    return (name.isEmpty ? fallback : name) + suffix
}

/// `stem.extension`, the stem cut short so the whole name fits; `stem` alone when the extension
/// is empty.
private func fileName(stem: String, extension ext: String) -> String {
    let suffix = ext.isEmpty ? "" : "." + ext
    let name = safeName(stem, maxBytes: maxNameBytes - suffix.utf8.count)
    return (name.isEmpty ? "Untitled" : name) + suffix
}

/// `text` as one path component a Mac volume or an SMB share takes: a colon before a space
/// becomes ` - ` and any other colon `-`, so a subtitle still reads as one; `/` and the other
/// characters Windows and SMB servers refuse (`\ * ? " < > |`) become `_`; control characters
/// go, and leading dots and spaces go, since a name starting with a dot is hidden and the
/// scanner skips it. Trailing dots and spaces go too, which SMB servers drop or refuse. The
/// result is cut, at a whole character, to `maxBytes` of UTF-8, and may be empty.
func safeName(_ text: String, maxBytes: Int) -> String {
    let composed = text.precomposedStringWithCanonicalMapping
    // Most names have no colon, and both replacements need one. By its bytes, since a colon a
    // combining mark follows isn't a `Character` of its own.
    let colons =
        composed.utf8.contains(UInt8(ascii: ":"))
        ? composed
            .replacingOccurrences(of: #"\s*:\s+"#, with: " - ", options: .regularExpression)
            .replacingOccurrences(of: ":", with: "-")
        : composed
    var name = String(
        colons.compactMap { character -> Character? in
            if unsafeNameCharacters.contains(character) { return "_" }
            if character.unicodeScalars.allSatisfy({ $0.properties.generalCategory == .control }) {
                return nil
            }
            return character
        })
    name = name.trimmingCharacters(in: nameEdges)
    while name.utf8.count > maxBytes { name.removeLast() }
    // Cutting can leave a space or a dot at the end.
    return name.trimmingCharacters(in: nameEdges)
}

/// What `safeName` makes `_`.
private let unsafeNameCharacters = Set<Character>("/\\*?\"<>|")
/// What `safeName` trims from both ends.
private let nameEdges = CharacterSet(charactersIn: ". ").union(.whitespacesAndNewlines)
