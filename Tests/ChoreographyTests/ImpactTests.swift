import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// When the director starts a slam (ADR 0562): now and then, as a pick among the impacts (ADR 0563),
/// never over a burst, a comet, a chain or another, and never at the lever's 0.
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
        (base[.slam], base[.collision], base[.snap]) = (lever, lever, lever)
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
                if let last = seen.starts.dropLast().last { #expect(now - last > 1) }
                #expect(!director.detonation.isBusy)
            }
            let running = [
                direction.slam.amount > 0, direction.staged.amount > 0, direction.comet > 0,
                direction.detonation.amount > 0.5,
            ]
            if running.filter({ $0 }).count > 1 { seen.overlaps += 1 }
        }
        return seen
    }

    @Test func theyComeNowAndThenAndAlone() {
        let seen = (UInt32(1)...4).map { Self.seen($0) }
        for one in seen { print("impacts: \(one.starts)") }
        #expect(seen.allSatisfy { $0.overlaps == 0 && $0.starts.count <= 8 })
        #expect(seen.contains { !$0.starts.isEmpty })
        #expect(Self.seen(1, lever: 0).starts.isEmpty)
    }

    /// It eases in and lets go, so nothing jumps, and ends by itself.
    @Test func itRunsOnceAndSettles() {
        var (impacts, last, frames) = (Impacts(), Float(0), 0)
        impacts.fire()
        for frame in 0..<1200 {
            impacts.step(Impacts.Levers(), seed: 3, dt: 1 / 60)
            if frame > 3 { #expect(abs(impacts.amount - last) < 0.2) }
            last = impacts.amount
            if impacts.isRunning { frames += 1 }
        }
        #expect(frames > 90 && frames < 520 && last == 0, "\(frames)")
    }

    /// The size and lateness of a slam for a hit at 30 s that stands `near` the track's hardest,
    /// 1.5 s after a burst and in a slow build held whole, in music of `power`, `busy` for a lesser
    /// slam thrown 1 s before it.
    static func heard(_ near: Float, power: Float = 1, busy: Bool = false, seed: UInt32) -> Double?
    {
        var impacts = Impacts()
        impacts.moments = [
            ImpactMoments.Moment(why: .hit, starts: 30, size: 0.8, chance: 0.7, near: near)
        ]
        impacts.rests(seed)
        var last: Float = 0
        for frame in 0..<(4 * 60) {
            let now = 28 + Double(frame) / 60
            if busy, frame == 60 { impacts.slam(0.4, aside: nil, seed: seed) }
            let reading = Impacts.Reading(
                position: now, level: 0.7, loudest: 1, isHit: false, free: true, isHard: true,
                hold: 1, since: Float(now - 28.5), clear: 4, power: power, toDrop: .infinity)
            if impacts.hear(reading, lever: 1, seed: seed, dt: 1 / 60) != nil { return now }
            impacts.step(Impacts.Levers(), seed: seed, dt: 1 / 60)
            // What gives way eases out.
            if last > 0 { #expect(last - impacts.amount < 0.2) }
            last = impacts.amount
        }
        return nil
    }

    /// A track's hardest hit lands though a burst has just come, the section is a slow build and the
    /// rest after an earlier impact runs, and a lesser impact lets go for it; one far under it, or
    /// one only big for quiet music, doesn't (ADR 0592).
    @Test func theHardestHitLandsWhateverIsInItsWay() {
        let seeds = UInt32(1)...16
        for busy in [false, true] {
            let landed = seeds.compactMap { Self.heard(1, busy: busy, seed: $0) }
            #expect(landed.count >= 14, "\(landed)")
            #expect(landed.allSatisfy { $0 >= 30 && $0 < 30.1 + Double(Impacts.waitSeconds) })
        }
        #expect(seeds.allSatisfy { Self.heard(0.3, seed: $0) == nil })
        #expect(seeds.allSatisfy { Self.heard(1, power: 0.3, seed: $0) == nil })
    }
}
