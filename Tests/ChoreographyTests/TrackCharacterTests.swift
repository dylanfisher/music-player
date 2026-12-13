import Foundation
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography

/// The track's character (ADR 0248): the tag table, and the character a director reads from
/// the stand-ins with and without tags.
@Suite(.largeStack) struct TrackCharacterTests {
    @Test(
        arguments: [
            ("Techno", nil, [GenreFamily.techno]),
            ("Hard Techno", nil, [.hardTechno]),
            ("Drum & Bass", nil, [.drumAndBass]),
            ("Drum'n'Bass", nil, [.drumAndBass]),
            ("Dubstep", nil, [.dubstep]),
            ("Ambient; Drone", nil, [.ambient]),
            ("Electronic", nil, []),
            ("Electronic", "Dub Techno", [.downtempo, .techno]),
            ("Ambient Techno", nil, [.ambient, .techno]),
            ("Ambient House", nil, [.ambient, .house]),
            ("Electronic", "Dark Ambient, Drone", [.ambient]),
            ("Hip-Hop", nil, [.pop]),
            ("Trip Hop", nil, [.downtempo]),
            ("House/Techno", nil, [.house, .techno]),
            (nil, "Gabber", [.hardTechno]),
            ("Hard Bop", nil, [.jazz]),
            ("Metallic", nil, []),
            ("", "", []),
            ("Drone Metal", nil, [.metal]),
            ("Metal", "Drone", [.ambient, .metal]),
        ] as [(String?, String?, [GenreFamily])])
    func theTagTableReadsTheFamily(_ genre: String?, _ styles: String?, _ families: [GenreFamily]) {
        #expect(GenreFamily.families(genre: genre, styles: styles) == families)
    }

    /// An hour of calm music then five minutes of hard music: the character still moves to it.
    @Test func anHourLongMixStillMoves() {
        var character = TrackCharacter()
        character.start(nil)
        func hear(_ heard: TrackCharacter.Heard, for seconds: Int) {
            for _ in 0..<(seconds * 10) {
                character.advance(heard, fast: 0.5, slowing: 0.6, beatSeconds: 0.5, dt: 0.1)
            }
        }
        hear(
            TrackCharacter.Heard(
                onsetRate: 1, isLocked: false, bpm: 120, level: 0.5, low: 0.3, span: 0.1, drops: 0),
            for: 3600)
        #expect(character.traits.hardness < 0.2)
        hear(
            TrackCharacter.Heard(
                onsetRate: 13, isLocked: true, bpm: 130, level: 0.95, low: 0.85, span: 0.1,
                drops: 0),
            for: 300)
        #expect(character.traits.hardness > 0.6, "\(character.traits)")
    }

    /// An ambient track's louder minutes stay slow; a track that isn't calm runs at full pace
    /// in the same loud passage (ADR 0248).
    @Test func aCalmTracksLouderMinutesStaySlow() {
        func paceScale(calm: Float) -> Float {
            var character = TrackCharacter()
            character.start(nil)
            let mapped = TrackCharacter.Traits(hardness: 0.3, pace: 0.1, drops: 0, calm: calm)
            let heard = TrackCharacter.Heard(
                onsetRate: 2, isLocked: false, bpm: 120, level: 0.9, low: 0.75, span: 0.3,
                drops: 0)
            for _ in 0..<600 {
                character.advance(
                    heard, fast: 0.65, slowing: 0.6, beatSeconds: 0.5, mapped: mapped, dt: 0.1)
            }
            return character.paceScale
        }
        #expect(paceScale(calm: 0.87) < 0.5)
        #expect(paceScale(calm: 0.05) > 0.99)
    }

    /// A calm word before a dance genre makes it calmer than the genre alone.
    @Test func dubTechnoIsCalmerThanTechno() {
        func calm(_ genre: String) -> Float {
            var character = TrackCharacter()
            character.start(VisualizedTrack(title: "t", artist: nil, genre: genre))
            return character.traits.calm
        }
        #expect(calm("Dub Techno") > calm("Techno") + 0.2)
        #expect(calm("Ambient House") > calm("House") + 0.2)
    }

    /// A tag far too long is read only so far, and quickly.
    @Test func aHugeTagIsReadOnlySoFar() {
        let huge = String(repeating: "techno ", count: 100_000) + "ambient"
        let start = ContinuousClock.now
        #expect(GenreFamily.families(genre: huge, styles: nil) == [.techno])
        #expect(ContinuousClock.now - start < .seconds(1))
    }

    /// The artist and the title are never read: "peakgabber" makes ambient music.
    @Test func onlyTheGenreAndStylesAreRead() {
        var character = TrackCharacter()
        character.start(VisualizedTrack(title: "Hardcore", artist: "peakgabber", genre: nil))
        #expect(character.prior == nil)
        #expect(character.traits == .neutral)
    }

    /// A director's character after `seconds` of `source`, playing a track tagged `genre`.
    static func character(
        _ seconds: Double, genre: String?, _ source: (Double) -> LiveFeatures
    ) -> TrackCharacter.Traits {
        var director = Director()
        var shaping = AudioShaping()
        director.startTrack(VisualizedTrack(title: "Stand-in", artist: nil, genre: genre))
        for index in 0..<Int(seconds * DirectorTests.fps) {
            let time = Double(index) / DirectorTests.fps
            let features = shaping.features(
                live: source(time), mode: .live, smoothingSeconds: 0.3,
                dt: 1 / DirectorTests.fps)
            _ = director.step(
                features: features, occupancy: nil, dt: Float(1 / DirectorTests.fps),
                base: TuningValues())
        }
        return director.character.traits
    }

    @Test(arguments: [nil, "Ambient"])
    func ambientReadsCalmAndSoft(_ genre: String?) {
        let traits = Self.character(120, genre: genre, DirectorTests.ambient)
        #expect(traits.calm > 0.7 && traits.hardness < 0.3, "\(traits)")
    }

    @Test(arguments: [nil, "Hard Techno"])
    func hardTechnoReadsHardAndNotCalm(_ genre: String?) {
        let traits = Self.character(120, genre: genre, DirectorTests.hard)
        #expect(traits.hardness > 0.7 && traits.calm < 0.2, "\(traits)")
        #expect(traits.pace > 0.6, "\(traits)")
    }

    /// The pattern's drop every 32 beats makes drops matter, tagged or not.
    @Test(arguments: [nil, "House"])
    func dropsHeardMakeDropsMatter(_ genre: String?) {
        let traits = Self.character(120, genre: genre, DirectorTests.pattern)
        #expect(traits.drops > 0.6, "\(traits)")
    }

    /// A dubstep track before its first drop: the sound can't yet say the drops matter, so
    /// it doesn't contradict the tag, and the character still follows it over the tagged time.
    @Test func dropsNotYetHeardDontContradictTheTag() throws {
        var character = TrackCharacter()
        character.start(VisualizedTrack(title: "Stand-in", artist: nil, genre: "Dubstep"))
        let prior = try #require(character.prior)
        let heard = TrackCharacter.Heard(
            onsetRate: 6, isLocked: true, bpm: 140, level: 0.85, low: 0.75, span: nil, drops: 0)
        var known = TrackCharacter.traits(of: heard)
        known.drops = prior.drops
        #expect(known.distance(to: prior) < TrackCharacter.contradiction, "\(known)")
        let seconds: Float = 30
        let dt: Float = 1 / 60
        for _ in 0..<Int(seconds / dt) {
            character.advance(heard, fast: 0.8, slowing: 0.5, beatSeconds: 0.43, dt: dt)
        }
        let sound = TrackCharacter.traits(of: heard)
        let share = 1 - exp(-seconds / TrackCharacter.taggedSeconds)
        let expected = prior.pace + (sound.pace - prior.pace) * share
        #expect(abs(character.traits.pace - expected) < 0.02, "\(character.traits), \(expected)")
    }

    /// A measure that isn't a number counts as none and leaves the traits numbers.
    @Test func aNaNMeasureLeavesTheTraitsNumbers() {
        var character = TrackCharacter()
        character.start(nil)
        let heard = TrackCharacter.Heard(
            onsetRate: .nan, isLocked: true, bpm: .infinity, level: .nan, low: .nan, span: .nan,
            drops: 0)
        for _ in 0..<60 {
            character.advance(heard, fast: .nan, slowing: 0.5, beatSeconds: 0.5, dt: 1.0 / 60)
        }
        let t = character.traits
        let finite = [t.hardness, t.pace, t.drops, t.calm].allSatisfy(\.isFinite)
        #expect(finite, "\(t)")
    }

    /// A tag sets the character from the start; the sound overrules a tag it contradicts.
    @Test func theTagLeadsAndTheSoundOverrulesIt() {
        let early = Self.character(1, genre: "Dubstep", DirectorTests.hard)
        #expect(early.drops > 0.9 && early.hardness > 0.7, "\(early)")
        let contradicted = Self.character(90, genre: "Gabber", DirectorTests.ambient)
        #expect(contradicted.calm > 0.6 && contradicted.hardness < 0.35, "\(contradicted)")
    }
}
