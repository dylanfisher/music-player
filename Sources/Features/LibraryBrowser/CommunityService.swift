import Recommender

/// The call the Community Rating column makes to music-recommender, so tests can stand in for
/// the service. It throws the client's error, which names the address tried.
package struct CommunityService: Sendable {
    /// The community sync's row for each release id, asked a thousand at a time.
    var values: @Sendable ([Int]) async throws(RecommenderError) -> [CommunityValues]
}

extension CommunityService {
    /// The call on the client `client` makes, made for each fetch so a network that comes up
    /// later is found.
    package init(client: @escaping @Sendable () throws(RecommenderError) -> RecommenderClient) {
        values = { ids throws(RecommenderError) in try await client().community(ids) }
    }
}
