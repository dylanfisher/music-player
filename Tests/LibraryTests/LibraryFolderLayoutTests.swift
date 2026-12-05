import Foundation
import Testing

@testable import Library
@testable import Metadata

private func tags(
    title: String? = "Song", artist: String? = "Artist", album: String? = "Album",
    albumArtist: String? = nil, track: Int? = 3, disc: Int? = nil, discs: Int? = nil
) -> TrackTags {
    var tags = TrackTags()
    tags.title = title
    tags.artist = artist
    tags.album = album
    tags.albumArtist = albumArtist
    tags.trackNumber = track
    tags.discNumber = disc
    tags.discTotal = discs
    return tags
}

@Test func aFileGoesUnderItsAlbumArtistAndAlbumByNumberAndTitle() {
    #expect(libraryFolderPath(for: tags(), of: "/in/x.flac") == "Artist/Album/03 Song.flac")
    #expect(
        libraryFolderPath(for: tags(albumArtist: "Various Artists"), of: "/in/x.m4a")
            == "Various Artists/Album/03 Song.m4a")
}

@Test func aDiscNumberLeadsWhenTheAlbumHasMoreThanOneDisc() {
    #expect(
        libraryFolderPath(for: tags(disc: 1, discs: 2), of: "/x.flac")
            == "Artist/Album/1-03 Song.flac")
    #expect(libraryFolderPath(for: tags(disc: 2), of: "/x.flac") == "Artist/Album/2-03 Song.flac")
    #expect(
        libraryFolderPath(for: tags(disc: 1, discs: 1), of: "/x.flac")
            == "Artist/Album/03 Song.flac")
}

@Test func missingTagsFallBackToTheFileNameAndUnknownFolders() {
    #expect(
        libraryFolderPath(
            for: tags(title: nil, artist: nil, album: nil, track: nil), of: "/in/My Rip.mp3")
            == "Unknown Artist/Unknown Album/My Rip.mp3")
    #expect(
        libraryFolderPath(for: tags(title: "  ", artist: "", album: "..."), of: "/in/b.flac")
            == "Unknown Artist/Unknown Album/03 b.flac")
}

@Test func namesLoseWhatAVolumeOrAShareRefuses() {
    #expect(
        libraryFolderPath(
            for: tags(title: "What?/Why: \"Now\"", artist: "AC/DC", album: ".hidden "),
            of: "/x.flac") == "AC_DC/hidden/03 What__Why - _Now_.flac")
    #expect(safeName("a\u{0}b\u{1F}c\u{7F}", maxBytes: 255) == "abc")
    #expect(safeName("  .. Intro. ", maxBytes: 255) == "Intro")
}

@Test func aColonBecomesADashSoASubtitleStillReads() {
    #expect(
        libraryFolderPath(
            for: tags(title: "Intro (5:40)", album: "Éthiopiques 22: More Vintage! 1972-1974"),
            of: "/x.flac")
            == "Artist/Éthiopiques 22 - More Vintage! 1972-1974/03 Intro (5-40).flac")
    #expect(safeName("Live :  Paris", maxBytes: 255) == "Live - Paris")
}

@Test func aLongNameIsCutToFitWithItsExtension() {
    let name =
        (libraryFolderPath(
            for: tags(title: String(repeating: "é", count: 300)), of: "/x.flac") as NSString)
        .lastPathComponent
    #expect(name.utf8.count <= 255)
    #expect(name.hasSuffix("é.flac"))
    #expect(name.hasPrefix("03 é"))
}

/// Tags and a source's name that name a path give three components inside the library folder,
/// none `.` or `..`, and no leading `/` (ADR 0025, row 73).
@Test(arguments: ["../..", "..", "/etc/passwd", ".", "../../../etc", "a/../../b"])
func aTagThatNamesAPathStaysOneComponent(_ hostile: String) {
    for path in [
        libraryFolderPath(for: tags(artist: hostile), of: "/in/x.flac"),
        libraryFolderPath(for: tags(albumArtist: hostile), of: "/in/x.flac"),
        libraryFolderPath(for: tags(album: hostile), of: "/in/x.flac"),
        libraryFolderPath(for: tags(title: hostile, track: nil), of: "/in/x.flac"),
        libraryFolderPath(for: tags(title: nil, track: nil), of: "/in/\(hostile).flac"),
    ] {
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        #expect(parts.count == 3, "\(path)")
        #expect(!path.hasPrefix("/"), "\(path)")
        #expect(parts.allSatisfy { !$0.isEmpty && $0 != "." && $0 != ".." }, "\(path)")
    }
}

/// The extension a source's name gives is held to the same rule, and dropped when nothing of
/// it is left.
@Test func theExtensionGoesThroughTheSafeNameRule() {
    #expect(libraryFolderPath(for: tags(), of: "/in/x.fl:ac") == "Artist/Album/03 Song.fl-ac")
    #expect(libraryFolderPath(for: tags(), of: "/in/x. ") == "Artist/Album/03 Song")
    #expect(libraryFolderPath(for: tags(), of: "/in/x.\u{1}") == "Artist/Album/03 Song")
    let long = libraryFolderPath(
        for: tags(title: String(repeating: "t", count: 300)),
        of: "/in/x." + String(repeating: "e", count: 300))
    let name = String(long.split(separator: "/")[2])
    #expect(name.utf8.count <= 255)
    #expect(name.hasSuffix("." + String(repeating: "e", count: 16)))
}

/// `safeName` before it skipped the colon replacements for a name without one (ADR 0231), kept
/// to compare the fast path against.
private func safeNameAsItWas(_ text: String, maxBytes: Int) -> String {
    let unsafe = Set("/\\*?\"<>|")
    let colons = text.precomposedStringWithCanonicalMapping
        .replacingOccurrences(of: #"\s*:\s+"#, with: " - ", options: .regularExpression)
        .replacingOccurrences(of: ":", with: "-")
    var name = String(
        colons.compactMap { character -> Character? in
            if unsafe.contains(character) { return "_" }
            if character.unicodeScalars.allSatisfy({ $0.properties.generalCategory == .control }) {
                return nil
            }
            return character
        })
    let edges = CharacterSet(charactersIn: ". ").union(.whitespacesAndNewlines)
    name = name.trimmingCharacters(in: edges)
    while name.utf8.count > maxBytes { name.removeLast() }
    return name.trimmingCharacters(in: edges)
}

@Test func safeNamesWithAndWithoutAColonAreAsTheyWere() {
    let fixed: [(String, Int, String)] = [
        ("Plain Title", 255, "Plain Title"),
        ("Café del Mar", 255, "Café del Mar"),
        ("Cafe\u{301} decomposed", 255, "Café decomposed"),
        ("Act 1: Overture", 255, "Act 1 - Overture"),
        ("Act 1 :Overture", 255, "Act 1 -Overture"),
        ("5:40", 255, "5-40"),
        (":\u{301} accented colon", 255, ":\u{301} accented colon"),
        ("日本語: タイトル", 255, "日本語 - タイトル"),
        ("Ünïcödé/Name?", 255, "Ünïcödé_Name_"),
        ("Tab\there", 255, "Tabhere"),
        ("trailing :", 255, "trailing -"),
        ("🎵 Song 🎶", 255, "🎵 Song 🎶"),
        ("ÉÉÉÉ", 5, "ÉÉ"),
        ("a: b", 3, "a -"),
        ("\u{FF1A}fullwidth", 255, "\u{FF1A}fullwidth"),
        ("...", 255, ""),
    ]
    for (text, maxBytes, expected) in fixed {
        #expect(safeName(text, maxBytes: maxBytes) == expected, "\(text)")
        #expect(safeNameAsItWas(text, maxBytes: maxBytes) == expected, "\(text)")
    }
    var generator = SystemRandomNumberGenerator()
    let pieces = [
        "a", "Z", " ", ":", " : ", ".", "/", "?", "é", "e\u{301}", "\u{301}", "日", "🎵", "\t",
        "\n", "\u{0}", "\u{7F}", "\u{FF1A}", "\u{A0}", "\u{2003}", "-", "*", "|",
    ]
    for _ in 0..<5000 {
        let text = (0..<Int.random(in: 0...12, using: &generator)).map { _ in
            pieces.randomElement(using: &generator)!
        }.joined()
        let maxBytes = Int.random(in: 1...20, using: &generator)
        #expect(
            safeName(text, maxBytes: maxBytes) == safeNameAsItWas(text, maxBytes: maxBytes),
            "\(text.unicodeScalars.map { String($0.value, radix: 16) })")
    }
}
