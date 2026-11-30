import Library
import Settings

/// The Community Rating column in the browser (ADR 0227): its values fetched while it shows,
/// and the table read again once they're in the index.
extension LibraryBrowser {
    func makeCommunityRatings() -> CommunityRatings {
        CommunityRatings(
            releaseIDs: { [reader] in try await reader.discogsReleaseIDs() },
            replace: { [reader] in try await reader.replaceCommunityRatings($0) })
    }

    func wireCommunityRatings() {
        communityRatings.report = { [weak self] in self?.report($0) }
        communityRatings.stored = { [weak self] in self?.refreshNow() }
    }

    /// The call to music-recommender as set now; nil while its address or token isn't set.
    /// Setting it starts the fetches if the column shows.
    package var communityService: () -> CommunityService? {
        get { communityRatings.service }
        set {
            communityRatings.service = newValue
            showsCommunityColumn(table.layout)
        }
    }

    /// Fetches the values again, if the column shows, after a scan that changed the library.
    public func refreshCommunityRatings() { communityRatings.refresh() }

    /// Starts or stops the fetches as `layout` shows the column or not.
    func showsCommunityColumn(_ layout: TrackTableLayout) {
        communityRatings.show(layout.columns.contains { $0.column == .communityRating })
    }
}
