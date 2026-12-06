import Foundation
import Settings
import Testing

@testable import Library
@testable import Metadata
@testable import Recommender

/// Tracks of releases 9, 10 and 1234, one with text that isn't a release id, and one with none.
private func ratedLibrary() throws -> (LibraryIndex, [String: Int64]) {
    let root = "/Volumes/music/library"
    let tracks: [(name: String, release: String?)] = [
        ("a", "1234"), ("b", "9"), ("c", "10"), ("d", "10"), ("e", "12x"), ("f", nil),
    ]
    let files = tracks.map { name, release in
        Crafted(
            path: "\(root)/\(name).mp3", title: name, album: "Album \(release ?? "none")",
            custom: release.map { [DiscogsKey.releaseID: $0] } ?? [:]
        ).scanned
    }
    let index = try craftedIndex(files)
    let ids = try index.trackIDs(atPaths: files.map(\.path)).map { try #require($0) }
    return (index, Dictionary(uniqueKeysWithValues: zip(tracks.map(\.name), ids)))
}

private func fetched(_ release: Int, _ average: Double, votes: Int) -> CommunityValues {
    CommunityValues(
        releaseID: release, status: .fetched, checkedAt: 1_794_060_000,
        values: CommunityValues.Values(
            ratingAverage: average, ratingCount: votes, have: 1, want: 1, numForSale: nil,
            lowestPrice: nil))
}

@Test func theReleaseIdsAreTheTracksNumbersOnce() throws {
    let (index, _) = try ratedLibrary()
    #expect(try index.discogsReleaseIDs() == [9, 10, 1234])
}

@Test func eachTrackReadsItsReleasesRatingAndSortsByIt() throws {
    let (index, ids) = try ratedLibrary()
    try index.replaceCommunityRatings([
        fetched(9, 3.5, votes: 2), fetched(10, 4.25, votes: 87),
        // Nobody voted: an average of 0 isn't a rating.
        fetched(1234, 0, votes: 0),
    ])
    let rows = try index.rows(ids: ids.values.sorted())
    let byName = Dictionary(uniqueKeysWithValues: rows.map { ($0.title, $0.communityRating) })
    #expect(byName["c"] == CommunityRating(average: 4.25, votes: 87))
    #expect(byName["d"] == CommunityRating(average: 4.25, votes: 87))
    #expect(byName["b"] == CommunityRating(average: 3.5, votes: 2))
    #expect(byName["a"] == .some(nil))
    #expect(byName["f"] == .some(nil))
    let order = try index.trackIDs(TrackFilter(), sortedBy: .communityRating, ascending: false)
    let names = Dictionary(uniqueKeysWithValues: ids.map { ($1, $0) })
    // As numbers, highest first; SQLite puts the unrated last descending.
    #expect(order.prefix(3).compactMap { names[$0] } == ["c", "d", "b"])
}

@Test func aFetchReplacesEveryRatingBefore() throws {
    let (index, ids) = try ratedLibrary()
    try index.replaceCommunityRatings([fetched(9, 3.5, votes: 2), fetched(10, 4, votes: 1)])
    try index.replaceCommunityRatings([
        fetched(10, 4.5, votes: 3),
        CommunityValues(releaseID: 9, status: .gone, checkedAt: 1, values: nil),
    ])
    let rows = try index.rows(ids: [try #require(ids["b"]), try #require(ids["c"])])
    #expect(rows.map(\.communityRating) == [nil, CommunityRating(average: 4.5, votes: 3)])
}

@Test func aReleaseWithAMasterReadsTheMastersRating() throws {
    let (index, ids) = try ratedLibrary()
    var listed = fetched(9, 4.45, votes: 86)
    listed.master = CommunityValues.Master(
        masterID: 723, ratingAverage: 4.46, ratingCount: 1156, versionsRated: 11,
        versionsChosen: 11)
    // The service has no vote for the master or the release: no rating, not the release's.
    var unrated = fetched(10, 4, votes: 1)
    unrated.master = CommunityValues.Master(
        masterID: 724, ratingAverage: nil, ratingCount: nil, versionsRated: 0,
        versionsChosen: nil)
    try index.replaceCommunityRatings([listed, unrated, fetched(1234, 3.5, votes: 2)])
    let names = ["b", "c", "a"]
    let rows = try index.rows(ids: try names.map { try #require(ids[$0]) })
    let byName = Dictionary(uniqueKeysWithValues: rows.map { ($0.title, $0.communityRating) })
    #expect(byName["b"] == CommunityRating(average: 4.46, votes: 1156))
    #expect(byName["c"] == .some(nil))
    #expect(byName["a"] == CommunityRating(average: 3.5, votes: 2))
}
