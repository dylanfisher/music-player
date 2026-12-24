import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// When the director starts a slam (ADR 0562): now and then, at moments the map foretells or where
/// the music stops and starts again, never over a burst, a comet or a chain, nor before the last has
/// settled, and never at the lever's 0.
@Suite(.largeStack) struct ImpactTests {
    /// A track of 4 minutes with stops and no drop.
    static let map: SongMap = {
        let moments = stride(from: 40.0, to: 230, by: 24).map {
            DeepMap.Moment(kind: .stop, seconds: $0, endSeconds: $0 + 0.5, confidence: 0.8)
        }
        return impacting(moments)
    }()

    static func impacting(_ moments: [DeepMap.Moment]) -> SongMap {
        var map = SongFollowerTests.deepened(
            SongPlanTests.map(
                duration: 240, [SongPlanTests.Part(start: 0, kind: .main, intensity: 0.7)],
                calm: 0.05))
        map.deep?.moments = moments
        return map
    }

    struct Seen {
        var starts: [Double] = []
        var overlaps = 0
    }

    static func seen(_ seed: UInt32, lever: Double = 1, map: SongMap = map) -> Seen {
        var base = TuningValues()
        base[.slam] = lever
        var director = Director(seed: seed)
        director.startTrack(nil, seed: seed)
        director.useMap(map)
        var seen = Seen()
        for frame in 0..<(230 * 30) {
            let now = Double(frame) / 30
            let was = director.impacts.isRunning
            let direction = director.step(
                features: DirectorTests.hard(now), occupancy: 0.3, dt: 1 / 30, base: base,
                position: now)
            if director.impacts.isRunning, !was {
                seen.starts.append(now)
                #expect(direction.burst == 0 && director.sinceBurst > 2)
                #expect(!director.detonation.isBusy)
            }
            let running = [
                direction.slam.amount > 0, direction.comet > 0,
                direction.detonation.amount > 0.5,
            ]
            if running.filter({ $0 }).count > 1 { seen.overlaps += 1 }
        }
        return seen
    }

    @Test func theyComeNowAndThenAndAlone() {
        let seen = (UInt32(1)...4).map { Self.seen($0) }
        for one in seen { print("impacts: \(one.starts)") }
        #expect(seen.allSatisfy { $0.overlaps == 0 && $0.starts.count <= 7 })
        #expect(seen.contains { !$0.starts.isEmpty })
        for one in seen {
            for (first, next) in zip(one.starts, one.starts.dropFirst()) {
                #expect(next - first > 20)
            }
        }
        #expect(Self.seen(1, lever: 0).starts.isEmpty)
    }

    /// It eases in and lets go, so nothing jumps, and ends by itself.
    @Test func itRunsOnceAndSettles() {
        var (impacts, last, frames) = (Impacts(), Float(0), 0)
        impacts.fire()
        for frame in 0..<1200 {
            impacts.step(slam: 1, seed: 3, dt: 1 / 60)
            if frame > 3 { #expect(abs(impacts.amount - last) < 0.2) }
            last = impacts.amount
            if impacts.isRunning { frames += 1 }
        }
        #expect(frames > 90 && frames < 520 && last == 0, "\(frames)")
    }
}
