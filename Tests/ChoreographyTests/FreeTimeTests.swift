import TestSupport
import Testing

@testable import Analysis
@testable import Choreography

/// The band on the free flock's time (ADR 0275): over the director's timeline on generated
/// tracks, the free looks and the cells look take their shares of the time the picture shows
/// and no stretch outlasts its cap.
@Suite(.largeStack) struct FreeTimeTests {
    static let fps = 30.0

    /// A run's shares and longest stretches.
    struct Run: CustomStringConvertible {
        var free: Float = 0
        var cells: Float = 0
        var longestFree: Float = 0
        var longestCells: Float = 0
        /// What the soft looks' rule scaled the band's aims by at the end (ADR 0426).
        var aimScale: Float = 1
        var description: String {
            "free \(free) cells \(cells) longest free \(longestFree) s, cells \(longestCells) s"
                + ", aims × \(aimScale)"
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
                features: features, occupancy: nil, dt: Float(dt),
                base: TuningValues().beforeSlowMingles)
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
        run.aimScale = director.looks.band.visits.aimScale
        return run
    }

    /// Calm, hard, a test pattern's sections and hard music with drops, 6 minutes each on two
    /// seeds: the free looks take 15 to 35% of each, on music that reads sharp that band
    /// times the soft looks' rule's factor on the aims (ADR 0426), the cells look 5 to 15% of at least half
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
                let band = FreeTime.share
                let scaled = band.lowerBound * run.aimScale...band.upperBound * run.aimScale
                #expect(scaled.contains(run.free), "\(name) \(seed): \(run)")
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

    /// A look must be shown its least hold before its share forces it out: 60 s of ribbons,
    /// then the shells 30 s hidden and 5 s shown, leaves the free looks over their aim, but the
    /// shells have held 5 s, not 35.
    @Test func hiddenTimeCountsTowardNoHold() {
        var band = FreeTime()
        for _ in 0..<60 { band.step(dt: 1, formation: .ribbons) }
        for _ in 0..<30 { band.step(dt: 1, formation: .shells, hidden: true) }
        for _ in 0..<5 { band.step(dt: 1, formation: .shells) }
        #expect(!band.outOfAim, "held \(band.held) s")
    }

    /// Looks that held each formation of `spans` its seconds in turn, with the track `length`
    /// seconds long when given.
    static func looks(_ spans: [(Formation, Int)], length: Float? = nil) -> LookDirector {
        var looks = LookDirector()
        var random = SeededRandom(seed: 1)
        looks.trackLength = length
        for (formation, seconds) in spans {
            var base = TuningValues()
            base[.formation] = Double(Formation.allCases.firstIndex(of: formation)!)
            _ = looks.hold(LookFrame.fixedLook(base), over: 1, random: &random)
            for _ in 0..<seconds { looks.step(dt: 1) }
        }
        return looks
    }

    /// The share of 400 changes for the free flock's share from `looks` that pick `picked`.
    static func share(of picked: Set<Formation>, from looks: LookDirector) -> Float {
        var count = 0
        for seed in UInt32(1)...400 {
            var next = looks
            var random = SeededRandom(seed: seed)
            next.change(
                .share, traits: .neutral, fixed: nil, over: 1, random: &random)
            if picked.contains(next.look.formation) { count += 1 }
        }
        return Float(count) / 400
    }

    /// With the free looks' share in its aim and no cells yet, the cells look is at least half
    /// of the next picks: four times its weight among twenty formations was one pick in six,
    /// and four of the corpus's thirty tracks got no cells at all.
    @Test func aShortCellsShareIsHalfThePicks() {
        let looks = Self.looks([(.sphere, 60), (.ribbons, 15)])
        let cells = Self.share(of: [.cells], from: looks)
        #expect(cells >= 0.45, "cells \(cells) of the picks")
    }

    /// With the other free looks past their part of the free looks' aim and no cells yet, a
    /// pick leaves them out: they fill the aim's room before the cells look can take it.
    @Test func theOtherFreeLooksLeaveTheCellsTheirRoom() {
        let looks = Self.looks([(.sphere, 55), (.ribbons, 25)])
        let others = Self.share(of: Formation.free.subtracting([.cells]), from: looks)
        #expect(others == 0, "the other free looks were \(others) of the picks")
    }

    /// On a track under three minutes a cells showing alone takes the cells look past its
    /// aim, so it never comes and no change is forced for its share; on a ten-minute track it
    /// does. On the corpus, tracks of 100 to 137 s had 17 to 26% cells.
    @Test(arguments: [(Float(150), false), (600, true)])
    func aShowingTooLongForTheTrackNeverComes(length: Float, comes: Bool) {
        let looks = Self.looks([(.sphere, 60), (.ribbons, 15)], length: length)
        let cells = Self.share(of: [.cells], from: looks)
        #expect(comes ? cells > 0 : cells == 0, "\(length) s: cells \(cells) of the picks")
        // The free looks' share in its aim, a quarter, and a sphere held 20 s.
        let held = Self.looks([(.sphere, 40), (.ribbons, 20), (.sphere, 20)], length: length)
        #expect(held.band.outOfAim == comes, "\(length) s")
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
