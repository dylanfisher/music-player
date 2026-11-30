import Recommender

/// The Discogs community rating of a track's release, as music-recommender's community sync
/// last answered it (ADR 0227): the average of the votes, and how many there were.
public struct CommunityRating: Equatable, Sendable {
    public var average: Double
    public var votes: Int
}

/// The Community Rating column's values, one row a release, which the track query joins.
extension LibraryIndex {
    /// Each Discogs release id the library's tracks carry, once, in ascending order. Text that
    /// isn't a number above 0 is no release.
    func discogsReleaseIDs() throws -> [Int] {
        Set(
            try statement(
                "SELECT DISTINCT discogs_release_id FROM tracks WHERE discogs_release_id NOT NULL"
            ).map { Int(try $0.text(0)) }.compactMap { $0 }.filter { $0 > 0 }
        ).sorted()
    }

    /// Keeps the ratings in `rows` in place of every one before, so a release the service has
    /// no values for any more, or the library no longer holds, loses its rating. A release
    /// nobody voted on has an average of 0, which isn't a rating, so it keeps none.
    func replaceCommunityRatings(_ rows: [CommunityValues]) throws {
        try database.transaction {
            try database.execute("DELETE FROM \(communityRatingsTable)")
            let insert = try statement(
                "INSERT OR REPLACE INTO \(communityRatingsTable)"
                    + " (release_id, rating_average, rating_count) VALUES (?, ?, ?)")
            for row in rows {
                guard let values = row.values, values.ratingCount > 0 else { continue }
                try insert.run(row.releaseID, values.ratingAverage, values.ratingCount)
            }
        }
    }
}
