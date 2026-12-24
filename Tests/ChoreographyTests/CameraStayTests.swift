import Testing

@testable import Analysis
@testable import Choreography

/// After a run of cuts, a stay (ADR 0428): the run, the stay's bars, its wait for a shape with
/// a hard edge, the camera held through it, and the director's look held on such a shape.
@Suite(.largeStack) struct CameraStayTests {
    /// Ten cuts in 8 bars make a run and nine don't; a stay holds 8 bars, waiting up to 2 for a
    /// look with an edge and counting its bars from one, or holding the camera the rest of its
    /// bars without. Mutations: the run's count not read fails; the edge not waited for fails.
    @Test func aRunStartsAStayOfEightBars() {
        let bar: Float = 2
        var stay = CameraStay()
        for _ in 0..<9 {
            stay.cut()
            stay.step(dt: 1, barSeconds: bar, edge: false)
        }
        stay.begin()
        #expect(!stay.isOn)
        stay.cut()
        stay.begin()
        #expect(stay.wantsEdge && !stay.holdsLook)
        var held: Float = 0
        while stay.isOn {
            stay.step(dt: 0.1, barSeconds: bar, edge: held >= 2)
            held += 0.1
            if held < 2 { #expect(stay.wantsEdge) }
        }
        // 2 s waiting, then 8 bars from the edge.
        #expect(abs(held - (2 + CameraStay.stayBars * bar)) < 0.15, "\(held)")
        #expect(abs((stay.ended ?? 0) - held) < 0.15)
        for _ in 0..<10 { stay.cut() }
        stay.begin()
        held = 0
        while stay.isOn {
            stay.step(dt: 0.1, barSeconds: bar, edge: false)
            held += 0.1
        }
        #expect(abs(held - CameraStay.stayBars * bar) < 0.15, "\(held)")
    }

    /// A shape seen from outside has an edge; a free look, the sheets or any shape seen from
    /// inside, and the tunnel, flown through, don't.
    @Test func aShapeFromOutsideHasAnEdge() {
        var look = Look.start
        look.formation = .torusKnot
        look.camera = .orbit
        #expect(CameraStay.hasEdge(look))
        look.camera = .inside
        #expect(!CameraStay.hasEdge(look))
        #expect(CameraStay.hasEdge(.sphere) && CameraStay.hasEdge(.lattice))
        #expect(!CameraStay.hasEdge(.vortex) && !CameraStay.hasEdge(.cells))
        #expect(!CameraStay.hasEdge(.tunnel) && !CameraStay.hasEdge(.director))
    }

    /// Over 256 beats of hard music at the rate of 1 on 8 seeds, every run of cuts is followed
    /// by a stay, and no cut and no new move comes while one holds. Mutation: the stay not
    /// waited out as rule 8's moments are fails.
    @Test func noCutOrMoveInAStay() {
        var stays = 0
        for seed in UInt32(1)...8 {
            var cuts = CameraCuts(seed: seed)
            let dt: Float = 1 / 60
            for index in 0..<(256 * 30) {
                let (beat, into) = index.quotientAndRemainder(dividingBy: 30)
                let heard = into == 0
                let staying = cuts.stay.isOn
                let tween = cuts.tween
                let frame = cuts.step(
                    dt: dt,
                    moment: CameraCuts.Moment(
                        beatBegan: heard, barLine: heard && beat % 4 == 0,
                        downbeat: heard && beat % 16 == 0, sectionStart: heard && beat % 64 == 0,
                        hardness: 0.9, calm: 0.1, beatSeconds: 0.5, beats: beat),
                    rate: 1)
                if !staying, cuts.stay.isOn { stays += 1 }
                if staying {
                    #expect(!frame.cut, "seed \(seed): a cut in a stay at beat \(beat)")
                    let began = tween == nil && cuts.tween.map { $0.elapsed <= dt * 1.01 } == true
                    #expect(!began, "seed \(seed): a move in a stay at beat \(beat)")
                }
            }
        }
        #expect(stays >= 4, "\(stays) stays")
    }

    /// The director on the test pattern, live: a stay begun on a look with no edge, 40 s in,
    /// changes to a look with an edge on a bar's downbeat, for the free flock's share, within
    /// three bars, on most seeds (a takeover or a burst can come first); and while the stay
    /// holds, no change for the share comes. Mutation: the look not changed for the stay
    /// fails. Run with A cast for each track off (the default) and on; off, the change draws
    /// among every look with an edge (`Director.edgeChoices`); `?? []` for `?? Formation.picks`
    /// there fails the cast off.
    @Test(arguments: [false, true]) func theDirectorStaysOnAShapeWithAnEdge(cast: Bool) async {
        typealias Result = (changed: Bool, held: Bool)
        // A burst's look still mingling in puts the stay's own change off, and a
        // section's blend lets none begin (ADR 0552, 0553).
        let base = {
            var base = cast ? TrackCastTests.casting() : TuningValues()
            base[.lookBlend] = 0
            return base
        }()
        let results = await withTaskGroup(of: Result.self) { group in
            for seed in UInt32(1)...6 {
                group.addTask {
                    var director = Director()
                    director.startTrack(nil, seed: seed)
                    var shaping = AudioShaping()
                    let dt = 1.0 / 30
                    var result: Result = (false, true)
                    var begun: Double?
                    for index in 0..<Int(60 / dt) {
                        let time = Double(index) * dt
                        let features = shaping.features(
                            live: DirectorTests.pattern(time), mode: .live,
                            smoothingSeconds: 0.3, dt: dt)
                        let (changes, holds) = (
                            director.looks.changes, director.cuts.stay.holdsLook
                        )
                        _ = director.step(
                            features: features, occupancy: nil, dt: Float(dt), base: base)
                        let changed = director.looks.changes != changes
                        if let begun, changed, director.looks.lastReason == .share {
                            let bars = Double(director.clock.beatSeconds) * 12
                            if time - begun <= bars, CameraStay.hasEdge(director.looks.look) {
                                result.changed = true
                            }
                            if holds { result.held = false }
                        }
                        if begun == nil, time > 40, !director.holdsLook,
                            director.looks.mingle == nil,
                            !CameraStay.hasEdge(director.looks.look)
                        {
                            for _ in 0..<CameraStay.runCuts { director.cuts.stay.cut() }
                            director.cuts.stay.begin()
                            begun = time
                        }
                    }
                    return result
                }
            }
            return await group.reduce(into: [Result]()) { $0.append($1) }
        }
        #expect(results.allSatisfy { $0.held }, "\(results)")
        #expect(results.filter { $0.changed }.count >= 4, "\(results)")
    }

    /// With the panel fixing the formation, a stay holds the camera only: the director on hard
    /// techno with the sphere fixed shows the same looks, at the same times, with a stay begun
    /// 58 s in, before two of its changes, as with none ever. Held, the look skipped the stay's changes and every later draw
    /// turned, onto orbs that collapsed the flock in `hardTechnoStaysTightWithoutCollapsing`.
    /// Mutation: the look held under a fixed formation fails.
    @Test func aFixedFormationsStayHoldsNoLook() {
        // Without a start, every stay is cleared as it begins.
        func looks(stayAt start: Double?) -> (changes: [String], held: Bool) {
            var director = Director()
            var base = TuningValues()
            base[.formation] = Double(Formation.allCases.firstIndex(of: .sphere)!)
            var shaping = AudioShaping()
            let dt = 1.0 / 30
            var result: (changes: [String], held: Bool) = ([], false)
            for index in 0..<Int(85 / dt) {
                let time = Double(index) * dt
                if start == nil { director.cuts.stay = CameraStay() }
                if let start, index == Int(start / dt) {
                    for _ in 0..<CameraStay.runCuts { director.cuts.stay.cut() }
                    director.cuts.stay.begin()
                }
                let features = shaping.features(
                    live: DirectorTests.hard(time), mode: .live, smoothingSeconds: 0.3, dt: dt)
                let changes = director.looks.changes
                _ = director.step(features: features, occupancy: nil, dt: Float(dt), base: base)
                if director.cuts.stay.holdsLook { result.held = true }
                if director.looks.changes != changes {
                    result.changes.append("\(index) \(director.looks.look)")
                }
            }
            return result
        }
        let without = looks(stayAt: nil)
        let with = looks(stayAt: 58)
        #expect(with.held)
        #expect(without.changes.count >= 4)
        #expect(with.changes == without.changes)
    }
}
