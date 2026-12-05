import AppKit
import Fixtures
import Foundation
import Settings
import Testing

@testable import Recommendations
@testable import Recommender

// Open on Discogs: the button opens the first selected album's page, its master's or, for a
// release without one, its release's; with Release chosen, a master's release's.

@MainActor
@Test func openOnDiscogsOpensTheFirstSelectedAlbumsPage() {
    let window = RecommendationsWindow()
    var release = album(8)
    release.kind = .release
    window.show(
        rows: [album(7), release].map { RecommendationRow(album: $0) },
        query: RecommendationQuery(), seeds: [], pending: false, message: nil, action: nil,
        facts: nil, headerSort: nil)
    var opened: [URL] = []
    window.discogsChosen = { opened.append(discogsPage(of: $0.album, choosing: .master)) }
    #expect(!window.discogsButton.isEnabled)
    window.table.selectRowIndexes([1, 0], byExtendingSelection: false)
    #expect(window.discogsButton.isEnabled)
    click(window.discogsButton)
    window.table.selectRowIndexes([1], byExtendingSelection: false)
    click(window.discogsButton)
    let addresses = ["https://www.discogs.com/master/7", "https://www.discogs.com/release/8"]
    #expect(opened.map(\.absoluteString) == addresses)
}

/// With Release chosen, a master opens the release that stands for it, or its own page when
/// it has none; a release opens its own page either way.
@Test func releaseChosenOpensAMastersRelease() {
    let master = album(7, releaseID: 70)
    var bare = album(9)
    bare.releaseID = nil
    var release = album(8)
    release.kind = .release
    let pages = [master, bare, release].map { discogsPage(of: $0, choosing: .release) }
    #expect(
        pages.map(\.absoluteString) == [
            "https://www.discogs.com/release/70", "https://www.discogs.com/master/9",
            "https://www.discogs.com/release/8",
        ])
}
