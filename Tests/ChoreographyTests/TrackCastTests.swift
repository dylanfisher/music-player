import Foundation
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography

/// A track's cast (rule 15, 99u2): what it holds, its home hue, and the director keeping to
/// it over a track.
@Suite(.largeStack) struct TrackCastTests {
    typealias Traits = TrackCharacter.Traits

    static let calm = Traits(hardness: 0.05, pace: 0.2, drops: 0.1, calm: 0.85)
    static let hard = Traits(hardness: 0.9, pace: 0.8, drops: 0.6, calm: 0.05)
    static let seeds = UInt32(0)..<200

    /// The gap between two hues around the wheel, 0 to 0.5.
    static func gap(_ a: Float, _ b: Float) -> Float { abs(KeyHue.wrapped(a - b)) }

    /// `base` with the panel's A cast for each track on, which starts off.
    static func casting(_ base: TuningValues = TuningValues()) -> TuningValues {
        var base = base
        base[.trackCast] = 1
        return base
    }

    /// The cast is off until the panel's switch is on: the default is off, and with it off
    /// the director picks from every formation, palette and camera move and the key leads to
    /// its own hue; on keeps the looks inside the cast. Fails with the switch's default left
    /// on (`Tune.trackCast`'s `false` in `Tune.spec`).
    @Test func theCastIsOffByDefault() throws {
        #expect(TuningValues().isOn(.trackCast) == false)
        #expect(Tune.trackCast.defaultValue == 0)
        var director = Director(seed: 3)
        director.startTrack(nil, seed: 3)
        let off = TuningValues()
        let drawn = try #require(director.cast)
        #expect(director.castInUse(off) == nil)
        #expect(director.castInUse(Self.casting()) == drawn)
        // Off, over 40 changes of look the director shows a formation the cast doesn't hold
        // (the N key's own change, as the cast's looks are tested on below).
        var outside = false
        for _ in 0..<40 {
            director.nextLook(base: off)
            outside = outside || !drawn.formations.contains(director.looks.look.formation)
        }
        #expect(outside, "every look was of the cast")
    }

    /// Over 200 seeds of a calm, a neutral and a hard character every cast has 3 or 4
    /// formations, a free one besides the cells and one of the shape library's, a home palette
    /// that takes all its color from the base hue, two camera moves, one outside the flock,
    /// and nothing its character never gets, nor for a calm one a formation faster than its
    /// pace; and the casts differ. Fails without the shape library's draw in `TrackCast.init`,
    /// and without its `fast` check.
    @Test func everyCastHasAFieldAndAShapeAndTheCastsDiffer() {
        for traits in [Self.calm, .neutral, Self.hard] {
            var casts = Set<String>()
            var formations = Set<Formation>()
            for seed in Self.seeds {
                let cast = TrackCast(seed: seed, traits: traits, source: .sound)
                let all = cast.formations
                #expect((3...4).contains(all.count) && Set(all).count == all.count, "\(all)")
                #expect(all.contains { Formation.free.contains($0) && $0 != .cells }, "\(all)")
                #expect(all.contains { $0.isLibraryShape }, "\(all)")
                #expect(!all.contains(.takeover), "\(all)")
                #expect(cast.home.hueUse == .all && cast.home != cast.contrast)
                #expect(cast.cameras.count == 2 && cast.cameras.contains { $0 != .inside })
                if traits == Self.calm {
                    #expect(!all.contains(where: Formation.hard.contains), "\(all)")
                    // Nothing that outruns the slow trails' end speed (`Ambience`).
                    #expect(
                        !all.contains {
                            var look = Look.start
                            look.formation = $0
                            return LookShape.of(look).pace > 1
                        }, "\(all)")
                    #expect(![cast.home, cast.contrast].contains(where: Palette.hard.contains))
                }
                if traits == Self.hard {
                    #expect(!all.contains(where: Formation.calm.contains), "\(all)")
                }
                casts.insert(
                    "\(all.map(\.rawValue).sorted()) \(cast.home) \(cast.contrast) "
                        + "\(cast.cameras.map(\.rawValue).sorted())")
                formations.formUnion(all)
            }
            #expect(casts.count >= 180, "\(casts.count) casts of 200 seeds, \(traits)")
            #expect(formations.count >= 12, "\(formations)")
        }
    }

    /// The home hue follows the key through `PitchMap`: a key's hue on the circle of fifths
    /// places it in its arc, the same steps apart for every seed. Over 200 seeds a fast major
    /// character's home hues are in the warm arc and a slow minor one's in the cool, and more
    /// energy takes the hue toward red. Fails with the key placed by its pitch class
    /// (`Float($0) / 12` for `PitchMap.hue(ofClass: $0)` in `TrackCast.homeHue`).
    @Test func theHomeHueFollowsTheKeyThroughPitchMap() {
        let still = Traits(hardness: 0, pace: 0.5, drops: 0, calm: 0.5)
        let fastMajor = Traits(hardness: 0.5, pace: 0.9, drops: 0.3, calm: 0.1)
        let slowMinor = Traits(hardness: 0.1, pace: 0.1, drops: 0.1, calm: 0.7)
        for seed in Self.seeds {
            let cast = TrackCast(seed: seed, traits: still, source: .sound)
            let c = cast.homeHue(tonic: 0, minorness: 0)
            for tonic in 1..<12 {
                let step =
                    (PitchMap.hue(ofClass: tonic) - PitchMap.hue(ofClass: 0)) * TrackCast.keyArc
                #expect(
                    abs(KeyHue.wrapped(cast.homeHue(tonic: tonic, minorness: 0) - c) - step) < 1e-4)
            }
            let tonic = Int(seed % 12)
            let warm = TrackCast(seed: seed, traits: fastMajor, source: .sound)
            let cool = TrackCast(seed: seed, traits: slowMinor, source: .sound)
            #expect(Self.gap(warm.homeHue(tonic: tonic, minorness: 0), Colorist.warmHue) < 0.2)
            #expect(Self.gap(cool.homeHue(tonic: tonic, minorness: 1), Colorist.coolHue) < 0.2)
            let reds = [Float(0), 0.5, 1].map { hardness in
                var traits = still
                traits.hardness = hardness
                return Self.gap(
                    TrackCast(seed: seed, traits: traits, source: .sound).homeHue(
                        tonic: tonic, minorness: 0.5), 0)
            }
            #expect(reds[0] > reds[1] && reds[1] > reds[2], "\(reds)")
        }
    }

    /// 10 minutes of hard and of ambient music, stepped at 10 fps, change the look many times,
    /// every change but the N key's, a takeover's formation and its gather's camera inside
    /// the cast as it was then, and after the N key's
    /// the next change comes back into it. Fails with no cast given to the looks
    /// (`cast: nil` in `Director.changeLook`).
    @Test(arguments: [(UInt32(3), true), (8, false)])
    func tenMinutesKeepToTheCast(seed: UInt32, hard: Bool) throws {
        var director = Director(seed: seed)
        director.startTrack(nil, seed: seed)
        // The longer mingles leave fewer changes in ten minutes (ADR 0495).
        let base = Self.casting(TuningValues().beforeSlowMingles)
        let fps = 10.0
        var count = director.looks.changes
        var (changes, shown) = (0, Set<Formation>())
        var handed = false
        for index in 1...Int(600 * fps) {
            let time = Double(index) / fps
            if index == Int(300 * fps) {
                director.nextLook(base: base)
                count = director.looks.changes
                handed = true
            }
            _ = director.step(
                features: hard ? DirectorTests.hard(time) : DirectorTests.ambient(time),
                occupancy: nil, dt: Float(1 / fps), base: base)
            guard director.looks.changes != count else { continue }
            count = director.looks.changes
            let cast = try #require(director.cast)
            let look = director.looks.look
            // A burst's takeover is the director's event, not one of the cast's looks.
            #expect(
                look.formation == .takeover || cast.formations.contains(look.formation),
                "\(time) s: \(look.description)")
            // And its gather's orbit.
            #expect(
                director.looks.lastReason == .gather || cast.cameras.contains(look.camera),
                "\(time) s: \(look.description)")
            // The palette eases on its own; the one it eases to is the look's.
            #expect([cast.home, cast.contrast].contains(look.palette), "\(look.description)")
            changes += 1
            shown.insert(look.formation)
        }
        #expect(handed && changes >= 8 && shown.count >= 3, "\(changes) changes, \(shown)")
    }

    /// A mingle's two looks are both of the cast, on six seeds. Fails with no cast given to
    /// the looks (`cast: nil` in `Director.changeLook`).
    @Test func aMinglesTwoLooksAreOfTheCast() throws {
        let base = Self.casting(LookMingleTests.base())
        for seed: UInt32 in 1...6 {
            var director = DirectorPhraseTests.director(
                LookMingleTests.map(calm: 0.5), seed: seed, at: 6, base: base)
            director.sinceLook = 200
            let changes = LookMingleTests.play(
                &director, from: 6, to: LookMingleTests.downbeat + 0.5, base: base)
            let mingle = try #require(changes.first?.mingle, "\(seed): \(changes)")
            let cast = try #require(director.cast)
            #expect(cast.formations.contains(mingle.from.formation), "\(seed): \(mingle.from)")
            #expect(cast.formations.contains(mingle.to.formation), "\(seed): \(mingle.to)")
        }
    }

    /// A drop's move draws among all the dense forms it names, whatever the cast: a cast
    /// holding the cells alone of them still lets a cut reach the shells and the torus knot,
    /// and a takeover's gather keeps its orbit. Fails with the cast limiting a drop's forms
    /// (`let formationCast = cast` in `LookDirector.change`).
    @Test func aDropsMoveDrawsItsFormsWhateverTheCast() throws {
        let traits = Self.hard
        let cast = try #require(
            Self.seeds.lazy.map { TrackCast(seed: $0, traits: traits, source: .deepMap) }
                .first {
                    Set(DropMoves.dense).intersection($0.formations) == [.cells]
                        && !$0.cameras.contains(.orbit)
                })
        var formations = Set<Formation>()
        for seed in 0..<40 as Range<UInt32> {
            var random = SeededRandom(seed: seed)
            var looks = LookDirector()
            let cut = looks.change(
                .burst, traits: traits, fixed: nil, over: 0, takeover: false,
                among: DropMoves.dense, outside: true, cast: cast, random: &random)
            formations.insert(cut.formation)
            #expect([cast.home, cast.contrast].contains(cut.palette), "\(cut.description)")
            let gather = looks.change(
                .gather, traits: traits, fixed: nil, over: 1, cast: cast, random: &random)
            #expect(gather.camera == .orbit, "\(gather.description)")
        }
        #expect(formations.isSubset(of: DropMoves.dense) && formations.count == 3, "\(formations)")
    }

    /// A returning section recalls a look of the cast; one whose cast was drawn again since
    /// and doesn't hold the first section's look gets a section's new look inside the new
    /// cast. Fails without the cast's check in `Director.changeSectionLook`.
    @Test func aRecallStaysInTheCast() throws {
        let played = DirectorRecallTests.play(
            DirectorRecallTests.map(), base: Self.casting(.everySection))
        let back = try #require(
            DirectorRecallTests.change(at: DirectorRecallTests.third, in: played.changes))
        #expect(back.reason == "recall")
        let cast = try #require(played.director.cast)
        #expect(cast.holds(back.look), "\(back.look.description)")
        var director = DirectorPhraseTests.director(
            DirectorRecallTests.map(), at: 0, base: Self.casting(.everySection))
        DirectorRecallTests.playOn(
            &director, from: 0, to: DirectorRecallTests.second + 2,
            base: Self.casting(.everySection))
        let first = try #require(director.recall.looks[0])
        let other = try #require(
            Self.seeds.lazy.map {
                TrackCast(seed: $0, traits: Self.hard, source: .deepMap)
            }.first { !$0.formations.contains(first.formation) })
        director.cast = other
        let changes = DirectorRecallTests.playOn(
            &director, from: DirectorRecallTests.second + 2, to: DirectorRecallTests.third + 1,
            base: Self.casting(.everySection))
        let change = try #require(
            DirectorRecallTests.change(at: DirectorRecallTests.third, in: changes), "\(changes)")
        #expect(change.reason == "section", "\(changes)")
        #expect(other.formations.contains(change.look.formation), "\(change.look.description)")
    }

    /// A new track draws a new cast from its seed, and the same seed the same one, logged; an
    /// untagged track's cast, drawn from the neutral guess, is drawn again once the sound has
    /// measured it. Fails without the draw in `Director.startTrack`.
    @Test func aNewTrackDrawsANewCast() throws {
        var director = Director(seed: 1)
        director.startTrack(nil, seed: 1)
        let first = try #require(director.cast)
        #expect(first.source == .guess)
        #expect(director.log.lines.contains { $0.contains("cast: \(first.description)") })
        director.startTrack(nil, seed: 2)
        #expect(director.cast != first)
        director.startTrack(nil, seed: 1)
        #expect(director.cast == first)
        for index in 1...150 {
            _ = director.step(
                features: DirectorTests.hard(Double(index) / 10), occupancy: nil, dt: 0.1,
                base: TuningValues())
        }
        #expect(director.cast?.source == .sound && director.cast?.seed == 1)
    }

    /// A cast drawn again changes nothing on screen, only what the next change picks among:
    /// at the step the sound's measure draws it again, and at the step a deep map arriving
    /// late does, the look and the count of changes stay. The late deep map draws it once,
    /// and gives it the same formations, palettes and cameras, a home hue of its key alone.
    /// Fails with the deep map's draw from another seed (`cast.seed &+ 1` in
    /// `Director.stepCast`).
    @Test func aCastDrawnAgainChangesNoLookOnScreen() throws {
        var director = Director(seed: 1)
        director.startTrack(nil, seed: 1)
        for index in 1...150 where director.cast?.source == .guess {
            let (look, changes) = (director.looks.look, director.looks.changes)
            _ = director.step(
                features: DirectorTests.hard(Double(index) / 10), occupancy: nil, dt: 0.1,
                base: TuningValues())
            if director.cast?.source == .sound {
                #expect(director.looks.look == look && director.looks.changes == changes)
            }
        }
        #expect(director.cast?.source == .sound)

        let whole = DirectorRecallTests.map()
        var first = whole
        first.deep = nil
        director = DirectorPhraseTests.director(first, at: 0)
        DirectorRecallTests.playOn(&director, from: 0, to: DirectorRecallTests.second + 2)
        let mapped = try #require(director.cast)
        #expect(mapped.source == .map)
        let (look, changes) = (director.looks.look, director.looks.changes)
        let lines = director.log.lines.count
        director.useMap(whole)
        let time = DirectorRecallTests.second + 2.05
        _ = director.step(
            features: DirectorTests.hard(time), occupancy: nil, dt: 0.05, base: TuningValues(),
            position: time)
        let deep = try #require(director.cast)
        #expect(deep.source == .deepMap)
        #expect(director.looks.look == look && director.looks.changes == changes)
        #expect(deep.formations == mapped.formations && deep.cameras == mapped.cameras)
        #expect(deep.home == mapped.home && deep.contrast == mapped.contrast)
        DirectorRecallTests.playOn(
            &director, from: time, to: DirectorRecallTests.third + 1)
        let drawn = director.log.lines.dropFirst(lines).filter { $0.contains("cast: ") }
        #expect(drawn.count <= 1, "\(drawn)")
    }

    /// A measure hovering across the calm line for a minute, its pace moving with it, draws
    /// the cast again once, as it first leans calm, and never moves the home hue: the margin
    /// keeps it calm till the calm falls 0.1 under the line. Fails with no margin (`was: nil`
    /// in `TrackCast.remeasured`), and with the hue of the new character
    /// (`hueTraits = traits` in `TrackCast.init`).
    @Test func aMeasureHoveringAtTheLineDrawsTheCastOnce() {
        let start = Traits(hardness: 0.1, pace: 0.4, drops: 0.1, calm: 0.5)
        var cast = TrackCast(seed: 7, traits: start, source: .sound)
        let hue = cast.homeHue(tonic: 2, minorness: 0)
        var (draws, since) = (0, Float(0))
        for index in 1...600 {
            let wave = sin(Float(index) / 10 * 2 * .pi / 9)
            let traits = Traits(
                hardness: 0.1, pace: 0.4 + 0.3 * wave, drops: 0.1, calm: 0.6 + 0.08 * wave)
            since += 0.1
            // A short section, 8 s, so the section's limit alone would allow seven draws.
            if let drawn = cast.remeasured(traits, since: since, section: 8) {
                (cast, draws, since) = (drawn, draws + 1, 0)
            }
            #expect(cast.homeHue(tonic: 2, minorness: 0) == hue)
        }
        #expect(draws == 1 && cast.leans.calm, "\(draws)")
    }

    /// A cast drawn from the map stays the map's for the track: playing on without the map,
    /// to music the sound measures calm, and back to it, draws no other. Fails with the sound
    /// drawing a map's cast again (`source == .guess || source == .sound` gone from
    /// `TrackCast.remeasured`).
    @Test func aCastFromTheMapStaysTheMaps() throws {
        var first = DirectorRecallTests.map()
        first.deep = nil
        var director = DirectorPhraseTests.director(first, at: 0)
        let mapped = try #require(director.cast)
        #expect(mapped.source == .map)
        let lines = director.log.lines.count
        for index in 1...400 {
            let time = Double(index) / 10
            _ = director.step(
                features: DirectorTests.ambient(time), occupancy: nil, dt: 0.1,
                base: TuningValues(), position: index % 200 < 100 ? nil : time)
        }
        #expect(director.cast == mapped)
        let drawn = director.log.lines.dropFirst(lines).filter { $0.contains("cast: ") }
        #expect(drawn.isEmpty, "\(drawn)")
    }

    /// A takeover's end by a drift, as by a gather, keeps its orbit in a cast without one.
    /// Fails with the gather alone exempt (`reason == .gather` for `ending` in
    /// `LookDirector.change`).
    @Test func aTakeoversEndKeepsItsOrbit() throws {
        let cast = try #require(
            Self.seeds.lazy.map { TrackCast(seed: $0, traits: Self.hard, source: .sound) }
                .first { !$0.cameras.contains(.orbit) })
        let takeover = Look(
            formation: .takeover, palette: cast.home, law: .director, camera: cast.cameras[0],
            arrangement: .director, orbs: 0)
        for seed in 0..<20 as Range<UInt32> {
            var random = SeededRandom(seed: seed)
            var looks = LookDirector()
            _ = looks.hold(takeover, over: 1, random: &random)
            let end = looks.change(
                .drift, traits: Self.hard, fixed: nil, over: 1, cast: cast, random: &random)
            #expect(end.camera == .orbit && end.formation != .takeover, "\(end.description)")
        }
    }
}
