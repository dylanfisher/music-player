import Foundation
import Testing

@testable import Analysis
@testable import Visualizer

/// The song's map and the played position as the visualizer gets them from the app
/// (ADR 0249).
@Suite struct SongFollowerTests {
    @Test func thePositionRunsOnWhileItMovesAndHoldsWhileItDoesnt() {
        var position = PlayPosition()
        #expect(position.seconds(at: 0) == nil)
        position.report(10, at: 0)
        // One report says nothing of whether it moves.
        #expect(position.seconds(at: 0.1) == 10)
        position.report(10.25, at: 0.25)
        #expect(abs(position.seconds(at: 0.35)! - 10.35) < 1e-9)
        // A stalled report runs on no further than a second.
        #expect(abs(position.seconds(at: 5)! - 11.25) < 1e-9)
        // Paused: the same report twice.
        position.report(10.5, at: 0.5)
        position.report(10.5, at: 0.75)
        #expect(position.seconds(at: 2) == 10.5)
        position.report(nil, at: 1)
        #expect(position.seconds(at: 1) == nil)
    }

    struct Failure: Error, CustomStringConvertible {
        var description: String { "unreadable" }
    }

    /// Waits, a bounded number of turns, for `done`.
    @MainActor static func settle(_ done: () -> Bool) async {
        for _ in 0..<1000 where !done() { await Task.yield() }
    }

    @MainActor @Test func aMapForATrackNoLongerPlayingIsDroppedAndAFailureIsSaid() async {
        let map = SongPlanTests.dropMap
        let follower = SongFollower(
            source: SongSource(
                map: { path in
                    switch path {
                    case "slow":
                        try await Task.sleep(nanoseconds: 10_000_000_000)
                        return map
                    case "bad": throw Failure()
                    default: return map
                    }
                }, position: { 0 }), clock: { 0 })
        var mapped: [SongMap] = []
        var failures: [String] = []
        follower.mapped = { mapped.append($0) }
        follower.failed = { failures.append($0) }
        follower.follow(path: "slow")
        follower.follow(path: "fast")
        await Self.settle { !mapped.isEmpty }
        #expect(mapped.count == 1 && follower.map == map)
        follower.follow(path: "bad")
        #expect(follower.map == nil)
        await Self.settle { !failures.isEmpty }
        #expect(failures == ["no map of the track: unreadable"], "\(failures)")
        #expect(mapped.count == 1)
    }
}
