import Testing

@testable import Analysis
@testable import Choreography

/// The band on the free flock's time (ADR 0275): over the director's timeline on generated
/// tracks, the free looks and the cells look take their shares of the time the picture shows
/// and no stretch outlasts its cap.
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
        var shown: Float = 0
        for index in 0..<Int(seconds * fps) {
            let features = shaping.features(
                live: source(Double(index) * dt), mode: .live, smoothingSeconds: 0.3, dt: dt)
            _ = director.step(
                features: features, occupancy: nil, dt: Float(dt), base: TuningValues())
            // What a macro-event or a field takeover hides counts toward neither, as the band
            // counts it.
            if director.takenOver { continue }
            shown += Float(dt)
            let formation = director.looks.look.formation
            free = Formation.free.contains(formation) ? free + Float(dt) : 0
            cells = formation == .cells ? cells + Float(dt) : 0
            run.free += Formation.free.contains(formation) ? Float(dt) : 0
            run.cells += formation == .cells ? Float(dt) : 0
            run.longestFree = max(run.longestFree, free)
            run.longestCells = max(run.longestCells, cells)
        }
        run.free /= shown
        run.cells /= shown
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

    /// With the panel holding a formation on a calm track, the shares never move, so the calm
    /// drift keeps to its own hold and changes the axes the panel leaves: where a band out of
    /// its aim forced every drift to a formation the panel then held, the drift came every
    /// fade and changed nothing, and the palette, the camera, the law and the orbs' arrangement
    /// stopped varying.
    @Test(arguments: [Formation.shells, .sphere])
    func aFixedFormationLeavesTheCalmDriftItsOtherAxes(formation: Formation) {
        var base = TuningValues()
        base[.formation] = Double(Formation.allCases.firstIndex(of: formation)!)
        var director = Director()
        director.startTrack(nil, seed: 3)
        var shaping = AudioShaping()
        let dt = 1 / Self.fps
        var last = director.looks.look
        var since = director.sinceLook
        var (changes, unchanged) = (0, 0)
        for index in 0..<Int(360 * Self.fps) {
            let features = shaping.features(
                live: DirectorTests.ambient(Double(index) * dt), mode: .live,
                smoothingSeconds: 0.3, dt: dt)
            _ = director.step(features: features, occupancy: nil, dt: Float(dt), base: base)
            let look = director.looks.look
            #expect(look.formation == formation)
            // A change of look starts the time since the last over.
            if Double(index) * dt >= 60, director.sinceLook < since {
                if look == last { unchanged += 1 } else { changes += 1 }
            }
            (last, since) = (look, director.sinceLook)
        }
        #expect(
            unchanged <= 1 && changes >= 2,
            "after 60 s, \(changes) changes of look, \(unchanged) that changed nothing")
    }

    /// Time a macro-event or a field takeover hides counts toward no share and no stretch:
    /// 50 s of a sphere, then a free look 40 s hidden and 10 s shown, is a free share of a
    /// sixth and a stretch of 10 s.
    @Test func hiddenTimeCountsTowardNoShareOrStretch() {
        var band = FreeTime()
        for _ in 0..<50 { band.step(dt: 1, formation: .sphere) }
        for _ in 0..<40 { band.step(dt: 1, formation: .shells, hidden: true) }
        for _ in 0..<10 { band.step(dt: 1, formation: .shells) }
        #expect(
            band.freeStretch == 10 && band.freeShare == 1.0 / 6,
            "stretch \(band.freeStretch) s, share \(band.freeShare ?? -1)")
    }

    /// On ambient music the beat clock never locks, so its beat is 120 BPM's while a phrase of
    /// its counted beats runs over twice as long: the look-ahead for a stretch's cap is the
    /// last phrase as it ran, and over 10 minutes no free stretch passes 60 s nor a cells
    /// stretch 45 s.
    @Test(arguments: [UInt32(8), 9])
    func aStretchEndsBeforeItsCapWhenPhrasesRunLong(seed: UInt32) {
        let run = Self.run(600, seed: seed, DirectorTests.ambient)
        #expect(
            run.longestFree <= FreeTime.longest && run.longestCells <= FreeTime.cellsLongest,
            "\(run)")
    }
}
