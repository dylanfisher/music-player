import Recommender

/// The Discogs community rating of a track's release's master, as music-recommender's
/// community sync last answered it (ADRs 0227, 0242): the average of the votes, and how many
/// there were. A release without a master has its own.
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
    /// nobody voted on has an average of 0, which isn't a rating, so it keeps none. A release
    /// with a master keeps the master's rating, as the master's page on Discogs shows it.
    func replaceCommunityRatings(_ rows: [CommunityValues]) throws {
        try database.transaction {
            try database.execute("DELETE FROM \(communityRatingsTable)")
            let insert = try statement(
                "INSERT OR REPLACE INTO \(communityRatingsTable)"
                    + " (release_id, rating_average, rating_count) VALUES (?, ?, ?)")
            for row in rows {
                let rating =
                    if let master = row.master {
                        master.ratingAverage.flatMap { average in
                            master.ratingCount.map { (average, $0) }
                        }
                    } else {
                        row.values.map { ($0.ratingAverage, $0.ratingCount) }
                    }
                guard let (average, votes) = rating, votes > 0 else { continue }
                try insert.run(row.releaseID, average, votes)
            }
        }
    }
}
