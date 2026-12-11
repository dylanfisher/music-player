import Testing

@testable import Analysis
@testable import Choreography

/// The band on the free flock's time (ADR 0275): over the director's timeline on generated
/// tracks, the free looks and the cells look take their shares and no stretch outlasts its cap.
@Suite struct FreeTimeTests {
    static let fps = 30.0

    /// A run's shares and longest stretches.
    struct Run: CustomStringConvertible {
        var free: Float = 0
        var cells: Float = 0
        var longestFree: Float = 0
        var longestCells: Float = 0
        var description: String {
            "free \(free) cells \(cells) longest free \(longestFree) s, cells \(longestCells) s"
        }
    }

    /// The director over `seconds` of `source`, from `seed`.
    static func run(_ seconds: Double, seed: UInt32, _ source: (Double) -> LiveFeatures) -> Run {
        var director = Director()
        director.startTrack(nil, seed: seed)
        var shaping = AudioShaping()
        let dt = 1 / fps
        var run = Run()
        var free: Float = 0
        var cells: Float = 0
        for index in 0..<Int(seconds * fps) {
            let features = shaping.features(
                live: source(Double(index) * dt), mode: .live, smoothingSeconds: 0.3, dt: dt)
            _ = director.step(
                features: features, occupancy: nil, dt: Float(dt), base: TuningValues())
            let formation = director.looks.look.formation
            free = Formation.free.contains(formation) ? free + Float(dt) : 0
            cells = formation == .cells ? cells + Float(dt) : 0
            run.free += Formation.free.contains(formation) ? Float(dt) : 0
            run.cells += formation == .cells ? Float(dt) : 0
            run.longestFree = max(run.longestFree, free)
            run.longestCells = max(run.longestCells, cells)
        }
        run.free /= Float(seconds)
        run.cells /= Float(seconds)
        return run
    }

    /// Calm, hard, a test pattern's sections and hard music with drops, 6 minutes each on two
    /// seeds: the free looks take 15 to 35% of each, the cells look 5 to 15% of at least half
    /// of them and no more than 15% of any, no free stretch passes 60 s and no cells
    /// stretch 45 s.
    @Test func theFreeLooksAndTheCellsKeepToTheirBands() {
        let tracks: [(String, (Double) -> LiveFeatures)] = [
            ("ambient", DirectorTests.ambient), ("hard", DirectorTests.hard),
            ("pattern", DirectorTests.pattern),
            ("drops", { DirectorTests.hardWithDrops($0, cycle: 64) }),
        ]
        var withCells = 0
        var count = 0
        for (name, source) in tracks {
            for seed in [UInt32(3), 8] {
                let run = Self.run(360, seed: seed, source)
                count += 1
                #expect(FreeTime.share.contains(run.free), "\(name) \(seed): \(run)")
                #expect(run.cells <= FreeTime.cellsShare.upperBound, "\(name) \(seed): \(run)")
                #expect(run.longestFree <= FreeTime.longest, "\(name) \(seed): \(run)")
                #expect(run.longestCells <= FreeTime.cellsLongest, "\(name) \(seed): \(run)")
                if FreeTime.cellsShare.contains(run.cells) { withCells += 1 }
            }
        }
        #expect(withCells * 2 >= count, "\(withCells) of \(count) runs had their cells share")
    }
}
