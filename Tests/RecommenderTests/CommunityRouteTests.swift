import Foundation
import Testing

@testable import Recommender

@Test func theRouteSendsTheReleaseIdsAndDecodesEachRow() async throws {
    let stub = try await StubService([(200, try fixture("community.json"))])
    defer { stub.stop() }
    let rows = try await stub.client.community([4242, 4343, 4444, 4242, 4545, 4646])
    #expect(stub.requests.map(\.bodyText) == [#"{"release_ids":[4242,4343,4444,4545,4646]}"#])
    #expect(
        stub.requests.map { $0.head.prefix(while: { $0 != "\r\n" }) } == [
            "POST /v1/community HTTP/1.1"
        ])
    for request in stub.requests {
        #expect(request.head.contains("\r\nAuthorization: Bearer s3cret-token\r\n"))
    }
    #expect(rows.map(\.status) == [.fetched, .queued, .failed, .gone, .notQueued])
    #expect(
        rows.first?.values
            == CommunityValues.Values(
                ratingAverage: 4.25, ratingCount: 87, have: 1203, want: 340, numForSale: 12,
                lowestPrice: 18.5))
    #expect(rows.dropFirst().allSatisfy { $0.values == nil })
    #expect(rows.map(\.master?.masterID) == [723, 724, nil, nil, nil])
    #expect(rows.first?.master?.ratingAverage == 4.64)
    #expect(rows.first?.master?.versionsChosen == 20)
    #expect(rows.dropFirst().first?.master?.ratingCount == nil)
}

@Test func moreThanAThousandIdsAreAskedAThousandAtATime() async throws {
    let ids = Array(1...2_500)
    let batches = [Array(1...1_000), Array(1_001...2_000), Array(2_001...2_500)]
    let stub = try await StubService(batches.map { (200, communityReply($0)) })
    defer { stub.stop() }
    let rows = try await stub.client.community(ids + [7])
    #expect(rows.map(\.releaseID) == ids)
    #expect(stub.requests.map { ($0.json["release_ids"] as? [Int]) ?? [] } == batches)
}

@Test func noIdsAskNothing() async throws {
    let stub = try await StubService([])
    defer { stub.stop() }
    #expect(try await stub.client.community([]).isEmpty)
    #expect(stub.requests.isEmpty)
}

@Test func aReplyOfOtherIdsThanAskedFails() async throws {
    let stub = try await StubService([(200, communityReply([2, 1]))])
    defer { stub.stop() }
    let client = try stub.client
    let error = await caught { () throws(RecommenderError) in try await client.community([1, 2]) }
    guard case .unreadable(let why) = error?.kind else {
        Issue.record("gave \(String(describing: error))")
        return
    }
    #expect(why.contains("releases"), "\(why)")
}

@Test func aStatusTheContractDoesntHaveFailsTheReply() throws {
    let reply = try fixture("community.json").replacingOccurrences(
        of: #""status": "gone""#, with: #""status": "deleted""#)
    do throws(RecommenderError.Kind) {
        _ = try decodeReply(Array(reply.utf8), as: CommunityReply.self)
        Issue.record("deleted decoded")
    } catch {
        guard case .unreadable(let why) = error else {
            Issue.record("gave \(error)")
            return
        }
        #expect(why.contains("status"), "\(why)")
    }
}

/// A reply with a queued row for each of `ids`, in their order.
private func communityReply(_ ids: [Int]) -> String {
    let rows = ids.map {
        #"{"release_id": \#($0), "status": "queued", "checked_at": null, "values": null}"#
    }
    return #"{"ok": true, "releases": ["# + rows.joined(separator: ", ") + "]}"
}
