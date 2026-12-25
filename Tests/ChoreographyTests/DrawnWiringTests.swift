import Testing
import simd

@testable import Analysis
@testable import Choreography

/// What the mids, the highs and the reverb move, drawn per track (`DrawnWiring`, ADR 0587). The
/// pinned directions of `PartTraitsTests` and its neighbors hold the director at Drawn Wiring 0.
@Suite(.largeStack) struct DrawnWiringTests {
    /// What a direction has of `target`, by the value that is its alone and rises with it.
    private static func value(_ target: DrawnWiring.Target, _ direction: Direction) -> Float {
        switch target {
        case .flow: direction.flowScale
        case .lines: direction.tracers
        case .trails: direction.ambience.trailSeconds
        case .turn: direction.orbSpin
        }
    }

    /// A direction at the panel's values after 20 s of `readings` on the track of `seed`.
    private static func direction(
        _ readings: SIMD3<Float>, seed: UInt32, lever: Float = 1
    ) -> Direction {
        let base = TuningValues()
        var wiring = DrawnWiring()
        for _ in 0..<1200 { _ = wiring.step(readings, seed: seed, lever: lever, dt: 1 / 60) }
        var direction = Direction(base: base)
        wiring.apply(to: &direction, base: base, giveWay: 0, acid: 0, cells: 0, calm: 0, hard: 0.5)
        return direction
    }

    /// Tracks draw different wirings, the old one among them, and no two readings of a track
    /// share what they move.
    @Test func tracksDrawTheirOwnWiring() {
        let drawn = (UInt32(1)...200).map { DrawnWiring.drawn(seed: $0) }
        #expect(Set(drawn) == Set(DrawnWiring.draws))
        #expect(DrawnWiring.draws.contains([.flow, .lines, .trails]))
        for targets in DrawnWiring.draws { #expect(Set(targets).count == targets.count) }
    }

    /// Each reading, going from low to high, raises what the track drew for it and leaves the
    /// other qualities where they were.
    @Test func aReadingMovesWhatItDrew() {
        for seed in UInt32(1)...12 {
            let targets = DrawnWiring.drawn(seed: seed)
            for (lane, moved) in targets.enumerated() {
                var (low, high) = (SIMD3<Float>.zero, SIMD3<Float>.zero)
                (low[lane], high[lane]) = (-1, 1)
                let (before, after) = (
                    Self.direction(low, seed: seed), Self.direction(high, seed: seed)
                )
                for target in DrawnWiring.Target.allCases {
                    let (from, to) = (Self.value(target, before), Self.value(target, after))
                    if target == moved {
                        #expect(to > 1.3 * from, "\(target) \(from) to \(to)")
                    } else {
                        #expect(to == from, "\(moved) moved \(target)")
                    }
                }
            }
        }
    }

    /// A reading the track doesn't have holds nothing: the wanderers keep its value.
    @Test func aReadingNotHeardHoldsNothing() {
        var wiring = DrawnWiring()
        for _ in 0..<1200 {
            _ = wiring.step(.zero, heard: SIMD3(1, 1, 0), seed: 5, lever: 1, dt: 1 / 60)
        }
        #expect(wiring.share(wiring.target(.mids)) > 0.9)
        #expect(wiring.share(wiring.target(.reverb)) == 0)
    }

    /// At Drawn Wiring 0 the readings move nothing here, and the old wiring keeps its whole
    /// share.
    @Test func leverZeroIsTheOldWiring() {
        let still = Self.direction(.one, seed: 5, lever: 0)
        let bare = Direction(base: TuningValues())
        #expect(PartTraitsTests.text(of: still) == PartTraitsTests.text(of: bare))
        var wiring = DrawnWiring()
        for _ in 0..<60 { _ = wiring.step(.one, seed: 5, lever: 0, dt: 1 / 60) }
        #expect(wiring.old == 1 && (0..<12).allSatisfy { wiring.free($0) == 1 })
    }
}
