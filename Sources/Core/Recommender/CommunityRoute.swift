import StrictKeys

/// The community sync's values for the library's releases, for the track table's Community
/// Rating column (`docs/api.md` there, section Community values; ADR 0227).
extension RecommenderClient {
    /// Most release ids one request may ask for.
    static let communityBatch = 1_000

    /// The service's row for each of `releaseIDs`, each id once, in the order first given:
    /// asked `communityBatch` at a time, one request after another. No ids, no request.
    package func community(_ releaseIDs: [Int]) async throws(RecommenderError)
        -> [CommunityValues]
    {
        var seen = Set<Int>()
        let ids = releaseIDs.filter { seen.insert($0).inserted }
        var rows: [CommunityValues] = []
        var start = ids.startIndex
        while start < ids.endIndex {
            let end = min(start + Self.communityBatch, ids.endIndex)
            let asked = Array(ids[start..<end])
            let reply = try await call(
                Self.communityPath, body: CommunityRequest(releaseIDs: asked),
                as: CommunityReply.self)
            // The contract answers each id asked, in order; a reply that doesn't would put
            // one release's rating on another's tracks.
            guard reply.releases.map(\.releaseID) == asked else {
                throw RecommenderError(
                    service: url(Self.communityPath).description,
                    kind: .unreadable(
                        "releases: \(reply.releases.count) rows for \(asked.count) ids asked,"
                            + " or not in the order asked"))
            }
            rows += reply.releases
            start = end
        }
        return rows
    }

    private static let communityPath = "/v1/community"
}

private struct CommunityRequest: Encodable {
    var releaseIDs: [Int]

    private enum CodingKeys: String, CodingKey {
        case releaseIDs = "release_ids"
    }
}

struct CommunityReply: Decodable {
    var releases: [CommunityValues]

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case ok, releases
    }

    init(from decoder: any Decoder) throws {
        let container = try strictContainer(decoder, CodingKeys.self)
        releases = try container.decode([CommunityValues].self, forKey: .releases)
    }
}
