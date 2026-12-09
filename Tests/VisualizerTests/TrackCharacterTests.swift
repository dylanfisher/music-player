import Testing

@testable import Analysis
@testable import Visualizer

/// The track's character (ADR 0248): the tag table, and the character a director reads from
/// the stand-ins with and without tags.
@Suite struct TrackCharacterTests {
    @Test(
        arguments: [
            ("Techno", nil, [GenreFamily.techno]),
            ("Hard Techno", nil, [.hardTechno]),
            ("Drum & Bass", nil, [.drumAndBass]),
            ("Drum'n'Bass", nil, [.drumAndBass]),
            ("Dubstep", nil, [.dubstep]),
            ("Ambient; Drone", nil, [.ambient]),
            ("Electronic", nil, []),
            ("Electronic", "Dub Techno", [.techno]),
            ("Electronic", "Dark Ambient, Drone", [.ambient]),
            ("Hip-Hop", nil, [.pop]),
            ("Trip Hop", nil, [.downtempo]),
            ("House/Techno", nil, [.house, .techno]),
            (nil, "Gabber", [.hardTechno]),
        ] as [(String?, String?, [GenreFamily])])
    func theTagTableReadsTheFamily(_ genre: String?, _ styles: String?, _ families: [GenreFamily]) {
        #expect(GenreFamily.families(genre: genre, styles: styles) == families)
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

    /// A tag sets the character from the start; the sound overrules a tag it contradicts.
    @Test func theTagLeadsAndTheSoundOverrulesIt() {
        let early = Self.character(1, genre: "Dubstep", DirectorTests.hard)
        #expect(early.drops > 0.9 && early.hardness > 0.7, "\(early)")
        let contradicted = Self.character(90, genre: "Gabber", DirectorTests.ambient)
        #expect(contradicted.calm > 0.6 && contradicted.hardness < 0.35, "\(contradicted)")
    }
}
