import Foundation
import Testing
import simd

@testable import Analysis
@testable import Choreography

/// The heavy flyby (ADR 0577): nearest on the beat a louder part comes in on, in some plays and not in
/// others, keeping its distance from the other big impacts, and never at its lever's 0 or in calm.
@Suite(.largeStack) struct FlybyTests {
    static let comesIn = 80.0

    static func map(calm: Float = 0.05, loud: Float = 0.8) -> SongMap {
        SongPlanTests.map(
            duration: 160,
            [
                SongPlanTests.Part(start: 0, kind: .main, intensity: loud - 0.25),
                SongPlanTests.Part(start: comesIn, kind: .main, intensity: loud),
            ], calm: calm)
    }

    /// The seconds a mass was nearest at in a play of `seed`, and those another impact began at.
    static func play(_ seed: UInt32, lever: Double = 1, map: SongMap) -> (
        near: [Double], others: [Double]
    ) {
        var base = TuningValues()
        (base[.flyby], base[.missedDrops]) = (lever, 0)
        var director = Director(seed: seed)
        director.startTrack(nil, seed: seed)
        director.useMap(map)
        var (near, others): ([Double], [Double]) = ([], [])
        var before = StagedImpact.Frame()
        var wasRunning = false
        for frame in Int(20 * 30)..<Int(120 * 30) {
            let now = Double(frame) / 30
            let direction = director.step(
                features: DirectorTests.hard(now), occupancy: 0.3, dt: 1 / 30, base: base,
                position: now)
            let staged = direction.staged
            let flies = staged.kind == .flyby && staged.amount > 0
            if flies, before.along < 0, staged.along >= 0 { near.append(now) }
            if director.impacts.isRunning, !wasRunning,
                director.impacts.staged.frame.kind != .flyby
                    || !director.impacts.staged.isRunning
            {
                others.append(now)
            }
            wasRunning = director.impacts.isRunning
            before = staged
        }
        return (near, others)
    }

    @Test func itIsNearestOnTheMapsBeat() {
        let plays = (UInt32(1)...6).map { Self.play($0, map: Self.map()) }
        print("flybys: \(plays)")
        let flown = plays.filter { !$0.near.isEmpty }
        #expect((1...5).contains(flown.count))
        for play in flown {
            for near in play.near {
                #expect(abs(near - Self.comesIn) < 0.3)
                // From where it is nearest; it starts up to ten seconds before.
                #expect(
                    !play.others.contains {
                        $0 > near - Double(Impacts.rests.lowerBound)
                            && $0 < near + Double(Impacts.rests.lowerBound) - 10
                    }, "\(play)")
            }
        }
        #expect(
            (UInt32(1)...3).allSatisfy { Self.play($0, lever: 0, map: Self.map()).near.isEmpty })
    }

    @Test func noneInCalmOrQuietMusic() {
        for map in [Self.map(calm: 0.9), Self.map(loud: 0.4)] {
            #expect((UInt32(1)...3).allSatisfy { Self.play($0, map: map).near.isEmpty })
        }
    }

    /// It stays outside the body, comes nearest on the beat and goes its own way each time, and the
    /// pull rises and falls with no jump.
    @Test func eachPassesItsOwnWay() {
        var random = SeededRandom(seed: 3)
        let paths = (0..<40).map { _ in FlybyPath(random: &random) }
        for path in paths {
            let along = stride(from: Float(-1), through: StagedImpact.flownAfter, by: 0.05)
            let away = along.map { simd_length(path.place($0)) }
            #expect(away.min()! > 1.5 && simd_length(path.place(0)) < away.first!)
            #expect(abs(simd_dot(path.near, path.heading)) < 1e-4)
        }
        #expect(paths.contains { $0.near.x > 0.7 } && paths.contains { $0.near.x < -0.7 })
        var (staged, last) = (StagedImpact(), Float(0))
        staged.start(.flyby, size: 1, lead: 4, random: &random)
        var most: Float = 0
        while staged.isRunning {
            staged.step(lever: 1, dt: 1 / 60)
            #expect(abs(staged.frame.amount - last) < 0.02)
            last = staged.frame.amount
            most = max(most, last)
        }
        #expect(most > 0.9 && last == 0)
    }
}
