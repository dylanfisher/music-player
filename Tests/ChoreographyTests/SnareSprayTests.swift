import Foundation
import Testing
import simd

@testable import Analysis
@testable import Choreography

/// The snare's spray as the director directs it (ADR 0430): its way from snare to snare, its
/// size and its spread, drawn with each change of look.
@Suite struct SnareSprayTests {
    /// Over 4,000 looks' draws, each scheme's share is its weight to within 0.03 and none is
    /// over 0.34; the sizes span 0.4 to 1 with the old size the top, the narrow schemes spread
    /// no more than half and `around` wholly, and the steps are the listed angles. Mutations:
    /// the pick always `.sides` (its share 1); `.sides`' weight at 0.5 (0.45, over a third);
    /// the sizes left at 1 (the range is not spanned).
    @Test(.timeLimit(.minutes(1))) func theDrawsFollowTheirWeightsAndRanges() {
        var counts: [SnareSpray.Scheme: Int] = [:]
        var (smallest, largest): (Float, Float) = (1, 0)
        let draws = 4000
        for seed in 0..<UInt32(draws) {
            var random = SeededRandom(seed: seed &* 2_654_435_761)
            let draw = SnareSpray.draw(&random)
            counts[draw.scheme, default: 0] += 1
            (smallest, largest) = (min(smallest, draw.size), max(largest, draw.size))
            #expect(SnareSpray.sizes.contains(draw.size))
            switch draw.scheme {
            case .around:
                #expect(draw.spread == 1 && draw.turn == 0)
            case .steps:
                let degrees = abs(draw.turn) * 180 / .pi
                #expect(SnareSpray.stepDegrees.contains { abs($0 - degrees) < 1e-3 }, "\(degrees)")
                #expect(SnareSpray.spreads.contains(draw.spread))
            case .drift:
                #expect(SnareSpray.driftTurns.contains(abs(draw.turn)))
                #expect(SnareSpray.spreads.contains(draw.spread))
            case .sides:
                #expect(draw.turn == 0 && SnareSpray.spreads.contains(draw.spread))
            }
        }
        for (scheme, weight) in SnareSpray.weights {
            let share = Float(counts[scheme, default: 0]) / Float(draws)
            #expect(abs(share - weight) < 0.03 && share < 0.34, "\(scheme): \(share)")
        }
        #expect(smallest < 0.42 && largest > 0.98, "sizes \(smallest) to \(largest)")
        #expect(SnareSpray.sizes.upperBound == 1)
    }

    /// Under `.steps` each snare's way is the last one's turned by the draw's step, whatever
    /// the sense; under `.drift` by its mean turn within the jitter; under `.sides` and
    /// `.around` the camera's right, signed by the sense. Mutations: the angle left unturned
    /// under `.steps`; the jitter doubled.
    @Test func successiveWaysFollowTheScheme() {
        func ways(_ draw: SnareSpray.Draw, snares: Int = 12) -> [(SIMD2<Float>, Float)] {
            var spray = SnareSpray()
            spray.pinned = draw
            spray.follow(seed: 9, changes: 1)
            return (0..<snares).map { spray.next(sense: $0 % 2 == 0 ? 1 : -1) }
        }
        func turn(_ a: SIMD2<Float>, _ b: SIMD2<Float>) -> Float {
            atan2(a.x * b.y - a.y * b.x, simd_dot(a, b))
        }
        for degrees in SnareSpray.stepDegrees {
            let step = -degrees * .pi / 180
            let thrown = ways(SnareSpray.Draw(scheme: .steps, turn: step, size: 0.7, spread: 0.2))
            for (a, b) in zip(thrown, thrown.dropFirst()) {
                #expect(abs(turn(a.0, b.0) - step) < 1e-4, "\(turn(a.0, b.0)) against \(step)")
                #expect(abs(simd_length(b.0) - 1) < 1e-5 && b.1 == 1)
            }
        }
        let drift = ways(
            SnareSpray.Draw(scheme: .drift, turn: 0.3, size: 0.7, spread: 0.2), snares: 200)
        let turns = zip(drift, drift.dropFirst()).map { turn($0.0, $1.0) }
        #expect(turns.allSatisfy { abs($0 - 0.3) <= SnareSpray.jitter + 1e-4 }, "\(turns)")
        #expect(turns.contains { abs($0 - 0.3) > SnareSpray.jitter / 2 }, "no jitter")
        for scheme in [SnareSpray.Scheme.sides, .around] {
            let thrown = ways(SnareSpray.Draw(scheme: scheme, turn: 0, size: 1, spread: 0))
            #expect(thrown.allSatisfy { $0.0 == SIMD2(1, 0) })
            #expect(thrown.map(\.1) == (0..<12).map { $0 % 2 == 0 ? 1 : -1 })
        }
    }

    /// In a director on hard music with a snare on each off-beat, the spray on the direction
    /// changes only on a frame where the look's count of changes moved, and does change over
    /// the run. Before the first change of look the spray is the old throw's, `Draw.sides`.
    /// Mutations: a draw on every snare (the spray moves with no change of look); the follow
    /// given a fixed count (it never changes).
    @Test(.timeLimit(.minutes(1))) func theSprayChangesOnlyWithTheLook() {
        var director = Director(seed: 5)
        let dt: Float = 1.0 / 60
        #expect(director.heardSnare.spray.draw == .sides)
        var last: (changes: Int, spray: SnareSpray.Draw)?
        var sprays: Set<String> = []
        var snares = 0
        let beat = 60.0 / 138
        for frame in 0..<(150 * 60) {
            let seconds = Double(frame) / 60
            var features = DirectorTests.hard(seconds)
            let phase = (seconds / beat + 0.5).truncatingRemainder(dividingBy: 1)
            if phase < 1.0 / 60 / beat { features.drums = HeardKickTests.snare }
            features.isTapped = true
            let direction = director.step(
                features: features, occupancy: nil, dt: dt, base: TuningValues())
            let changes = director.looks.changes
            if let last {
                if direction.snareSpray != last.spray {
                    #expect(changes != last.changes, "the spray moved at \(seconds) s")
                }
            }
            if direction.snareTwist != 0 {
                snares += 1
                #expect(SnareSpray.sizes.contains(direction.snareSpray.size))
            }
            sprays.insert("\(direction.snareSpray)")
            last = (changes, direction.snareSpray)
        }
        #expect(snares > 50, "\(snares) snares thrown")
        #expect(sprays.count >= 3, "\(sprays.count) sprays over \(director.looks.changes) looks")
    }

    /// The director's sweep is the heard size times the spray's share: under a pinned spray
    /// of size 0.5 and spread 1 a quarter of the size `.sides` gives. Mutation: `scale` left
    /// out of the size.
    @Test func theSprayScalesTheSweep() {
        func twist(_ draw: SnareSpray.Draw) -> Float {
            var director = Director()
            director.heardSnare.spray.pinned = draw
            var direction = Direction(base: TuningValues())
            direction.kick = 0.8
            director.stepDrumWaves(
                &direction, kickFires: false,
                features: HeardKickTests.features(HeardKickTests.snare),
                beat: 0.5, dt: 1.0 / 60, base: TuningValues())
            return abs(direction.snareTwist)
        }
        let whole = twist(.sides)
        #expect(abs(whole - 0.8 * Float(Tune.snareTwist.defaultValue)) < 1e-6)
        let around = twist(SnareSpray.Draw(scheme: .around, turn: 0, size: 0.5, spread: 1))
        #expect(abs(around - whole / 4) < 1e-6, "\(around) against \(whole)")
    }
}
