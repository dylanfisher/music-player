import Testing

@testable import Analysis
@testable import Choreography

/// The evolving style's shape relay (plan item 25, ADR 0454): at Evolving Style 1 every change
/// of formation the director makes on its own is the relay's, never the formation on screen nor
/// the last; one seed gives one relay and two seeds two; a home's formation is chosen more
/// often; and one formation leads at a time, the old one leaving at weight 0.
@Suite(.largeStack) struct ShapeRelayTests {
    /// A change of formation in a run: the look director's count, its reason, the formation
    /// it left and the one it took, and whether the relay chose it.
    struct Change: Equatable {
        var count: Int
        var reason: LookDirector.Reason
        var left: Formation
        var formation: Formation
        var relayed: Bool
    }

    struct Run {
        var changes: [Change] = []
        /// The frames whose shapes held a formation other than the look's after a relay's
        /// hand-over had ended, and those whose shapes' weights summed past 1.
        var stale = 0
        var crowded = 0
    }

    /// Three minutes of `EvolvingStyleTests.sections` with `seed` at Evolving Style `weight`.
    static func run(seed: UInt32, weight: Double, seconds: Double = 180) -> Run {
        var director = Director()
        director.startTrack(nil, seed: seed)
        director.useMap(EvolvingStyleTests.sections)
        // A drop that keeps its look can leave a takeover on screen, which the relay leaves alone.
        var base = TuningValues.dropMoves
        base[.evolvingStyle] = weight
        var run = Run()
        var formation = director.looks.look.formation
        var count = director.looks.changes
        let dt = Float(1 / DirectorTests.fps)
        for index in 0..<Int(seconds * DirectorTests.fps) {
            let time = Double(index) / DirectorTests.fps
            _ = director.step(
                features: DirectorTests.hard(time), occupancy: nil, dt: dt,
                base: director.evolvedNumbers(over: base), position: time)
            let looks = director.looks
            if looks.changes != count, looks.look.formation != formation {
                run.changes.append(
                    Change(
                        count: looks.changes, reason: looks.lastReason, left: formation,
                        formation: looks.look.formation, relayed: looks.relayed))
            }
            (formation, count) = (looks.look.formation, looks.changes)
            let shapes = looks.shape.shapes
            if shapes.first.weight + shapes.second.weight > 1.001 { run.crowded += 1 }
            let own = looks.look.formation.shapeKind
            if looks.relayed, looks.progress >= 1,
                [shapes.first, shapes.second].contains(where: {
                    $0.kind != own && $0.weight > 1e-3
                })
            {
                run.stale += 1
            }
        }
        return run
    }

    static let seeds: [UInt32] = [3, 11, 12, 13]
    static let runs = seeds.map { run(seed: $0, weight: 1) }

    /// At 1, every change of formation for a reason the director takes on its own but to a
    /// takeover or a free look is the relay's, always to a formation with an edge, never the
    /// formation on screen nor the one before it.
    @Test func atOneEveryOwnChangeIsTheRelays() {
        for (seed, run) in zip(Self.seeds, Self.runs) {
            // A takeover or a free look the director picks stays its own.
            let own = run.changes.filter {
                LookBlend.reasons.contains($0.reason) && $0.formation != .takeover
                    && !Formation.free.contains($0.formation)
            }
            #expect(own.count >= 3, "seed \(seed): \(own.count) changes")
            #expect(own.allSatisfy { $0.relayed }, "seed \(seed)")
            #expect(run.changes.filter(\.relayed).count == own.count, "seed \(seed)")
            for (index, change) in run.changes.enumerated() where change.relayed {
                #expect(CameraStay.hasEdge(change.formation), "\(change.formation)")
                #expect(change.formation != change.left)
                if index > 0 { #expect(change.formation != run.changes[index - 1].left) }
            }
        }
    }

    /// One seed gives one relay; two seeds give different ones.
    @Test func oneSeedOneRelayAndTwoSeedsTwo() {
        #expect(Self.run(seed: 11, weight: 1).changes == Self.runs[1].changes)
        let relays = Self.runs.map { $0.changes.filter(\.relayed).map(\.formation) }
        for i in relays.indices {
            for j in relays.indices where j > i { #expect(relays[i] != relays[j]) }
        }
    }

    /// One formation leads at a time: the shapes never weigh past 1, and once a relay's
    /// hand-over has ended the formation it left holds weight 0.
    @Test func oneFormationLeadsAtATime() {
        for run in Self.runs {
            #expect(run.crowded == 0)
            #expect(run.stale == 0)
        }
    }

    /// A home's formation is chosen more often than without the home, over many seeds.
    @Test func aHomesFormationIsChosenMoreOften() {
        let weights: [(Formation, Float)] = [.sheets, .rings, .helix, .sphere, .torus].map {
            ($0, 1)
        }
        func share(homes: Set<Formation>) -> Double {
            let chosen = (0..<400).filter { seed in
                var relay = ShapeRelay()
                return relay.choose(
                    weight: 1, seed: UInt32(seed), current: .mirror, weights: weights,
                    homes: homes.map { home(.duotone, $0) }, seconds: 10)?.formation == .helix
            }
            return Double(chosen.count) / 400
        }
        let without = share(homes: [])
        let with = share(homes: [.helix])
        #expect(with > 1.5 * without, "\(with) against \(without)")
    }

    /// A near home's palette comes in with the relay's formation, the home's of that
    /// formation first; with no home near the palette is the director's.
    @Test func aNearHomeBringsItsPalette() {
        let weights: [(Formation, Float)] = [(.sheets, 1), (.rings, 1)]
        func choice(_ homes: [Look]) -> ShapeRelay.Choice? {
            var relay = ShapeRelay()
            return relay.choose(
                weight: 1, seed: 7, current: .mirror, weights: weights, homes: homes,
                seconds: 10)
        }
        let plain = try! #require(choice([]))
        #expect(plain.palette == nil)
        let other: Formation = plain.formation == .sheets ? .rings : .sheets
        #expect(choice([home(.ember, .helix)])?.palette == .ember)
        let both = try! #require(choice([home(.ember, other), home(.triad, plain.formation)]))
        if both.formation == plain.formation { #expect(both.palette == .triad) }
    }

    /// A look of `formation` in `palette`, a home's.
    func home(_ palette: Palette, _ formation: Formation) -> Look {
        var look = Look.start
        (look.formation, look.palette) = (formation, palette)
        return look
    }

    /// At the default, a share of the director's own changes are the relay's and the rest
    /// its own picks.
    @Test func atTheDefaultSomeChangesAreTheRelays() {
        let changes = Self.seeds.prefix(2).flatMap { Self.run(seed: $0, weight: 0.5).changes }
            .filter {
                LookBlend.reasons.contains($0.reason) && $0.formation != .takeover
                    && !Formation.free.contains($0.formation)
            }
        #expect(changes.contains { $0.relayed })
        #expect(changes.contains { !$0.relayed })
    }
}
