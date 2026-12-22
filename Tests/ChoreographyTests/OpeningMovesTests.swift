import Testing

@testable import Analysis
@testable import Choreography

/// An opening that leads to a drop is filmed in smooth moves (ADR 0428): few cuts, eased moves
/// of a bar or two in their place, and the build before the first drop counted back in eased
/// moves, until the map's first planned drop.
@Suite struct OpeningMovesTests {
    /// Hard music's first section over 64 beats from `seed`, in an opening or not.
    static func first(_ seed: UInt32, opening: Bool) -> CameraLeadTests.Run {
        CameraLeadTests.run(
            beats: 64, seed: seed, opening: opening ? 1000 : nil,
            moment: { _, _ in (.init(), 0) })
    }

    /// In an opening hard music draws a sequence at a share of its rate, the shortest: at the
    /// rate of 1, every seed's first section starts one on its first beat, and in an opening a
    /// quarter or so do, each cutting within 16 beats. Where none starts in the section, the
    /// camera makes eased moves instead, each on a bar line, at least one every four bars.
    /// Mutations: the rate not scaled fails the draws; the length not held to the shortest
    /// fails the cuts; the opening's move not made fails the moves.
    @Test func anOpeningCutsRarelyAndMovesInstead() {
        let seeds = UInt32(1)...16
        let started = { (opening: Bool) in
            seeds.filter { Self.first($0, opening: opening).started.first?.beat == 0 }
        }
        #expect(started(false).count == seeds.count)
        #expect(started(true).count <= seeds.count / 2, "\(started(true))")
        for seed in seeds {
            let run = Self.first(seed, opening: true)
            #expect(
                run.cuts.allSatisfy { cut in
                    run.started.contains { cut >= $0.beat && cut < $0.beat + 16 }
                }, "seed \(seed): cuts at \(run.cuts), started \(run.started)")
        }
        let still = seeds.filter { Self.first($0, opening: true).started.isEmpty }
        #expect(still.count >= seeds.count / 4, "\(still)")
        for seed in still {
            let eases = Self.first(seed, opening: true).eases
            #expect(eases.count >= 4, "seed \(seed): eases at \(eases)")
            #expect(
                eases.allSatisfy { abs($0 / 4 - ($0 / 4).rounded()) < 0.01 },
                "seed \(seed): eases at \(eases)")
        }
    }

    /// An opening's build counts back in eased moves along the line of sight, a bar each,
    /// where the row's jumps are a bar apart (24, 20 and 16 beats before the drop), and holds
    /// its last three bars: it cuts nothing. Mutation: the build's jumps not eased in an
    /// opening fails.
    @Test func anOpeningsBuildEasesAndHoldsItsLastBars() {
        let run = CameraLeadTests.run(
            beats: 64, opening: 1000, moment: CameraLeadTests.build(drop: 64, from: 40))
        #expect(!run.cuts.contains { $0 >= 40 }, "cuts at \(run.cuts)")
        let eases = run.eases.filter { $0 >= 40 }
        #expect(CameraLeadTests.near(eases, [40, 44, 48], within: 0.1), "eases at \(eases)")
        #expect(!run.tweening.contains { $0 >= 53 }, "a move in the last bars")
    }

    /// A move ends by the opening's end, a beat to spare: with a bar and a half left (bars of
    /// 2 s) it lasts a bar at most, and with less than a bar and a beat none starts. Mutation:
    /// the opening's end not read fails.
    @Test func aMoveEndsByTheOpeningsEnd() throws {
        for seed in UInt32(1)...8 {
            var cuts = CameraCuts(seed: seed)
            cuts.openingMove(CameraCuts.Moment(opening: 3))
            let tween = try #require(cuts.tween)
            #expect(tween.duration <= 2 + 1e-3, "seed \(seed): \(tween.duration) s")
            var late = CameraCuts(seed: seed)
            late.openingMove(CameraCuts.Moment(opening: 2.4))
            #expect(late.tween == nil)
        }
    }

    /// With 3 s to the first drop's preparation, a move of two bars of 2 s ends by its start and
    /// one of a bar is as drawn; with 1.5 s left none starts; and at Camera Pace 0 each keeps
    /// its length. Mutation: the move not fitted fails.
    @Test func anOpeningsMoveKeepsOutOfTheDropsPreparation() {
        func length(_ seed: UInt32, left: Float, pace: Float) -> Float? {
            var cuts = CameraCuts(seed: seed)
            cuts.timing = CameraCuts.Moment(
                formation: .torus, pace: pace, toPreparation: left, opening: 30)
            cuts.openingMove(cuts.timing)
            return cuts.tween?.duration
        }
        let seeds = UInt32(1)...16
        #expect(seeds.allSatisfy { [2, 3].contains(length($0, left: 3, pace: 4)) })
        #expect(seeds.contains { length($0, left: 3, pace: 4) == 3 })
        #expect(seeds.allSatisfy { length($0, left: 1.5, pace: 4) == nil })
        #expect(seeds.contains { length($0, left: 3, pace: 0) == 4 })
    }

    /// An opening's move, its length and its shot, draws from the opening's own stream: the
    /// cuts' next draws are the same as if it had made none (ADR 0428). Mutation: the length
    /// drawn from the cuts' stream (the draw before the swap moved after it) fails.
    @Test func anOpeningsMoveLeavesTheCutsStreamAlone() {
        for seed in UInt32(1)...8 {
            var moved = CameraCuts(seed: seed)
            moved.openingMove(CameraCuts.Moment(opening: 30))
            var still = CameraCuts(seed: seed)
            #expect(moved.tween != nil)
            for _ in 0..<4 { #expect(moved.random.next() == still.random.next(), "seed \(seed)") }
        }
    }

    /// The opening runs from the track's start to its map's first planned drop, or to the
    /// start of the silent stop that drop hits out of; a map with none, and no map or position,
    /// has none. Mutations: the drop not read fails; the stop not read fails.
    @Test func theOpeningEndsAtTheFirstPlannedDrop() throws {
        let plan = SongPlan(map: SongPlanTests.dropMap, families: [], phraseBeats: 16)
        let first = plan.events.first { $0.isDrop }
        let drop = try #require(first?.seconds)
        let left = try #require(OpeningMoves.left(at: 10, plan: plan))
        #expect(abs(Double(left) - (drop - 10)) < 1e-3, "\(left)")
        #expect(OpeningMoves.left(at: drop - 0.1, plan: plan) != nil)
        #expect(OpeningMoves.left(at: drop, plan: plan) == nil)
        #expect(OpeningMoves.left(at: 110, plan: plan) == nil)
        #expect(OpeningMoves.left(at: nil, plan: plan) == nil)
        #expect(OpeningMoves.left(at: 10, plan: nil) == nil)
        let calm = SongPlanTests.map(
            duration: 120, [SongPlanTests.Part(start: 0, kind: .main, intensity: 0.3)],
            calm: 0.8)
        let none = SongPlan(map: calm, families: [], phraseBeats: 16)
        #expect(OpeningMoves.left(at: 10, plan: none) == nil)
        // A drop out of 4 s of silence that ends at 14.5 s: the opening ends as it starts.
        let stop = DeepMap.Moment(kind: .stop, seconds: 10.5, endSeconds: 14.5, confidence: 0.81)
        let stopped = SongPlan(
            map: DirectorDropTests.map(before: .main, at: 10.5, moments: [stop]), families: [],
            phraseBeats: 16)
        let toStop = try #require(OpeningMoves.left(at: 6, plan: stopped))
        #expect(abs(toStop - 4.5) < 1e-3, "\(toStop)")
        #expect(OpeningMoves.left(at: 11, plan: stopped) == nil)
    }
}
