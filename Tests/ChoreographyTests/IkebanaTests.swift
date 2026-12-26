import Foundation
import Testing
import simd

@testable import Choreography

/// Compositions off centre (ADR 0523): some looks, by the track's seed and likelier on calm
/// music, hold the body at a drawn place on the frame, no two alike, eased in and out and gone
/// before a drop; at Ikebana 0 nothing changes.
@Suite(.largeStack) struct IkebanaTests {
    static let dt: Float = 1.0 / 30
    static let beat: Float = 0.5

    static func moment(
        _ change: Int, seed: UInt32 = 3, suit: Float = 1, outside: Float = 1,
        toDrop: Float = .infinity, drops: Bool = false
    ) -> Ikebana.Moment {
        Ikebana.Moment(
            changes: change, seed: seed, suit: suit, outside: outside, toDrop: toDrop,
            drops: drops, beat: beat)
    }

    /// The showings drawn over 20 changes of look on each of 40 tracks.
    static func draws(suit: Float) -> [Ikebana.Drawn] {
        var draws: [Ikebana.Drawn] = []
        for seed in UInt32(1)...40 {
            var showing = Ikebana()
            for change in 1...20 {
                for step in 0..<20 {
                    showing.step(
                        moment(change, seed: seed, suit: suit), lever: 1, dt: step == 0 ? 0 : 1)
                }
                if showing.stage == .holding { draws.append(showing.active) }
            }
        }
        return draws
    }

    /// Showings come at their chance, likelier where the music suits them, and their places
    /// cover every side of the frame and every size, some with nothing pared back.
    @Test func showingsDrawEverySideAndSize() {
        let (least, draws) = (Self.draws(suit: 0), Self.draws(suit: 1))
        #expect(abs(Float(least.count) / 800 - Ikebana.chances.lowerBound) < 0.05)
        #expect(abs(Float(draws.count) / 800 - Ikebana.chances.upperBound) < 0.05)
        let sides = draws.map { Int((atan2($0.place.way.y, $0.place.way.x) + .pi) / (.pi / 4)) }
        let counts = (0..<8).map { side in sides.filter { $0 == side }.count }
        // None is favored: an even draw puts about 30 of 240 in each eighth.
        #expect(counts.allSatisfy { $0 > draws.count / 20 && $0 < draws.count / 4 }, "\(counts)")
        #expect(draws.contains { $0.place.fill < 0.5 } && draws.contains { $0.place.fill > 1.4 })
        let whole = Float(draws.filter { $0.pare == 0 }.count) / Float(draws.count)
        #expect(abs(whole - (1 - Ikebana.pareChance)) < 0.12, "\(whole)")
    }

    /// Any place is off the center by over a quarter of the way to the frame's edge and keeps
    /// the body's middle in the frame, and at least half of the way across stays empty of the
    /// flock's bulk, which lies within 0.7 of its reach.
    @Test func everyPlaceIsOffCentreWithRoomAcross() {
        for draw in Self.draws(suit: 1) {
            for aspect: Float in [1, 16.0 / 9] {
                let place = draw.place
                let edge = min(
                    aspect / max(abs(place.way.x), 1e-3), 1 / max(abs(place.way.y), 1e-3))
                let at = simd_length(
                    place.aim(aspect: aspect, fill: place.fill) * SIMD2(aspect, 1))
                #expect(at > 0.25 * edge && at < 0.96 * edge, "\(place)")
                #expect(0.7 * place.fill - at < 0.55 * edge, "\(place)")
            }
        }
    }

    /// A showing holds one place while it is in, however the look's own drift goes, moves in
    /// and out no faster than its ease, waits for the last to go before the next, and is gone
    /// a bar before a drop.
    @Test func aShowingHoldsEasesAndGoesBeforeADrop() {
        var showing = Ikebana()
        showing.always = true
        var (last, steepest): (Float, Float) = (0, 0)
        var places: [Ikebana.Placement] = []
        for index in 0..<Int(240 / Self.dt) {
            let seconds = Float(index) * Self.dt
            showing.step(Self.moment(Int(seconds / 40)), lever: 1, dt: Self.dt)
            steepest = max(steepest, abs(showing.share - last))
            if last > 0, showing.share > 0 {
                #expect(places.last == showing.active.place, "a place moved while in")
            } else if showing.share > 0 {
                places.append(showing.active.place)
            }
            last = showing.share
        }
        #expect(places.count == 6 && Set(places.map(\.fill)).count == 6, "\(places)")
        #expect(steepest <= 1.5 * Self.dt / Ikebana.leastSeconds + 1e-5, "\(steepest)")
        var before = Ikebana()
        before.always = true
        var most: Float = 0
        for index in 0..<Int(60 / Self.dt) {
            let left = 60 - Float(index) * Self.dt
            before.step(Self.moment(1, toDrop: left), lever: 1, dt: Self.dt)
            most = max(most, before.share)
            if left < 1.9 { #expect(before.share == 0, "\(left) s before the drop") }
        }
        #expect(most == 1)
    }

    /// No showing starts on a view from inside, and one that is in goes as the view goes in.
    @Test func aViewFromInsideHasNone() {
        var showing = Ikebana()
        showing.always = true
        for _ in 0..<600 { showing.step(Self.moment(1, outside: 0.3), lever: 1, dt: Self.dt) }
        #expect(showing.share == 0 && !showing.holds)
        for _ in 0..<600 { showing.step(Self.moment(2), lever: 1, dt: Self.dt) }
        #expect(showing.share == 1)
        for _ in 0..<600 { showing.step(Self.moment(2, outside: 0.3), lever: 1, dt: Self.dt) }
        #expect(showing.share == 0)
    }

    /// Through the rig: a whole place puts the body's center where it was drawn and frames the
    /// measured reach at its size, whatever the look's distance and the lead's aim; from
    /// inside it does nothing.
    @Test func theRigPlacesTheBody() {
        var inputs = CameraRig.Inputs()
        inputs.fieldOfView = 1
        inputs.floor.follow(0.8, dt: 1)
        inputs.body.aim = SIMD2(0.2, 0.1)
        inputs.body.place = Ikebana.Placement(share: 1, way: SIMD2(0, -1), fill: 0.5, off: 0.5)
        var rig = CameraRig()
        let pose = rig.step(inputs)
        let place = inputs.body.place.aim(aspect: inputs.aspect, fill: 0.5)
        #expect(simd_distance(pose.aim, place) < 1e-5 && pose.aim.y < -0.3)
        let half = tan(asin(0.8 / pose.floored)) / tan(0.5)
        #expect(abs(half - 0.5) < 1e-3, "\(half)")
        inputs.shape.within = 1
        var inside = CameraRig()
        let within = inside.step(inputs)
        inputs.body.place = Ikebana.Placement()
        var plain = CameraRig()
        #expect(within.viewProjection == plain.step(inputs).viewProjection)
    }

    /// Through the director on calm music: a showing comes within ten minutes on one of the
    /// first tracks, and with the lever at 0 every frame is as it was with it at 1 until then.
    @Test func atZeroNothingChanges() throws {
        func run(_ lever: Double, seed: UInt32) -> [Direction] {
            var base = TuningValues()
            base[.ikebana] = lever
            return DirectorTests.run(
                seconds: 240, base: base, director: Director(seed: seed),
                source: DirectorTests.ambient
            ).map(\.direction)
        }
        let found = (UInt32(1)...8).lazy.map { ($0, run(1, seed: $0)) }.first {
            $0.1.contains { $0.ikebana == 1 }
        }
        let (seed, on) = try #require(found)
        let off = run(0, seed: seed)
        #expect(off.allSatisfy { $0.ikebana == 0 && $0.body.place == Ikebana.Placement() })
        let first = try #require(on.firstIndex { $0.ikebana > 0 })
        #expect(first > 0 && zip(on[..<first], off[..<first]).allSatisfy { $0 == $1 })
    }

    /// A whole showing on music `calm` takes `direction` as `apply` does.
    static func applied(_ calm: Float, _ direction: Direction) -> Direction {
        var showing = Ikebana()
        showing.always = true
        var moment = moment(1)
        moment.calm = calm
        for _ in 0..<600 { showing.step(moment, lever: 1, dt: dt) }
        var applied = direction
        showing.apply(to: &applied)
        return applied
    }

    /// A showing leaves the light to the camera, which dims a body it stands far from once, and
    /// never to nothing.
    @Test func aSmallBodyIsDimmedOnceAndNeverAway() {
        let direction = Direction(base: TuningValues())
        #expect(Self.applied(0, direction).light == direction.light)
        #expect(CameraFloor.light(look: 1.5, floored: 3.1) == CameraFloor.leastLight)
        #expect(CameraFloor.light(look: 1.5, floored: 1.8) < 0.7)
    }

    /// On music that isn't calm a showing slows and quiets the flock, whose hits keep their
    /// pace, so its body has edges; calm music's motion is left as it is.
    @Test func aShowingGathersTheFlockOnMusicThatIsntCalm() {
        let plain = Direction(base: TuningValues())
        let (calm, medium) = (Self.applied(1, plain), Self.applied(0, plain))
        #expect(calm.topSpeed == plain.topSpeed && calm.accentPace == plain.accentPace)
        #expect(calm.ambience == plain.ambience && calm.spread == plain.spread)
        #expect(medium.topSpeed < plain.topSpeed && medium.forceScale < plain.forceScale)
        #expect(
            abs(medium.topSpeed * (1 + medium.accentPace.x) - plain.topSpeed)
                < 1e-3 * plain.topSpeed)
        #expect(medium.ambience.settle == Ikebana.settle && medium.spread >= Ikebana.spread)
    }

    /// A figure takes a part of the growth, drawn a showing, and any other look all of it.
    @Test func aFigureTakesAShareOfTheGrowth() {
        var figure = LookShape()
        figure.shapes = ShapeMix(.torusKnot)
        #expect(Ikebana.figured(0.3, figure) == 0.3 && Ikebana.figured(0.3, LookShape()) == 1)
    }

    /// Some showings, not all, set a small second mass across the frame's center from the body,
    /// and it stays where it came in as the camera turns.
    @Test func aSecondMassLiesAcrossFromTheBody() {
        var random = SeededRandom(seed: 9)
        let way = SIMD2<Float>(0.6, 0.8)
        let seconds = (0..<400).map { _ in
            BodyGrowth.SecondMass.drawn(&random, against: way)
        }.filter { $0.share > 0 }
        #expect(abs(Float(seconds.count) / 400 - BodyGrowth.SecondMass.chance) < 0.08)
        #expect(seconds.allSatisfy { simd_dot(SIMD2($0.from.x, $0.from.y), way) < -0.5 })
        #expect(seconds.allSatisfy { $0.share < 1 - CameraFloor.reachShare })
        var target = Ikebana.Placement(share: 1, way: way, fill: 1, off: 0)
        target.growth.second = seconds[0]
        let turned = simd_float3x3(SIMD3(0, 0, -1), SIMD3(0, 1, 0), SIMD3(1, 0, 0))
        var shown = Ikebana.Placement.follow(.init(), toward: target, by: 0.1, facing: turned)
        #expect(shown.growth.second.at == turned * seconds[0].from)
        shown = .follow(shown, toward: target, by: 0.1, facing: matrix_identity_float3x3)
        #expect(shown.growth.second.at == turned * seconds[0].from)
    }

    /// A composition's body lengthens through a part and more through a build, and falls back
    /// and hangs down in the breakdown after, slowly, by the map's sections and live by the
    /// intensity and the cues; through the director the growth's length is the course's.
    @Test func theBodyLengthensInABuildAndFallsBackInABreakdown() {
        let plan = SongPlan(
            map: SongPlanTests.map(
                duration: 120,
                [
                    SongPlanTests.Part(start: 0, kind: .main, intensity: 0.4),
                    SongPlanTests.Part(start: 40, kind: .build, intensity: 0.6),
                    SongPlanTests.Part(start: 80, kind: .breakdown, intensity: 0.2),
                ]), families: [], phraseBeats: 16)
        for mapped in [true, false] {
            var course = GrowthCourse()
            var (lengths, droops, fastest): ([Float], [Float], Float) = ([], [], 0)
            for index in 0..<Int(120 / Self.dt) {
                let seconds = Double(Float(index) * Self.dt)
                let was = course.shown
                course.step(
                    toward: GrowthCourse.target(
                        plan: mapped ? plan : nil, position: mapped ? seconds : nil,
                        live: Float(min(seconds / 80, 1)), isBreakdown: seconds >= 80),
                    beat: Self.beat, dt: Self.dt)
                fastest = max(fastest, simd_length(course.shown - was) / Self.dt)
                if index % Int(10 / Self.dt) == 0 {
                    lengths.append(course.shown.x)
                    droops.append(course.shown.y)
                }
            }
            #expect(lengths[7] > lengths[3] && lengths[8] > 1.4 * lengths[1], "\(lengths)")
            #expect(lengths[11] < 0.6 * lengths[8], "\(lengths)")
            #expect(droops[8] < 0.05 && droops[11] > 0.3, "\(droops)")
            // From one end to the other in no less than 3 s: a hit moves nothing.
            #expect(fastest < 0.35, "\(fastest) a second")
        }
        var showing = Ikebana()
        showing.always = true
        var lengths: [Float] = []
        for index in 0..<Int(60 / Self.dt) {
            var moment = Self.moment(1)
            moment.growth = index < Int(30 / Self.dt) ? SIMD2(1.4, 0) : SIMD2(0.55, 0.4)
            showing.step(moment, lever: 1, dt: Self.dt)
            var direction = Direction(base: TuningValues())
            showing.apply(to: &direction)
            lengths.append(direction.body.place.growth.length)
        }
        #expect(lengths.last! < 0.5 * lengths[Int(29 / Self.dt)])
    }

    /// A free form's look grows its body its own way from the showing's start: the ribbons'
    /// long, the vortex's flat, the shells' hollow, the field's as drawn. Fails if the look's
    /// formation never reaches the growth.
    @Test func aFreeFormGrowsItsBodyItsOwnWay() {
        func growth(_ formation: Formation) -> BodyGrowth {
            var showing = Ikebana()
            showing.always = true
            var moment = Self.moment(1)
            moment.formation = formation
            for _ in 0..<60 { showing.step(moment, lever: 1, dt: Self.dt) }
            var direction = Direction(base: TuningValues())
            showing.apply(to: &direction)
            return direction.body.place.growth
        }
        #expect(growth(.ribbons).run > 0 && growth(.vortex).run < 0)
        #expect(growth(.shells).hollow == 1)
        #expect(growth(.field).run == 0 && growth(.field).hollow == 0)
    }
}
