import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// The impacts that begin before the beat they land on (ADR 0566): a collision on a track's largest
/// drop and a snap at a riser's end, in some plays and not others, and never at their levers' 0.
@Suite(.largeStack) struct StagedImpactTests {
    static let drop = 60.0
    static let riser = 98.0...104.0

    /// A build into the one drop, and a riser later in it.
    static let map: SongMap = {
        var map = SongFollowerTests.deepened(
            SongPlanTests.map(
                duration: 120,
                [
                    SongPlanTests.Part(start: 0, kind: .main, intensity: 0.6),
                    SongPlanTests.Part(start: 48, kind: .breakdown, intensity: 0.2),
                    SongPlanTests.Part(start: drop, kind: .drop, intensity: 0.95, dropRank: 1),
                ], calm: 0.05))
        map.deep?.moments = [
            DeepMap.Moment(
                kind: .riser, seconds: riser.lowerBound, endSeconds: riser.upperBound,
                confidence: 0.8)
        ]
        return map
    }()

    /// The seconds each kind landed at in a play of `seed`.
    static func landed(_ seed: UInt32, lever: Double = 1) -> [StagedImpact.Kind: [Double]] {
        var base = TuningValues()
        (base[.collision], base[.snap]) = (lever, lever)
        var director = Director(seed: seed)
        director.startTrack(nil, seed: seed)
        director.useMap(map)
        var landed: [StagedImpact.Kind: [Double]] = [:]
        var before = StagedImpact.Frame()
        for frame in Int(40 * 30)..<Int(112 * 30) {
            let now = Double(frame) / 30
            let direction = director.step(
                features: DirectorTests.hard(now), occupancy: 0.3, dt: 1 / 30, base: base,
                position: now)
            let staged = direction.staged
            if staged.amount > 0, before.since < 0, staged.since >= 0 {
                landed[staged.kind, default: []].append(now)
            }
            #expect(staged.amount == 0 || direction.slam.amount == 0)
            before = staged
        }
        return landed
    }

    @Test func theyLandOnTheMapsBeats() {
        var director = Director(seed: 1)
        director.startTrack(nil, seed: 1)
        director.useMap(Self.map)
        #expect(director.impacts.stages.map(\.kind) == [.collision, .snap])
        let plays = (UInt32(1)...10).map { Self.landed($0) }
        print("staged: \(plays)")
        let drops = plays.filter { $0[.collision]?.contains { abs($0 - Self.drop) < 0.6 } == true }
        let risers = plays.filter {
            $0[.snap]?.contains { abs($0 - Self.riser.upperBound) < 0.6 } == true
        }
        #expect((2...9).contains(drops.count) && (1...9).contains(risers.count))
        #expect(Self.landed(1, lever: 0).isEmpty)
    }

    /// It parts or draws out first, tears by degrees on the drums, and eases in and out.
    @Test(arguments: StagedImpact.Kind.allCases) func itGathersLandsAndEnds(
        _ kind: StagedImpact.Kind
    ) {
        var random = SeededRandom(seed: 5)
        var (staged, last) = (StagedImpact(), StagedImpact.Frame())
        staged.start(kind, size: 0.8, lead: 4, random: &random)
        var tornFirst: Float = 0
        for frame in 0..<900 {
            staged.step(lever: 1, hit: frame % 30 == 0 ? 0.8 : 0, dt: 1 / 60)
            #expect(abs(staged.frame.amount - last.amount) < 0.08)
            if staged.frame.since < 0 { tornFirst = staged.frame.torn }
            last = staged.frame
        }
        #expect(tornFirst > 0.1 && tornFirst <= 0.6)
        #expect(!staged.isRunning && last == StagedImpact.Frame())
    }
}
