import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// A track's cast (rule 15, 99u2): what it holds, its home hue, and the director keeping to
/// it over a track.
@Suite struct TrackCastTests {
    typealias Traits = TrackCharacter.Traits

    static let calm = Traits(hardness: 0.05, pace: 0.2, drops: 0.1, calm: 0.85)
    static let hard = Traits(hardness: 0.9, pace: 0.8, drops: 0.6, calm: 0.05)
    static let seeds = UInt32(0)..<200

    /// The gap between two hues around the wheel, 0 to 0.5.
    static func gap(_ a: Float, _ b: Float) -> Float { abs(KeyHue.wrapped(a - b)) }

    /// Over 200 seeds of a calm, a neutral and a hard character every cast has 3 or 4
    /// formations, a free one besides the cells and one of the shape library's, a home palette
    /// that takes all its color from the base hue, two camera moves, one outside the flock,
    /// and nothing its character never gets; and the casts differ. Fails without the shape library's draw in
    /// `TrackCast.init`.
    @Test func everyCastHasAFieldAndAShapeAndTheCastsDiffer() {
        for traits in [Self.calm, .neutral, Self.hard] {
            var casts = Set<String>()
            var formations = Set<Formation>()
            for seed in Self.seeds {
                let cast = TrackCast(seed: seed, traits: traits, source: .sound)
                let all = cast.formations
                #expect((3...4).contains(all.count) && Set(all).count == all.count, "\(all)")
                #expect(all.contains { Formation.free.contains($0) && $0 != .cells }, "\(all)")
                #expect(all.contains { $0.shapeKind != .none }, "\(all)")
                #expect(!all.contains(.takeover), "\(all)")
                #expect(cast.home.hueUse == .all && cast.home != cast.contrast)
                #expect(cast.cameras.count == 2 && cast.cameras.contains { $0 != .inside })
                if traits == Self.calm {
                    #expect(!all.contains(where: Formation.hard.contains), "\(all)")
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
    /// every change but the N key's inside the cast as it was then, and after the N key's
    /// the next change comes back into it. Fails with no cast given to the looks
    /// (`cast: nil` in `Director.changeLook`).
    @Test(arguments: [(UInt32(3), true), (8, false)])
    func tenMinutesKeepToTheCast(seed: UInt32, hard: Bool) throws {
        var director = Director(seed: seed)
        director.startTrack(nil, seed: seed)
        let base = TuningValues()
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
            #expect(cast.formations.contains(look.formation), "\(time) s: \(look.description)")
            #expect(cast.cameras.contains(look.camera), "\(time) s: \(look.description)")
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
        let base = LookMingleTests.base()
        for seed: UInt32 in 1...6 {
            var director = DirectorPhraseTests.director(
                LookMingleTests.map(calm: 0.5), seed: seed, at: 6)
            director.sinceLook = 200
            let changes = LookMingleTests.play(
                &director, from: 6, to: LookMingleTests.downbeat + 0.5, base: base)
            let mingle = try #require(changes.first?.mingle, "\(seed): \(changes)")
            let cast = try #require(director.cast)
            #expect(cast.formations.contains(mingle.from.formation), "\(seed): \(mingle.from)")
            #expect(cast.formations.contains(mingle.to.formation), "\(seed): \(mingle.to)")
        }
    }

    /// A returning section recalls a look of the cast; one whose cast was drawn again since
    /// and doesn't hold the first section's look gets a section's new look inside the new
    /// cast. Fails without the cast's check in `Director.changeSectionLook`.
    @Test func aRecallStaysInTheCast() throws {
        let played = DirectorRecallTests.play(DirectorRecallTests.map())
        let back = try #require(
            DirectorRecallTests.change(at: DirectorRecallTests.third, in: played.changes))
        #expect(back.reason == "recall")
        let cast = try #require(played.director.cast)
        #expect(cast.holds(back.look), "\(back.look.description)")
        var director = DirectorPhraseTests.director(DirectorRecallTests.map(), at: 0)
        DirectorRecallTests.playOn(&director, from: 0, to: DirectorRecallTests.second + 2)
        let first = try #require(director.recall.looks[0])
        let other = try #require(
            Self.seeds.lazy.map {
                TrackCast(seed: $0, traits: Self.hard, source: .deepMap)
            }.first { !$0.formations.contains(first.formation) })
        director.cast = other
        let changes = DirectorRecallTests.playOn(
            &director, from: DirectorRecallTests.second + 2, to: DirectorRecallTests.third + 1)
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
}
