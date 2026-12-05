import Foundation
import Library
import SQLite
import Testing

@testable import Discogs

/// A release in the dump's XML. `tracks` are `track(…)`s and `heading(…)`s.
private func release(
    _ id: Int, artist: String = "Persuader", anv: String? = nil, title: String = "Stockholm",
    master: Int? = nil, main: Bool = false, label: String = "Svek", catno: String = "SK 032",
    secondCatno: String? = nil,
    format: String = "CD", descriptions: [String] = [], secondFormat: String? = nil,
    released: String? = nil,
    country: String? = nil,
    barcode: String? = nil, tracks: [String]
) -> String {
    let descriptionsXML =
        descriptions.isEmpty
        ? ""
        : "<descriptions>"
            + descriptions.map { "<description>\($0)</description>" }.joined()
            + "</descriptions>"
    let releasedXML =
        (released.map { "<released>\($0)</released>" } ?? "")
        + (country.map { "<country>\($0)</country>" } ?? "")
    let secondXML = secondCatno.map { #"<label name="Other" catno="\#($0)" id="6"/>"# } ?? ""
    let anvXML = anv.map { "<anv>\($0)</anv>" } ?? ""
    let secondFormatXML = secondFormat.map { #"<format name="\#($0)" qty="1"/>"# } ?? ""
    let masterXML =
        master.map { #"<master_id is_main_release="\#(main)">\#($0)</master_id>"# } ?? ""
    let barcodeXML =
        barcode.map { #"<identifiers><identifier type="Barcode" value="\#($0)"/></identifiers>"# }
        ?? ""
    return
        #"<release id="\#(id)"><artists><artist><id>1</id><name>\#(artist)</name>\#(anvXML)</artist></artists><title>\#(title)</title><labels><label name="\#(label)" catno="\#(catno)" id="5"/>\#(secondXML)</labels><formats><format name="\#(format)" qty="1">\#(descriptionsXML)</format>\#(secondFormatXML)</formats>\#(releasedXML)\#(masterXML)<tracklist>\#(tracks.joined())</tracklist>\#(barcodeXML)</release>"#
        + "\n"
}

private func track(_ position: String, _ title: String, _ duration: String = "") -> String {
    "<track><position>\(position)</position><title>\(title)</title><duration>\(duration)</duration></track>"
}

private func heading(_ title: String) -> String {
    "<track><position></position><title>\(title)</title><duration></duration></track>"
}

private func index(_ title: String, _ parts: [String]) -> String {
    "<track><position></position><title>\(title)</title><sub_tracks>\(parts.joined())</sub_tracks></track>"
}

private func master(_ id: Int, main: Int, artist: String = "Persuader", title: String = "Stockholm")
    -> String
{
    #"<master id="\#(id)"><main_release>\#(main)</main_release><artists><artist><id>1</id><name>\#(artist)</name></artist></artists><title>\#(title)</title></master>"#
        + "\n"
}

/// Stockholm's three tracks, as Discogs lists them.
private let stockholm = [
    track("1", "Östermalm", "4:45"), track("2", "Gamla Stan", "6:10"),
    track("3", "Kungsholmen", "5:00"),
]

/// An album with a track per title, each `seconds` long, numbered from 1.
private func album(
    _ titles: [String], seconds: [Double] = [285, 370, 300], artist: String? = "Persuader",
    title: String = "Stockholm", label: String? = nil, catalogNumber: String? = nil,
    barcode: String? = nil, date: String? = nil, media: String? = nil, country: String? = nil,
    releaseIDs: [String?] = []
) -> DiscogsAlbum {
    DiscogsAlbum(
        id: 1, title: title, artist: artist, label: label, catalogNumber: catalogNumber,
        barcode: barcode, date: date, media: media, country: country,
        tracks: titles.enumerated().map { number, title in
            DiscogsAlbum.Track(
                fileID: Int64(100 + number), title: title,
                seconds: number < seconds.count ? seconds[number] : 200, trackNumber: number + 1,
                releaseID: number < releaseIDs.count ? releaseIDs[number] : nil)
        })
}

private let stockholmTitles = ["Östermalm", "Gamla Stan", "Kungsholmen"]

/// Matches `album` against a catalog of `releases` and `masters`.
private func match(_ album: DiscogsAlbum, masters: String = "", releases: String) throws
    -> AlbumMatch
{
    let folder = try DumpFolder()
    try folder.write("20261101", masters: masters, releases: releases)
    return try AlbumMatcher(try folder.importedCatalog(), skippingVideo: false).match(album)
}

@Test func anAlbumThatFitsOneReleaseIsExactWithEachFileOnItsTrack() throws {
    let result = try match(album(stockholmTitles), releases: release(10, tracks: stockholm))
    #expect(result.tier == .exact)
    #expect(result.releaseID == 10)
    #expect(result.mapping == [100: 0, 101: 1, 102: 2])
    #expect(result.tracks.map(\.position) == ["1", "2", "3"])
    #expect(result.candidates.isEmpty)
}

@Test func aTracklistThatFitsWellButNotEveryTitleIsLikely() throws {
    let result = try match(
        album(["Östermalm", "Gamla Stan", "Something Else Entirely"]),
        releases: release(10, tracks: stockholm))
    #expect(result.tier == .likely)
    #expect(result.releaseID == 10)
}

@Test func lengthsThatDisagreeMakeAnExactTracklistLikely() throws {
    let result = try match(
        album(stockholmTitles, seconds: [285, 370, 420]), releases: release(10, tracks: stockholm))
    #expect(result.tier == .likely)
    // Within the tolerance is agreeing.
    let close = try match(
        album(stockholmTitles, seconds: [287.5, 368, 300]), releases: release(10, tracks: stockholm)
    )
    #expect(close.tier == .exact)
}

@Test func aBonusTrackMakesTheAlbumIncompleteWithTheRestMapped() throws {
    let result = try match(
        album(
            ["Östermalm", "Bonus Beat", "Gamla Stan", "Kungsholmen"], seconds: [285, 100, 370, 300]),
        releases: release(10, tracks: stockholm))
    #expect(result.tier == .incomplete)
    #expect(result.releaseID == 10)
    #expect(result.mapping == [100: 0, 102: 1, 103: 2])
}

@Test func aHiddenTrackTheAlbumLacksMakesItIncomplete() throws {
    let result = try match(
        album(stockholmTitles),
        releases: release(10, tracks: stockholm + [track("4", "Untitled Hidden Track", "1:00")]))
    #expect(result.tier == .incomplete)
    #expect(result.mapping == [100: 0, 101: 1, 102: 2])
}

@Test func anAlbumNothingIsFoundForHasNoCandidate() throws {
    let result = try match(
        album(stockholmTitles, artist: "Nobody", title: "Nothing"),
        releases: release(10, tracks: stockholm))
    #expect(result.tier == .noCandidate)
    #expect(result.releaseID == nil)
    #expect(result.mapping.isEmpty)
}

/// An album whose title finds nothing is looked for among its artist's releases, which only
/// count when they fit as Likely would; found that way, it's never Exact (ADR 0174).
@Test func anAlbumWithAWrongTitleIsFoundByItsArtistAloneAndIsOnlyLikely() throws {
    let result = try match(
        album(stockholmTitles, title: "Untitled Rip 2004"), releases: release(10, tracks: stockholm)
    )
    #expect(result.tier == .likely)
    #expect(result.releaseID == 10)
    #expect(result.reasons == [.foundByArtistOnly])
    #expect(result.confidence == 85)
    #expect(result.safety == nil)
    #expect(needsAPI(result, choosing: nil), "Both still asks the API for its title")
    let byTitle = try match(album(stockholmTitles), releases: release(10, tracks: stockholm))
    #expect(!needsAPI(byTitle, choosing: nil))

    let unlike = try match(
        album(["One", "Two", "Three"], title: "Untitled Rip 2004"),
        releases: release(10, tracks: stockholm))
    #expect(unlike.tier == .noCandidate, "the artist's releases that don't fit aren't kept")
    let anyone = try match(
        album(stockholmTitles, artist: "Unknown Artist", title: "Untitled Rip 2004"),
        releases: release(10, artist: "Unknown Artist", tracks: stockholm))
    #expect(anyone.tier == .noCandidate, "a credit for no known artist isn't searched alone")
}

/// A catalog number in the title's brackets, with no number in the tags, finds the release on
/// the album's label and settles a tie as the tags' number would (ADR 0174).
@Test func aCatalogNumberInTheTitleFindsTheReleaseAndSettlesTheTie() throws {
    let found = try match(
        album(stockholmTitles, artist: "Nobody", title: "Holm [SK 032]", label: "Svek"),
        releases: release(10, tracks: stockholm))
    #expect(found.tier == .exact)
    #expect(found.foundBy == .labelAndCatalogNumber)

    let releases =
        release(10, master: 100, catno: "SK 031", tracks: stockholm)
        + release(11, master: 100, catno: "SK 032", tracks: stockholm)
    let tied = try match(
        album(stockholmTitles, title: "Stockholm [SK 032]"), masters: master(100, main: 10),
        releases: releases)
    #expect(tied.releaseID == 11)
    #expect(tied.tier == .exact)
    let web = try match(
        album(stockholmTitles, title: "Stockholm (SK 032-WEB)"), masters: master(100, main: 10),
        releases: releases)
    #expect(web.releaseID == 11, "the number without its format word")
}

/// Titles Fit: every title in order and the count, some lengths off but at least half the
/// known ones agreeing, at least three files, the titles distinctive (ADR 0174).
@Test func anAlbumWhoseTitlesFitButSomeLengthsDontIsTitlesFit() throws {
    let releases = release(10, tracks: stockholm)
    let oneOff = try match(album(stockholmTitles, seconds: [285, 370, 420]), releases: releases)
    #expect(oneOff.tier == .likely)
    #expect(oneOff.safety == .titlesFit)
    let twoOff = try match(album(stockholmTitles, seconds: [285, 470, 420]), releases: releases)
    #expect(twoOff.safety == nil, "fewer than half the lengths agree")
    let single = try match(
        album(["Östermalm", "Gamla Stan"], seconds: [285, 470]),
        releases: release(10, tracks: Array(stockholm.prefix(2))))
    #expect(single.safety == nil, "two files")
    let untitled = ["Untitled 1", "Untitled 2", "Untitled 3"]
    let numbered = try match(
        album(untitled, seconds: [285, 370, 420]),
        releases: release(
            10,
            tracks: [
                track("1", "Untitled 1", "4:45"), track("2", "Untitled 2", "6:10"),
                track("3", "Untitled 3", "5:00"),
            ]))
    #expect(numbered.tier == .likely)
    #expect(numbered.safety == nil, "titles that differ only by a number")
}

/// Safe needs the tie, if any, to be with pressings of the same album, and titles that say
/// little need every length known (ADR 0174).
@Test func aSafeAlbumIsTiedOnlyWithItsOwnAlbumAndNeedsLengthsForUntitledTracks() throws {
    let pressings =
        release(10, master: 100, tracks: stockholm) + release(11, master: 100, tracks: stockholm)
    let same = try match(
        album(stockholmTitles), masters: master(100, main: 10), releases: pressings)
    #expect(same.reasons == [.tiedAfterTieBreak, .foundByTitleOnly])
    #expect(same.safety == .safe)

    // A compilation of the same tracks, found by the same catalog number, is another album.
    let compilation =
        release(10, master: 100, tracks: stockholm)
        + release(20, title: "The Best Of", master: 200, tracks: stockholm)
    let across = try match(
        album(stockholmTitles, label: "Svek", catalogNumber: "SK 032"),
        masters: master(100, main: 10) + master(200, main: 20, title: "The Best Of"),
        releases: compilation)
    #expect(across.reasons == [.tiedAfterTieBreak])
    #expect(across.safety == nil)
    #expect(across.confidence == 90, "5 for the tie and 5 more for another album")

    let untitled = ["Untitled 1", "Untitled 2", "Untitled 3"]
    func untitledPressings(_ length: String) -> String {
        let tracks = untitled.enumerated().map { track(String($0.offset + 1), $0.element, length) }
        return release(10, master: 100, tracks: tracks) + release(11, master: 100, tracks: tracks)
    }
    let unknown = try match(
        album(untitled, seconds: [300, 300, 300]), masters: master(100, main: 10),
        releases: untitledPressings(""))
    #expect(unknown.tier == .likely)
    #expect(unknown.safety == nil, "no length vouches for the titles")
    #expect(
        unknown.confidence == 70,
        "5 off for unknown lengths, 15 for the titles, 10 tied and by title")
    let known = try match(
        album(untitled, seconds: [300, 300, 300]), masters: master(100, main: 10),
        releases: untitledPressings("5:00"))
    #expect(known.safety == .safe)
    #expect(known.confidence == 90)
}

@Test func anAlbumWithOneReleaseIDIsMatchedToThatReleaseThoughAnotherFits() throws {
    let result = try match(
        album(stockholmTitles, releaseIDs: ["11", "11", "11"]),
        releases: release(10, tracks: stockholm)
            + release(11, tracks: [track("1", "Other", "1:00")]))
    #expect(result.tier == .matched)
    #expect(result.releaseID == 11)
    #expect(result.candidates.map(\.releaseID) == [10])
}

@Test func anAlbumWithSomeOrMixedReleaseIDsIsIncomplete() throws {
    let releases = release(10, tracks: stockholm) + release(11, tracks: stockholm)
    for ids in [["10", nil, "10"], ["10", "11", "10"]] {
        let result = try match(album(stockholmTitles, releaseIDs: ids), releases: releases)
        #expect(result.tier == .incomplete, "\(ids)")
        #expect(result.releaseID == 10, "\(ids)")
    }
}

@Test func releasesThatFitEquallyAreSettledByTheCatalogNumberInTheTagsFirst() throws {
    // The tags' catalog number beats a CD that is the master's main release.
    let releases =
        release(10, master: 100, main: true, catno: "SK 1", tracks: stockholm)
        + release(11, master: 100, catno: "SK 2", format: "Vinyl", tracks: stockholm)
    let byNumber = try match(
        album(stockholmTitles, label: "Svek", catalogNumber: "SK-2"),
        masters: master(100, main: 10), releases: releases)
    #expect(byNumber.tier == .exact)
    #expect(byNumber.releaseID == 11)
    #expect(byNumber.candidates.map(\.releaseID) == [10])
}

@Test func aNumberSpelledAsTheTagsSpellItBeatsOneThatOnlyFoldsTheSame() throws {
    let releases =
        release(10, master: 100, catno: "VIVACE1001", format: "File", tracks: stockholm)
        + release(
            11, master: 100, main: true, catno: "vivace1001", format: "Vinyl", tracks: stockholm)
    let result = try match(
        album(stockholmTitles, catalogNumber: "vivace1001"), masters: master(100, main: 11),
        releases: releases)
    #expect(result.tier == .exact)
    #expect(result.releaseID == 11)
}

@Test func theFirstLabelsNumberAndTheBarcodeTogetherCountMost() throws {
    // CATALOGNUMBER is the first label's number: one on a second label counts less.
    let labels =
        release(10, master: 100, main: true, catno: "X 1", secondCatno: "8416", tracks: stockholm)
        + release(11, master: 100, catno: "8416", format: "Vinyl", tracks: stockholm)
    let first = try match(
        album(stockholmTitles, catalogNumber: "8416"), masters: master(100, main: 10),
        releases: labels)
    #expect(first.tier == .exact)
    #expect(first.releaseID == 11)
    // Both releases have the barcode; only one has the number as well.
    let both =
        release(
            10, master: 100, main: true, catno: "0888072340275", barcode: "8 88072 34027 5",
            tracks: stockholm)
        + release(
            11, master: 100, catno: "FAN-34027", format: "Vinyl", barcode: "8 88072 34027 5",
            tracks: stockholm)
    let result = try match(
        album(stockholmTitles, catalogNumber: "FAN-34027", barcode: "8 88072 34027 5"),
        masters: master(100, main: 10), releases: both)
    #expect(result.tier == .exact)
    #expect(result.releaseID == 11)
}

@Test func mediaAndDatesFitWhatDiscogsHasSinceFilledIn() throws {
    let releases =
        release(10, master: 100, main: true, released: "1966", tracks: stockholm)
        + release(
            11, master: 100, format: "Vinyl", descriptions: ["LP", "Stereo"],
            released: "1965-01-00", tracks: stockholm)
        + release(
            12, master: 100, format: "Vinyl", descriptions: ["LP", "Stereo"], released: "1966",
            tracks: stockholm)
    let result = try match(
        album(stockholmTitles, date: "1965", media: "Vinyl (LP)"), masters: master(100, main: 10),
        releases: releases)
    #expect(result.tier == .exact)
    #expect(result.releaseID == 11)
    let format = CatalogRelease.Format(name: "Vinyl", descriptions: ["LP", "Album", "Stereo"])
    #expect(fits("Vinyl (LP,Album)", format))
    #expect(fits("Vinyl (LP), CD (Album)", format))
    #expect(fits("Vinyl", format))
    #expect(!fits("Vinyl (LP,Mono)", format))
    #expect(!fits("CD (LP)", format))
    #expect(datesFit("1965", "1965-01-00"))
    #expect(datesFit("1965-01-15", "1965-01-00"))
    #expect(!datesFit("1965-02-00", "1965-01-00"))
    #expect(!datesFit("196", "1965"))
}

@Test func theTagsCountrySettlesReleasesTheDateDoesNot() throws {
    let releases =
        release(10, master: 100, main: true, released: "1965", country: "Canada", tracks: stockholm)
        + release(11, master: 100, released: "1965", country: "UK &amp; Europe", tracks: stockholm)
        + release(12, master: 100, released: "1965", country: "US", tracks: stockholm)
    let exact = try match(
        album(stockholmTitles, date: "1965", country: "US"), masters: master(100, main: 10),
        releases: releases)
    #expect(exact.tier == .exact)
    #expect(exact.releaseID == 12)
    // Discogs has since widened the country to a region.
    let fitted = try match(
        album(stockholmTitles, date: "1965", country: "UK"), masters: master(100, main: 10),
        releases: releases)
    #expect(fitted.tier == .exact)
    #expect(fitted.releaseID == 11)
    #expect(countriesFit("UK", "UK & Europe"))
    #expect(countriesFit("UK & Europe", "europe"))
    #expect(!countriesFit("UK", "US"))
    #expect(!countriesFit("", "US"))
}

@Test func aReleaseFitsTheFilesOrSaysWhyNotAndTagsCanBeOutdated() {
    let release = CatalogRelease(
        id: 1, title: "Stockholm", formats: [.init(name: "Vinyl", descriptions: ["LP", "Album"])],
        released: "1999-03-00",
        tracks: stockholmTitles.enumerated().map {
            CatalogTrack(kind: .track, position: "\($0.offset + 1)", title: $0.element)
        })
    #expect(releaseFit(album(stockholmTitles), release) == .fits)
    #expect(releaseFit(album(["Östermalm", "Gamla Stan"]), release) == .otherCount)
    #expect(releaseFit(album(["A", "B", "C"]), release) == .otherTitles)
    #expect(
        !tagsOutdate(album(stockholmTitles, date: "1999-03-00", media: "Vinyl (LP,Album)"), release)
    )
    // A date or descriptions Discogs has filled in since are a change too.
    #expect(tagsOutdate(album(stockholmTitles, date: "1999"), release))
    #expect(tagsOutdate(album(stockholmTitles, media: "Vinyl (LP)"), release))
    #expect(tagsOutdate(album(stockholmTitles, date: "2001"), release))
    #expect(tagsOutdate(album(stockholmTitles, media: "CD (Album)"), release))
}

@Test func aTwinIsTheSameReleaseInEveryTagTheMatcherCompares() {
    let base = CatalogRelease(
        id: 1, title: "Stockholm", labels: [.init(name: "Svek", catalogNumber: "SK 032")],
        formats: [.init(name: "Vinyl", descriptions: ["12\""])], country: "Sweden",
        released: "1999", barcodes: ["7 18755 61492 1"],
        tracks: [CatalogTrack(kind: .track, position: "A", title: "Östermalm")])
    var twin = base
    twin.id = 2
    twin.labels.append(.init(name: "Distributor", catalogNumber: "D 1"))
    twin.barcodes = ["718755614921", "123"]
    twin.tracks[0].position = "1"
    #expect(base.isTwin(of: twin))
    for change in [
        { (r: inout CatalogRelease) in r.country = "Germany" },
        { $0.released = "2000" }, { $0.formats[0].descriptions = ["LP"] },
        { $0.labels[0].catalogNumber = "SK 033" }, { $0.barcodes = ["1"] },
        { $0.tracks[0].title = "Other" },
    ] {
        var other = base
        change(&other)
        #expect(!base.isTwin(of: other))
    }
}

@Test func theTagsMediaThenTheirDateSettleReleasesOfOneNumber() throws {
    let releases =
        release(
            10, master: 100, main: true, descriptions: ["Album"], released: "1999",
            tracks: stockholm)
        + release(
            11, master: 100, format: "Vinyl", descriptions: ["LP", "Album"], released: "2001",
            tracks: stockholm)
        + release(
            12, master: 100, format: "Vinyl", descriptions: ["LP", "Album"], released: "2003",
            tracks: stockholm)
    let byMedia = try match(
        album(stockholmTitles, catalogNumber: "SK 032", media: "Vinyl (LP,Album)"),
        masters: master(100, main: 10), releases: releases)
    #expect(byMedia.tier == .likely)
    #expect(byMedia.releaseID == 11)
    let byDate = try match(
        album(stockholmTitles, catalogNumber: "SK 032", date: "2003", media: "Vinyl (LP,Album)"),
        masters: master(100, main: 10), releases: releases)
    #expect(byDate.tier == .exact)
    #expect(byDate.releaseID == 12)
}

@Test func aReleaseWhoseLengthsDisagreeStillTiesWithItsTwin() throws {
    // Discogs's lengths are typed in by hand: the release with wrong ones may be the one.
    let releases =
        release(10, master: 100, tracks: stockholm)
        + release(
            11, master: 100,
            tracks: ["Östermalm", "Gamla Stan", "Kungsholmen"].enumerated().map {
                track("\($0.offset + 1)", $0.element)
            })
    let result = try match(
        album(stockholmTitles, seconds: [285, 370, 420]), masters: master(100, main: 10),
        releases: releases)
    #expect(result.tier == .likely)
    #expect(result.candidates.map(\.releaseID) == [11])
}

@Test func releasesThatFitEquallyAreSettledByTheBarcodeInTheTags() throws {
    let releases =
        release(10, master: 100, main: true, tracks: stockholm)
        + release(11, master: 100, barcode: "7 18755 61492 1", tracks: stockholm)
    let result = try match(
        album(stockholmTitles, barcode: "718755614921"), masters: master(100, main: 10),
        releases: releases)
    #expect(result.tier == .exact)
    #expect(result.releaseID == 11)
}

@Test func withoutANumberInTheTagsACDOrFileBeatsVinylThenTheMainReleaseWins() throws {
    let vinylMain =
        release(10, master: 100, main: true, format: "Vinyl", tracks: stockholm)
        + release(11, master: 100, format: "File", tracks: stockholm)
    let digital = try match(
        album(stockholmTitles), masters: master(100, main: 10), releases: vinylMain)
    #expect(digital.tier == .exact)
    #expect(digital.releaseID == 11)

    let twoCDs =
        release(10, master: 100, tracks: stockholm)
        + release(11, master: 100, main: true, tracks: stockholm)
    let main = try match(album(stockholmTitles), masters: master(100, main: 11), releases: twoCDs)
    #expect(main.tier == .exact)
    #expect(main.releaseID == 11)
}

@Test func withoutANumberInTheTagsAStandardEditionOfTheSamePressingBeatsALimitedOne()
    throws
{
    let limitedMain =
        release(
            10, master: 100, main: true, descriptions: ["Album", "Limited Edition"],
            tracks: stockholm)
        + release(11, master: 100, descriptions: ["Album", "Promo"], tracks: stockholm)
        + release(12, master: 100, descriptions: ["Album", "Reissue"], tracks: stockholm)
    let standard = try match(
        album(stockholmTitles), masters: master(100, main: 10), releases: limitedMain)
    #expect(standard.tier == .exact)
    #expect(standard.releaseID == 12)

    let onlyLimited =
        release(10, master: 100, descriptions: ["Numbered"], tracks: stockholm)
        + release(11, master: 100, main: true, descriptions: ["Limited Edition"], tracks: stockholm)
    let main = try match(
        album(stockholmTitles), masters: master(100, main: 11), releases: onlyLimited)
    #expect(main.tier == .exact)
    #expect(main.releaseID == 11)

    let numbered =
        release(
            10, master: 100, catno: "SK 032L", descriptions: ["Limited Edition"],
            tracks: stockholm)
        + release(11, master: 100, catno: "SK 033", tracks: stockholm)
    let byNumber = try match(
        album(stockholmTitles, catalogNumber: "SK 032L"), masters: master(100, main: 11),
        releases: numbered)
    #expect(byNumber.releaseID == 10)

    let limitedOriginal = release(
        10, master: 100, main: true, catno: "SK 032", format: "CDr",
        descriptions: ["Limited Edition", "Numbered"], released: "2015-05-30", tracks: stockholm)
    let sameDay = try match(
        album(stockholmTitles), masters: master(100, main: 10),
        releases: limitedOriginal
            + release(
                11, master: 100, catno: "SK 032D", format: "CDr", released: "2015-05-30",
                tracks: stockholm))
    #expect(sameDay.tier == .exact)
    #expect(sameDay.releaseID == 11)
    let laterDownload = try match(
        album(stockholmTitles), masters: master(100, main: 10),
        releases: limitedOriginal
            + release(
                11, master: 100, catno: "none", format: "File", descriptions: ["FLAC"],
                released: "2018-10-08", tracks: stockholm))
    #expect(laterDownload.tier == .exact)
    #expect(laterDownload.releaseID == 10)
}

/// Feels, as the 20261101 dump has it: the main release is a repress, the first pressing shares
/// its countries with most of the others, and a promo and a Russian CD tie with both.
@Test func amongReleasesStillTiedTheMajorityCountrysFirstPressingIsChosenButStaysLikely()
    throws
{
    let feels =
        release(
            10, master: 100, main: true, descriptions: ["Album", "Repress"], country: "UK &amp; US",
            tracks: stockholm)
        + release(11, master: 100, descriptions: ["Album"], country: "Russia", tracks: stockholm)
        + release(
            12, master: 100, catno: "SK 032P", descriptions: ["Album", "Promo"],
            country: "UK &amp; US", tracks: stockholm)
        + release(
            13, master: 100, descriptions: ["Album"], country: "UK &amp; US", tracks: stockholm)
        + release(
            14, master: 100, descriptions: ["Album", "Reissue"], country: "UK", tracks: stockholm)
    let preferred = try match(
        album(stockholmTitles), masters: master(100, main: 10), releases: feels)
    #expect(preferred.tier == .likely)
    #expect(preferred.releaseID == 13)
    #expect(preferred.reasons.contains(.tiedAfterTieBreak))

    // A year alone in `DATE` fits the first pressing's full date as well as the promo's year.
    let dated =
        release(
            10, master: 100, main: true, descriptions: ["Album", "Repress"], released: "2005",
            country: "UK &amp; US", tracks: stockholm)
        + release(
            12, master: 100, catno: "SK 032P", descriptions: ["Album", "Promo"], released: "2005",
            country: "UK &amp; US", tracks: stockholm)
        + release(
            13, master: 100, descriptions: ["Album"], released: "2005-10-17",
            country: "UK &amp; US", tracks: stockholm)
    let byYear = try match(
        album(stockholmTitles, date: "2005"), masters: master(100, main: 10), releases: dated)
    #expect(byYear.releaseID == 13)

    let mainFirst =
        release(10, master: 100, main: true, country: "US", tracks: stockholm)
        + release(11, master: 100, descriptions: ["Reissue"], country: "US", tracks: stockholm)
    let agreed = try match(
        album(stockholmTitles), masters: master(100, main: 10), releases: mainFirst)
    #expect(agreed.tier == .exact)
    #expect(agreed.releaseID == 10)
}

@Test func releasesStillTiedAfterTheTieBreakMakeTheAlbumLikely() throws {
    let releases =
        release(10, master: 100, tracks: stockholm) + release(11, master: 100, tracks: stockholm)
        + release(12, master: 100, main: true, format: "Vinyl", tracks: stockholm)
    let result = try match(
        album(stockholmTitles), masters: master(100, main: 12), releases: releases)
    #expect(result.tier == .likely)
    #expect(result.releaseID == 10)
    #expect(result.candidates.map(\.releaseID) == [11, 12])
    #expect(result.reasons == [.tiedAfterTieBreak, .foundByTitleOnly])
}

/// A Likely or Incomplete album says why it isn't Exact, from the chosen release's score and
/// how it was found; Exact and Matched albums say nothing (ADR 0136).
@Test func anAlbumThatIsntExactSaysWhy() throws {
    let releases = release(10, tracks: stockholm)
    let bonus = try match(
        album(
            ["Östermalm", "Bonus Beat", "Other Bonus", "Gamla Stan", "Kungsholmen"],
            seconds: [285, 100, 100, 370, 300]),
        releases: releases)
    #expect(bonus.tier == .incomplete)
    #expect(
        bonus.reasons == [
            .countDiffers(files: 5, tracks: 3), .filesWithoutTrack(2), .foundByTitleOnly,
        ])

    let hidden = try match(
        album(stockholmTitles),
        releases: release(10, tracks: stockholm + [track("4", "Untitled Hidden Track", "1:00")]))
    #expect(
        hidden.reasons == [
            .countDiffers(files: 3, tracks: 4), .tracksWithoutFile(1), .foundByTitleOnly,
        ])

    let lengths = try match(
        album(stockholmTitles, seconds: [200, 200, 300], barcode: "123"),
        releases: release(10, barcode: "123", tracks: stockholm))
    #expect(lengths.tier == .likely)
    #expect(
        lengths.reasons == [.durationsDiffer(2, overSeconds: 8, orFraction: 0.05)],
        "found by its barcode, worded from the thresholds the matcher used")

    let titles = try match(
        album(["Östermalm", "Gamla Stan", "Something Else Entirely"]), releases: releases)
    #expect(titles.tier == .likely)
    #expect(titles.reasons == [.titlesDiffer(1), .foundByTitleOnly])

    let mixed = try match(
        album(stockholmTitles, title: "Unfindable", releaseIDs: ["10", nil, "10"]),
        releases: releases)
    #expect(mixed.tier == .incomplete)
    #expect(mixed.reasons == [.releaseIDsDiffer], "found by the id its tracks carry")

    #expect(try match(album(stockholmTitles), releases: releases).reasons.isEmpty)
    let matched = try match(
        album(stockholmTitles, releaseIDs: ["10", "10", "10"]), releases: releases)
    #expect(matched.tier == .matched)
    #expect(matched.reasons.isEmpty)
}

@Test func aMultiDiscSetWithHeadingsIsExact() throws {
    let tracks = [
        heading("Disc One"), track("1-1", "Östermalm", "4:45"), track("1-2", "Gamla Stan", "6:10"),
        heading("Disc Two"), track("2-1", "Kungsholmen", "5:00"),
    ]
    let result = try match(album(stockholmTitles), releases: release(10, tracks: tracks))
    #expect(result.tier == .exact)
    #expect(result.tracks.map(\.position) == ["1-1", "1-2", "2-1"])
}

@Test func vinylPositionsAreExact() throws {
    let tracks = [
        heading("Side A"), track("A1", "Östermalm", "4:45"), track("A2", "Gamla Stan", "6:10"),
        track("B", "Kungsholmen", "5:00"),
    ]
    let result = try match(
        album(stockholmTitles), releases: release(10, format: "Vinyl", tracks: tracks))
    #expect(result.tier == .exact)
}

@Test func anIndexTrackIsItsPartsOrOneFile() throws {
    let tracks = [
        track("1", "Östermalm", "4:45"),
        index("Suite", [track("2a", "Gamla Stan", "6:10"), track("2b", "Kungsholmen", "5:00")]),
    ]
    let parts = try match(album(stockholmTitles), releases: release(10, tracks: tracks))
    #expect(parts.tier == .exact)
    #expect(parts.tracks.map(\.title) == stockholmTitles)

    let whole = try match(
        album(["Östermalm", "Suite"], seconds: [285, 670]), releases: release(10, tracks: tracks))
    #expect(whole.tier == .exact)
    #expect(whole.tracks.map(\.title) == ["Östermalm", "Suite"])
}

@Test func aTracklistWithNoPositionsHasNoHeadings() throws {
    let tracks = ["Östermalm", "Gamla Stan", "Kungsholmen"].map { heading($0) }
    let result = try match(album(stockholmTitles), releases: release(10, tracks: tracks))
    #expect(result.tier == .exact)
}

@Test func anArtistWithADiscogsSuffixOrAnANVIsFoundByEitherName() throws {
    // Discogs's "Soleil (2)", tagged as "Soleil".
    let suffixed = try match(
        album(stockholmTitles, artist: "Soleil"),
        releases: release(10, artist: "Soleil (2)", tracks: stockholm))
    #expect(suffixed.tier == .exact)
    // A credit printed with an ANV is found by the canonical name, which the owner's tags use
    // (ADR 0128), and by the ANV with no catalog number in the tags.
    let canonical = try match(
        album(stockholmTitles, artist: "Jesper Dahlbäck"),
        releases: release(10, artist: "Jesper Dahlbäck", anv: "Dahlbäck", tracks: stockholm))
    #expect(canonical.tier == .exact)
    let variation = try match(
        album(stockholmTitles, artist: "Dahlbäck"),
        releases: release(10, artist: "Jesper Dahlbäck", anv: "Dahlbäck", tracks: stockholm))
    #expect(variation.tier == .exact)
    #expect(variation.release?.id == 10)
    // A release of a master that prints the ANV finds the master, and so its releases.
    let ofMaster = try match(
        album(stockholmTitles, artist: "Dahlbäck"),
        masters: master(5, main: 11, artist: "Jesper Dahlbäck"),
        releases: release(
            10, artist: "Jesper Dahlbäck", anv: "Dahlbäck", master: 5, catno: "SK 031",
            tracks: stockholm)
            + release(11, artist: "Jesper Dahlbäck", master: 5, main: true, tracks: stockholm))
    #expect(ofMaster.tier != .noCandidate)
    #expect(Set([ofMaster.releaseID] + ofMaster.candidates.map(\.releaseID)) == [10, 11])
}

@Test func titlesAndArtistsAreAlsoTriedTheOtherWaysTheyAreTagged() throws {
    let releases = release(10, tracks: stockholm)
    for (artist, title) in [
        ("Persuader", "[SK 032] Stockholm"), ("Persuader", "Stockholm - 2011 Remaster"),
        ("Persuader feat. Soleil", "Stockholm"), ("Persuader & Soleil", "Stockholm"),
    ] {
        let result = try match(
            album(stockholmTitles, artist: artist, title: title), releases: releases)
        #expect(result.tier == .exact, "\(artist), \(title)")
    }
    let compilation = try match(
        album(stockholmTitles, artist: nil),
        releases: release(10, artist: "Various", tracks: stockholm))
    #expect(compilation.tier == .exact)
    let tagged = try match(
        album(stockholmTitles, artist: "Various Artists"),
        releases: release(10, artist: "Various", tracks: stockholm))
    #expect(tagged.tier == .exact)
}

@Test func progressIsReportedAboutTwoHundredTimes() {
    #expect((1...3).allSatisfy { isReported($0, of: 3) }, "every step of a few")
    let reported = (1...5_000).filter { isReported($0, of: 5_000) }
    #expect(reported.count == 200)
    #expect(reported.last == 5_000)
    let odd = (1...1_001).filter { isReported($0, of: 1_001) }
    #expect(odd.last == 1_001, "the last, off the stride")
}

@Test func matchingReportsProgressAndStopsWhenCancelled() async throws {
    let folder = try DumpFolder()
    try folder.write("20261101", releases: release(10, tracks: stockholm))
    try folder.importCatalog()
    let albums = (0..<3).map { _ in album(stockholmTitles) }
    let heard = Heard()
    let matches = try await matchAlbums(
        albums, catalogAt: folder.catalog, choosing: [:], skippingVideo: false
    ) {
        heard.add($0)
    }
    #expect(matches.map(\.tier) == [.exact, .exact, .exact])
    #expect(heard.all.map(\.albumsDone) == [1, 2, 3])
    #expect(heard.all.allSatisfy { $0.albumCount == 3 })

    let task = Task {
        withUnsafeCurrentTask { $0?.cancel() }
        return try await matchAlbums(
            albums, catalogAt: folder.catalog, choosing: [:], skippingVideo: false
        ) { _ in }
    }
    await #expect(throws: CancellationError.self) { try await task.value }
}

@Test func matchingWithoutACatalogSaysSo() async throws {
    let folder = try DumpFolder()
    await #expect(throws: CatalogError.missing(folder.catalog.path)) {
        try await matchAlbums(
            [album(stockholmTitles)], catalogAt: folder.catalog, choosing: [:], skippingVideo: false
        ) {
            _ in
        }
    }
}

@Test func aChosenReleaseIsTheMatchTieredByItsOwnScore() throws {
    let folder = try DumpFolder()
    try folder.write(
        "20261101",
        releases: release(10, tracks: stockholm)
            + release(
                11, title: "Elsewhere", catno: "X 1",
                tracks: [track("1", "Östermalm"), track("2", "Gamla Stan"), track("3", "Other")])
            + release(12, title: "Unrelated", catno: "Y 1", tracks: [track("1", "Nothing")]))
    let matcher = AlbumMatcher(try folder.importedCatalog(), skippingVideo: false)
    #expect(try matcher.match(album(stockholmTitles)).releaseID == 10)
    let likely = try matcher.match(album(stockholmTitles), choosing: 11)
    #expect(likely.releaseID == 11)
    #expect(likely.tier == .likely)
    #expect(likely.candidates.map(\.releaseID) == [10])
    // Chosen though no key finds it: another title and catalog number.
    let unrelated = try matcher.match(album(stockholmTitles), choosing: 12)
    #expect(unrelated.releaseID == 12)
    #expect(unrelated.tier == .incomplete)
    // A choice the catalog doesn't have leaves the matcher's own.
    #expect(try matcher.match(album(stockholmTitles), choosing: 99).releaseID == 10)
}

@Test func skippingVideoLeavesOutReleasesThatAreOnlyVideo() throws {
    let folder = try DumpFolder()
    try folder.write(
        "20261101",
        releases: release(10, catno: "SK 1", format: "DVD", tracks: stockholm)
            + release(11, catno: "SK 2", format: "Blu-ray", tracks: stockholm)
            + release(12, catno: "SK 3", format: "CD", secondFormat: "DVD", tracks: stockholm)
            + release(13, catno: "SK 4", format: "VHS", tracks: stockholm))
    let catalog = try folder.importedCatalog()
    let skipping = AlbumMatcher(catalog, skippingVideo: true)
    let found = try skipping.match(album(stockholmTitles))
    // A CD with a DVD beside it is still a candidate, the only one, so it's Exact.
    #expect(found.releaseID == 12)
    #expect(found.tier == .exact)
    #expect(found.candidates.isEmpty)
    let all = try AlbumMatcher(catalog, skippingVideo: false).match(album(stockholmTitles))
    #expect(Set([all.releaseID] + all.candidates.map(\.releaseID)) == [10, 11, 12, 13])
    // A release the tracks are tagged with, or one the user chose, is kept.
    let tagged = try skipping.match(album(stockholmTitles, releaseIDs: ["10", "10", "10"]))
    #expect(tagged.tier == .matched)
    #expect(tagged.releaseID == 10)
    #expect(try skipping.match(album(stockholmTitles), choosing: 11).releaseID == 11)
}

@Test func theTracklistsSideBySideMarkEachRowAndADraggedRowSwaps() throws {
    var result = try match(
        album(["Östermalm", "Gamla Stan (Edit)", "Bonus"], seconds: [285, 370, 100]),
        releases: release(10, tracks: stockholm))
    let album = album(
        ["Östermalm", "Gamla Stan (Edit)", "Bonus"], seconds: [285, 370, 100])
    #expect(
        result.comparison(of: album).map(\.state) == [.matched, .matched, .different])
    result.assign(101, to: 2)
    let rows = result.comparison(of: album)
    #expect(rows.map(\.fileID) == [100, 102, 101])
    #expect(rows.map(\.state) == [.matched, .different, .different])
    result.assign(102, to: nil)
    let unmapped = result.comparison(of: album)
    #expect(unmapped.map(\.fileID) == [100, nil, 101, 102])
    #expect(unmapped.map(\.state) == [.matched, .missing, .different, .missing])
    #expect(unmapped[1].releaseTitle == "Gamla Stan")
    #expect(unmapped[3].fileTitle == "Bonus")
}

/// Files of the release's count with titles out of order are proposed on the tracks their
/// titles fit, close titles included; the tier keeps the in-order score (ADR 0155).
@Test func filesOutOfOrderArePairedWithTheTracksTheirTitlesFit() throws {
    let files = album(["Kungsholm", "Gamla Stan", "Östermalm"], seconds: [300, 370, 285])
    let result = try match(files, releases: release(10, tracks: stockholm))
    #expect(result.mapping == [100: 2, 101: 1, 102: 0])
    #expect(result.comparison(of: files).map(\.state) == [.matched, .matched, .matched])
    #expect(result.tier == .incomplete)
    #expect(result.reasons == [.outOfOrder(2), .foundByTitleOnly])
}

/// Files whose titles fit tracks equally stay in their places.
@Test func filesWithTheSameTitlesKeepTheirPlaces() throws {
    let result = try match(
        album(["Untitled", "Untitled", "Outro"], title: "Stockholm"),
        releases: release(
            10,
            tracks: [track("1", "Untitled"), track("2", "Untitled"), track("3", "Intro")]))
    #expect(result.mapping == [100: 0, 101: 1, 102: 2])
    #expect(result.reasons == [.titlesDiffer(1), .foundByTitleOnly])
}

@Test func aReleasesSummaryIsWhatTheWindowShows() async throws {
    let folder = try DumpFolder()
    try folder.write(
        "20261101",
        releases: release(
            10, artist: "Persuader (2)", secondCatno: "O 2", format: "Vinyl",
            descriptions: ["LP", "Album"], released: "2000-03-00", country: "Sweden",
            tracks: stockholm))
    try folder.importCatalog()
    let summaries = try await releaseSummaries([99, 10], catalogAt: folder.catalog)
    #expect(
        summaries == [
            ReleaseSummary(
                id: 10, artist: "Persuader", title: "Stockholm", label: "Svek & Other",
                catalogNumber: "SK 032", country: "Sweden", year: "2000",
                format: "Vinyl (LP,Album)", trackCount: 3)
        ])
}

/// View Release lists a release's rows as Discogs has them, an index track before its parts;
/// its track count is the tracks a file can be, as the matcher counts them (51.37).
@Test func aReleasesDetailListsItsRowsAndCountsItsTracksAsTheMatcherDoes() async throws {
    let folder = try DumpFolder()
    try folder.write(
        "20261101",
        releases: release(
            10,
            tracks: [
                heading("Side A"), track("A1", "Östermalm", "4:45"),
                index(
                    "Suite", [track("A2a", "Part One", "1:00"), track("A2b", "Part Two", "2:00")]),
            ]))
    try folder.importCatalog()
    let detail = try #require(try await releaseDetail(10, catalogAt: folder.catalog))
    #expect(detail.summary.trackCount == 3)
    #expect(detail.tracks.map(\.position) == ["", "A1", "", "A2a", "A2b"])
    #expect(detail.tracks.map(\.title) == ["Side A", "Östermalm", "Suite", "Part One", "Part Two"])
    #expect(detail.tracks.map(\.seconds) == [nil, 285, 180, 60, 120])
    #expect(try await releaseDetail(99, catalogAt: folder.catalog) == nil)
}

/// The progress a run reported, from its thread.
private final class Heard: @unchecked Sendable {
    private let lock = NSLock()
    private var reports: [AlbumMatchProgress] = []

    func add(_ report: AlbumMatchProgress) {
        lock.lock()
        reports.append(report)
        lock.unlock()
    }

    var all: [AlbumMatchProgress] {
        lock.lock()
        defer { lock.unlock() }
        return reports
    }
}

/// Each match's confidence reads the chosen release's score (ADR 0170): every title the same
/// is high even when found by title only, a title a little off lowers it a little, and
/// lengths, another count and a tie lower it more.
@Test func aMatchsConfidenceComesFromItsScore() throws {
    let byBarcode = try match(
        album(stockholmTitles, barcode: "123"),
        releases: release(10, barcode: "123", tracks: stockholm))
    #expect(byBarcode.tier == .exact)
    #expect(byBarcode.confidence == 100)

    let byTitle = try match(album(stockholmTitles), releases: release(10, tracks: stockholm))
    #expect(byTitle.confidence == 95, "found by title only")

    let tied = try match(
        album(stockholmTitles), masters: master(100, main: 12),
        releases: release(10, master: 100, tracks: stockholm)
            + release(11, master: 100, tracks: stockholm)
            + release(12, master: 100, main: true, format: "Vinyl", tracks: stockholm))
    #expect(tied.reasons == [.tiedAfterTieBreak, .foundByTitleOnly])
    #expect(tied.confidence == 90)

    // 0.82 alike, below `sameTitle`: two titles in full and one at its similarity.
    let oneOff = try match(
        album(["Östermalm", "Gamla Stan", "Kungshlmn"]), releases: release(10, tracks: stockholm))
    #expect(oneOff.reasons == [.titlesDiffer(1), .foundByTitleOnly])
    #expect(oneOff.confidence == 89)

    let lengths = try match(
        album(stockholmTitles, seconds: [200, 200, 300], barcode: "123"),
        releases: release(10, barcode: "123", tracks: stockholm))
    #expect(lengths.confidence == 80, "two of three lengths off")

    let bonus = try match(
        album(
            ["Östermalm", "Bonus Beat", "Other Bonus", "Gamla Stan", "Kungsholmen"],
            seconds: [285, 100, 100, 370, 300]),
        releases: release(10, tracks: stockholm))
    #expect(bonus.confidence == 45, "three of five files, another count, by title")

    let none = try match(
        album(["Nothing Here"], title: "Unfindable"), releases: release(10, tracks: stockholm))
    #expect(none.tier == .noCandidate)
    #expect(none.confidence == nil)
}

/// Two albums combined for tagging (ADR 0179), a disc set split in two, match the release of
/// their whole count over the one of the first disc's count, which the first's title finds.
@Test func albumsCombinedForTaggingMatchTheReleaseOfTheirWholeCount() throws {
    let second = ["Södermalm", "Djurgården", "Kungsholmen II"]
    let combined = album(
        stockholmTitles + second, seconds: [285, 370, 300, 240, 250, 260],
        title: "Stockholm (CD1)")
    let set =
        stockholm + [
            track("4", "Södermalm", "4:00"), track("5", "Djurgården", "4:10"),
            track("6", "Kungsholmen II", "4:20"),
        ]
    let result = try match(
        combined,
        releases: release(10, title: "Stockholm", tracks: stockholm)
            + release(11, title: "Stockholm", catno: "SK 033", tracks: set))
    #expect(result.releaseID == 11)
    #expect(result.tier == .exact)
    #expect(result.mapping.count == 6)
}

/// Releases still tied are other albums only when they're of more than one master and more than
/// one title, as a compilation of the same tracks is; such a tie is never Safe.
@Test func aTieIsAcrossAlbumsOnlyWithTwoMastersAndTwoTitles() throws {
    func tie(_ second: (master: Int?, title: String), firstMaster: Int? = 100) throws -> AlbumMatch
    {
        try match(
            album(stockholmTitles, label: "Svek", catalogNumber: "SK 032"),
            releases: release(10, master: firstMaster, tracks: stockholm)
                + release(11, title: second.title, master: second.master, tracks: stockholm))
    }
    let across = try tie((200, "Holm"))
    #expect(across.reasons == [.tiedAfterTieBreak])
    #expect(across.safety == nil)
    #expect(
        try tie((nil, "Holm"), firstMaster: nil).safety == nil,
        "a release with no master is its own")
    let oneMaster = try tie((100, "Holm"))
    #expect(oneMaster.reasons == [.tiedAfterTieBreak])
    #expect(oneMaster.safety == .safe)
    #expect(oneMaster.confidence == (across.confidence ?? 0) + 5)
    #expect(try tie((200, "Stockholm")).safety == .safe, "one title")
}

/// The artist's releases a master-less search scores: the master's other releases only when its
/// main release's titles pair with the album's, and at most `artistOnlyScored` in all.
@Test func anArtistOnlySearchScoresAMastersReleasesOnlyThroughItsMainAndStopsAtItsCap() throws {
    let unfound = album(stockholmTitles, title: "Untitled Rip 2004")
    let partly = [
        track("1", "Östermalm", "4:45"), track("2", "Nowhere", "1:00"),
        track("3", "Elsewhere", "1:00"),
    ]
    let unlike = [track("1", "Nothing")]
    func siblings(_ ids: ClosedRange<Int>, fitting: Int?) -> String {
        ids.map { release($0, master: 100, tracks: $0 == fitting ? stockholm : unlike) }.joined()
    }
    let main = master(100, main: 1)
    let gated = try match(
        unfound, masters: master(100, main: 1),
        releases: release(1, master: 100, main: true, tracks: unlike) + siblings(2...3, fitting: 3))
    #expect(gated.tier == .noCandidate, "a main release that doesn't pair hides the rest")
    let opened = try match(
        unfound, masters: main,
        releases: release(1, master: 100, main: true, tracks: partly) + siblings(2...3, fitting: 3))
    #expect(opened.releaseID == 3)
    #expect(opened.foundBy == .artist)

    // The main release and 599 others are 600 scored.
    let atCap = try match(
        unfound, masters: main,
        releases: release(1, master: 100, main: true, tracks: partly)
            + siblings(2...artistOnlyScored + 1, fitting: artistOnlyScored))
    #expect(atCap.releaseID == artistOnlyScored)
    let pastCap = try match(
        unfound, masters: main,
        releases: release(1, master: 100, main: true, tracks: partly)
            + siblings(2...artistOnlyScored + 1, fitting: artistOnlyScored + 1))
    #expect(pastCap.tier == .noCandidate)
    let masterless = try match(
        unfound, masters: main,
        releases: release(1, master: 100, main: true, tracks: partly)
            + siblings(2...artistOnlyScored, fitting: nil) + release(5_000, tracks: stockholm))
    #expect(masterless.tier == .noCandidate, "a release with no master after the cap")
}

/// An artist-only search reads each release once a run: the next album of the artist scores
/// it from the cache, so a release gone from the catalog since is still found.
@Test func anArtistOnlySearchReadsEachReleaseOnceARun() throws {
    let folder = try DumpFolder()
    try folder.write("20261101", releases: release(10, tracks: stockholm))
    let matcher = AlbumMatcher(try folder.importedCatalog(), skippingVideo: false)
    let unfound = album(stockholmTitles, title: "Untitled Rip 2004")
    #expect(try matcher.match(unfound).releaseID == 10)
    try Database(at: folder.catalog).execute("DELETE FROM releases WHERE id = 10")
    #expect(try matcher.match(unfound).releaseID == 10)
    #expect(
        try AlbumMatcher(Catalog(at: folder.catalog), skippingVideo: false).match(unfound).tier
            == .noCandidate)
}

/// Choosing a release again keeps how the match found it; choosing another takes how the search
/// found that one. The tier is Matched only for the release the tracks carry.
@Test func choosingAReleaseKeepsHowItWasFoundAndIsMatchedOnlyForTheTaggedRelease() throws {
    let folder = try DumpFolder()
    try folder.write(
        "20261101",
        releases: release(10, catno: "XX 1", tracks: stockholm)
            + release(11, title: "Holm", catno: "SK 032", tracks: stockholm))
    let catalog = try folder.importedCatalog()
    let matcher = AlbumMatcher(catalog, skippingVideo: false)
    let tagged = album(stockholmTitles, label: "Svek", catalogNumber: "SK 032")
    let previous = try matcher.match(tagged)
    #expect(previous.releaseID == 11)
    #expect(previous.foundBy == .labelAndCatalogNumber)
    #expect(previous.candidates.map(\.foundBy) == [.title])
    let ten = try #require(try catalog.release(id: 10))
    let eleven = try #require(try catalog.release(id: 11))
    let other = AlbumMatcher.choosing(ten, origin: .catalog, for: tagged, after: previous)
    #expect(other.foundBy == .title)
    let again = AlbumMatcher.choosing(eleven, origin: .catalog, for: tagged, after: previous)
    #expect(again.foundBy == .labelAndCatalogNumber)

    let carrying = album(stockholmTitles, releaseIDs: ["10", "10", "10"])
    let matched = try matcher.match(carrying)
    #expect(
        AlbumMatcher.choosing(ten, origin: .catalog, for: carrying, after: matched).tier == .matched
    )
    #expect(
        AlbumMatcher.choosing(eleven, origin: .catalog, for: carrying, after: matched).tier
            == .exact)
}

/// Among releases none of which fits the tracklist, those ranked as high as the best, by the
/// tie's margin, are tied; one ranked lower isn't.
@Test func releasesThatDontFitTieOnlyWhenRankedTheSame() throws {
    let titles = ["Östermalm", "Gamla Stan", "Something Else Entirely"]
    let lengthOff = [
        track("1", "Östermalm", "2:00"), track("2", "Gamla Stan", "6:10"),
        track("3", "Kungsholmen", "5:00"),
    ]
    let lower = try match(
        album(titles),
        releases: release(10, tracks: stockholm) + release(11, catno: "A 1", tracks: lengthOff))
    #expect(lower.releaseID == 10)
    #expect(!lower.reasons.contains(.tiedAfterTieBreak))
    let same = try match(
        album(titles),
        releases: release(10, tracks: stockholm) + release(11, catno: "A 1", tracks: stockholm))
    #expect(same.releaseID == 10)
    #expect(same.reasons.contains(.tiedAfterTieBreak))
}

/// Both asks the API about a Matched album only when the catalog lacks the release its tracks
/// carry.
@Test func aMatchedAlbumWhoseReleaseIsInTheCatalogNeedsNoAPI() throws {
    let matched = try match(
        album(stockholmTitles, releaseIDs: ["10", "10", "10"]),
        releases: release(10, tracks: stockholm))
    #expect(matched.tier == .matched)
    #expect(!needsAPI(matched, choosing: nil))
    let missing = try match(
        album(stockholmTitles, releaseIDs: ["99", "99", "99"]),
        releases: release(10, tracks: stockholm))
    #expect(missing.tier == .matched)
    #expect(needsAPI(missing, choosing: nil))
}

/// The other candidates are listed best first, and those that score the same in the order found.
@Test func otherCandidatesAreBestFirstAndEqualOnesInTheOrderFound() throws {
    let one = [
        track("1", "Östermalm", "4:45"), track("2", "Foo", "6:10"), track("3", "Bar", "5:00"),
    ]
    let two = [
        track("1", "Östermalm", "4:45"), track("2", "Gamla Stan", "6:10"),
        track("3", "Bar", "5:00"),
    ]
    let result = try match(
        album(stockholmTitles),
        releases: release(10, tracks: stockholm) + release(11, catno: "A 1", tracks: one)
            + release(12, catno: "A 2", tracks: two) + release(13, catno: "A 3", tracks: one))
    #expect(result.releaseID == 10)
    #expect(result.candidates.map(\.releaseID) == [12, 11, 13])
}

@Test func matchingStopsBetweenAlbumsWhenCancelled() async throws {
    let folder = try DumpFolder()
    try folder.write("20261101", releases: release(10, tracks: stockholm))
    try folder.importCatalog()
    let heard = Heard()
    await #expect(throws: CancellationError.self) {
        try await matchAlbums(
            (0..<3).map { _ in album(stockholmTitles) }, catalogAt: folder.catalog, choosing: [:],
            skippingVideo: false
        ) {
            heard.add($0)
            // Progress is heard on the run's own task.
            withUnsafeCurrentTask { $0?.cancel() }
        }
    }
    #expect(heard.all.map(\.albumsDone) == [1])
}

/// With the API alone, each album done is heard, and a cancel stops the run before the next.
@Test func anAPIRunReportsEachAlbumAndStopsBetweenAlbumsWhenCancelled() async throws {
    let folder = try DumpFolder()
    let albums = (0..<3).map { _ in album(stockholmTitles, barcode: "7 350001 000123") }
    let heard = Heard()
    let matches = try await matchAlbums(
        albums, catalogAt: folder.catalog, source: .api, api: FakeDiscogs().api(), choosing: [:],
        skippingVideo: false
    ) { heard.add($0) }
    #expect(matches.count == 3)
    #expect(heard.all.filter { $0.waitingSeconds == nil }.map(\.albumsDone) == [1, 2, 3])

    let cancelled = Heard()
    await #expect(throws: CancellationError.self) {
        try await matchAlbums(
            albums, catalogAt: folder.catalog, source: .api, api: FakeDiscogs().api(),
            choosing: [:], skippingVideo: false
        ) {
            cancelled.add($0)
            withUnsafeCurrentTask { $0?.cancel() }
        }
    }
    #expect(cancelled.all.filter { $0.waitingSeconds == nil }.map(\.albumsDone) == [1])
}

/// A run the API stops gives the waits back to whoever heard them before it.
@Test func aRunTheAPIStopsGivesTheWaitsBack() async throws {
    let folder = try DumpFolder()
    let fake = FakeDiscogs()
    let api = fake.api()
    let outer = Recorded<Int?>()
    await api.setWaiting { outer.add($0) }
    fake.queue("/database/search", .failure(.offline))
    await #expect(throws: APIStoppedMatching.self) {
        try await matchAlbums(
            [album(stockholmTitles, barcode: "7 350001 000123")], catalogAt: folder.catalog,
            source: .api, api: api, choosing: [:], skippingVideo: false
        ) { _ in }
    }
    fake.queue("/releases/1002", status: 429, headers: ["Retry-After": "40"])
    _ = try await api.release(id: 1002)
    #expect(outer.all == [40, nil])
}

/// Title similarities through rows kept between titles and remembered per folded title
/// (ADR 0234) are those the old computation gave, a new pair of rows for each title: titles
/// long then short then long again, cased and spelled alike, empty, and holding each other.
@Test func titleSimilaritiesMatchTheOldComputation() {
    let album: [String?] = [
        "Intro", "Stockholm", nil, "", "A Very Long Title That Goes On (Remastered)", "Björk",
        "Track 1", "Untitled", "The Persuader", "Ⅻ", "Sigur Rós",
    ]
    let releases = [
        "Intro", "intro", "INTRO", "Stockholm (Live)", "Stokholm", "", "A", "A Very Long Title",
        "A Very Long Title That Goes On And On And On And On", "Bjork", "Track 01", "Track 1",
        "Untitled", "Persuader", "XII", "Sigur Ros", "Stockholm", "Intro", "x",
    ]
    let titles = TitleSimilarity(album)
    for release in releases {
        let expected = album.map { oldSimilarity($0 ?? "", release) }
        #expect(titles.similarities(to: release) == expected, "\(release)")
    }
}

/// `TitleSimilarity`'s score before ADR 0234.
private func oldSimilarity(_ albumTitle: String, _ releaseTitle: String) -> Double {
    let a = Array(CatalogKey.matchKey(albumTitle, title: true).unicodeScalars)
    let b = Array(CatalogKey.matchKey(releaseTitle, title: true).unicodeScalars)
    guard !a.isEmpty, !b.isEmpty else { return 0 }
    if a == b { return 1 }
    let (shorter, longer) = a.count <= b.count ? (a, b) : (b, a)
    var previous = Array(0...b.count)
    var current = previous
    for i in 1...a.count {
        current[0] = i
        for j in 1...b.count {
            current[j] = min(
                previous[j] + 1, current[j - 1] + 1,
                previous[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
        }
        swap(&previous, &current)
    }
    let ratio = 1 - Double(previous[b.count]) / Double(longer.count)
    let contained =
        shorter.count >= MatchThreshold.containedLetters
        && (0...(longer.count - shorter.count)).contains {
            longer[$0..<($0 + shorter.count)].elementsEqual(shorter)
        }
    return contained ? max(ratio, MatchThreshold.containedTitle) : ratio
}
