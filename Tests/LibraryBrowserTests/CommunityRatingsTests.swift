import Foundation
import Testing

@testable import LibraryBrowser
@testable import Recommender

/// What a stand-in library and service were asked, in order.
@MainActor
private final class CommunityCalls {
    var calls: [String] = []
    var reports: [String] = []
    var stored = 0
    /// Whether the service's call fails.
    var fails = false
}

private func queued(_ id: Int) -> CommunityValues {
    CommunityValues(releaseID: id, status: .queued, checkedAt: nil, values: nil)
}

/// Ratings whose library carries releases 9 and 10, and whose service is set unless `set` is
/// false.
@MainActor
private func communityRatings(_ calls: CommunityCalls, set: Bool = true) -> CommunityRatings {
    let ratings = CommunityRatings(
        releaseIDs: {
            calls.calls.append("release ids")
            return [9, 10]
        },
        replace: { rows in calls.calls.append("replace \(rows.map(\.releaseID))") })
    ratings.service = {
        guard set else { return nil }
        return CommunityService(values: { ids throws(RecommenderError) in
            let fails = await MainActor.run {
                calls.calls.append("ask \(ids)")
                return calls.fails
            }
            if fails {
                throw RecommenderError(
                    service: "http://192.168.1.20:7878/v1/community",
                    kind: .unreachable(.refused("connection refused")))
            }
            return ids.map(queued)
        })
    }
    ratings.report = { calls.reports.append($0) }
    ratings.stored = { calls.stored += 1 }
    return ratings
}

@MainActor
@Test func nothingIsFetchedWhileTheColumnIsHidden() async {
    let calls = CommunityCalls()
    let ratings = communityRatings(calls)
    #expect(ratings.refresh() == nil)
    #expect(calls.calls.isEmpty)
}

@MainActor
@Test func showingTheColumnFetchesEveryReleaseAndKeepsTheRows() async {
    let calls = CommunityCalls()
    let ratings = communityRatings(calls)
    ratings.show(true)
    await ratings.refresh()?.value
    ratings.show(false)
    // The ask made before the fetch started joined it.
    #expect(calls.calls == ["release ids", "ask [9, 10]", "replace [9, 10]"])
    #expect(calls.stored == 1 && calls.reports.isEmpty)
}

@MainActor
@Test func asksWhileAFetchIsOutJoinOneMore() async {
    let calls = CommunityCalls()
    let ratings = communityRatings(calls)
    ratings.show(true)
    await ratings.refresh()?.value
    let second = ratings.refresh()
    let third = ratings.refresh()
    #expect(second == third)
    await third?.value
    ratings.show(false)
    #expect(calls.calls.filter { $0.hasPrefix("ask") }.count == 2)
}

@MainActor
@Test func nothingIsFetchedWhileTheServiceIsntSet() async {
    let calls = CommunityCalls()
    let ratings = communityRatings(calls, set: false)
    ratings.show(true)
    #expect(ratings.refresh() == nil)
    ratings.show(false)
    #expect(calls.calls.isEmpty && calls.reports.isEmpty)
}

@MainActor
@Test func aFailedFetchIsReportedAndKeepsTheRatingsBefore() async {
    let calls = CommunityCalls()
    calls.fails = true
    let ratings = communityRatings(calls)
    ratings.show(true)
    await ratings.refresh()?.value
    ratings.show(false)
    #expect(!calls.calls.contains { $0.hasPrefix("replace") })
    #expect(calls.stored == 0)
    #expect(calls.reports.count == 1)
    #expect(calls.reports.first?.hasPrefix("couldn't read the community ratings: ") == true)
    #expect(calls.reports.first?.contains("192.168.1.20") == true)
}

@MainActor
@Test func settingTheServiceWhileTheColumnShowsFetches() async {
    let calls = CommunityCalls()
    // At launch the table's layout can report the column before the app sets the service.
    let ratings = communityRatings(calls, set: false)
    ratings.show(true)
    ratings.service = communityRatings(calls).service
    for _ in 0..<1_000 where calls.stored == 0 { await Task.yield() }
    ratings.show(false)
    #expect(calls.calls == ["release ids", "ask [9, 10]", "replace [9, 10]"])
}
