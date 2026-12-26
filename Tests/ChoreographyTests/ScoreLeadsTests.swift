import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// The lead voice per section in the score (99v0e, ADR 0347), on hand-built maps whose names
/// change by section, and the lead voice and the director taking the score's picks.
@Suite(.largeStack) struct ScoreLeadsTests {
    typealias Part = SongPlanTests.Part
    typealias Picks = LeadVoice.Picks

    /// A minute in three sections of 20 s, none a drop.
    static let thirds = SongPlanTests.map(
        duration: 60,
        [
            Part(start: 0, kind: .main, intensity: 0.5),
            Part(start: 20, kind: .main, intensity: 0.7),
            Part(start: 40, kind: .main, intensity: 0.6),
        ])

    /// `map` with SoundAnalysis naming `heard(second)` in each second, each at its score, every
    /// other label at 0.
    static func named(_ map: SongMap, _ heard: (Int) -> [String: Double]) throws -> SongMap {
        var named = map
        let windows = (0..<Int(map.durationSeconds.rounded(.up))).map { second in
            let scores = heard(second)
            return SoundLabels.Window(
                startSeconds: Double(second), seconds: 1,
                scores: Dictionary(
                    uniqueKeysWithValues: SoundLabels.listed.map { ($0, scores[$0] ?? 0) }))
        }
        named.sounds = try SoundNames.make(windows, durationSeconds: map.durationSeconds)
        return named
    }

    /// A piano alone over the first third, a singer over drums the second, the last only
    /// "music".
    static func pianoThenSong() throws -> SongMap {
        try named(thirds) { second in
            second < 20
                ? ["piano": 0.8, "music": 1]
                : second < 40 ? ["singing": 0.8, "drum_kit": 0.8, "music": 1] : ["music": 1]
        }
    }

    static func picks(_ map: SongMap, seed: UInt32 = 7, families: [GenreFamily] = []) -> [Picks] {
        let reading = TrackReading(map: map, families: families)
        let dropLed = SongPlan.leadsWithDrops(families: families, reading: reading)
        return Score.lay(map: map, reading: reading, dropLed: dropLed, seed: seed).leads
    }

    /// Each section's leads are from what the map hears in it: the piano leads the hue, the
    /// shape and the place where it alone is heard, the melody where the singer is, and the
    /// drums give the orbs a lead; with nothing heard the orbs and the pitched channels are
    /// the director's own. Fails if a section's names are read over the whole track
    /// (`heardShare(labels)`, the span left out): every section picks alike.
    @Test func eachSectionLeadsFromWhatItHears() throws {
        let picks = Self.picks(try Self.pianoThenSong())
        #expect(picks[0][.hue] == .piano && picks[0][.shape] == .piano)
        #expect(picks[0][.place] == .piano && picks[0][.orbs] == nil)
        #expect(picks[1][.hue] == .melody && picks[1][.shape] == .melody)
        #expect(picks[1][.place] == .melody)
        #expect([.layers, .accents].contains(picks[1][.orbs]), "\(picks[1].description)")
        #expect(picks[2][.shape] == nil && picks[2][.place] == nil && picks[2][.orbs] == nil)
    }

    /// A section that brings an earlier one's look back brings back its leads, though it hears
    /// something else. Fails if a returning section picks from its own names (the root's picks
    /// not taken).
    @Test func aReturnBringsBackItsLeads() throws {
        let map = try Self.pianoThenSong()
        let reading = TrackReading(map: map, families: [])
        let roles = Array(repeating: Score.Role(arc: .rising, part: nil), count: 3)
        let streams = map.sections.map { Score.stream(seed: 7, start: $0.startSeconds) }
        let returned = Score.leads(
            of: map, roles: roles, roots: [nil, nil, 0], streams: streams, reading: reading)
        let own = Score.leads(
            of: map, roles: roles, roots: [nil, nil, 1], streams: streams, reading: reading)
        #expect(returned[2] == returned[0] && returned[2] != returned[1])
        #expect(own[2] == own[1])
    }

    /// Where two drivers are heard alike, the section's own stream draws one: over 40 seeds
    /// both the layers and the drums' accents lead the orbs somewhere, and a seed lays the
    /// same picks twice. Fails if the first of the near drivers is always taken (`near[0]`).
    @Test func nearDriversAreDrawnFromTheSectionsStream() throws {
        let map = try Self.named(Self.thirds) { _ in ["drum_kit": 0.8, "music": 1] }
        // The opening: the most intense section, the peak, weighs the layers up.
        let drawn = (1...40 as ClosedRange<UInt32>).map { Self.picks(map, seed: $0)[0][.orbs] }
        #expect(Set(drawn.compactMap { $0 }) == [.layers, .accents], "\(drawn)")
        #expect(Self.picks(map, seed: 3) == Self.picks(map, seed: 3))
    }

    /// The kinds' values and the section's role tilt the pick: an ambient track, which values
    /// texture, gives the hue to the sound's warmth where nothing pitched is heard, and a track
    /// of no kind leaves it the director's; and a dance track's breakdown leaves the orbs the
    /// director's over its drums, while its drop gives them a lead. Fails if the texture adds
    /// nothing (`valued(.texture)` left out), or a calm section weighs the orbs as any other.
    @Test func theKindsValuesAndTheRoleTiltThePick() throws {
        let quiet = try Self.named(Self.thirds) { _ in ["music": 1] }
        #expect(Self.picks(quiet, families: [.ambient])[1][.hue] == .timbre)
        #expect(Self.picks(Self.thirds)[1][.hue] == nil, "no names, no tags: no kind")
        let dance = try Self.named(
            SongPlanTests.map(
                duration: 60,
                [
                    Part(start: 0, kind: .main, intensity: 0.6),
                    Part(start: 20, kind: .breakdown, intensity: 0.3),
                    Part(start: 40, kind: .drop, intensity: 0.9, dropRank: 1),
                ])
        ) { _ in ["drum_kit": 0.8, "synthesizer": 0.8, "music": 1] }
        let picks = Self.picks(dance, families: [.house])
        #expect(picks[1][.orbs] == nil, "\(picks[1].description)")
        #expect(picks[2][.orbs] != nil, "\(picks[2].description)")
    }

    /// The score's pick goes first: with the melody and the key both sure, a pick of the key
    /// leads the hue at a section's start, while the shape, with no pick, goes to the melody
    /// by the table's order. Fails if the picks are left out of the choice (the loop from 0).
    @Test func aPickLeadsAheadOfTheTablesOrder() {
        var voice = LeadVoice()
        var picks = Picks()
        picks[.hue] = .key
        var reports = LeadVoice.Reports()
        reports[.melody] = 0.9
        reports[.key] = 0.9
        _ = voice.step(reports, sectionStart: true, picks: picks, dt: LeadVoiceTests.dt)
        #expect(voice.lead(of: .hue) == .key)
        #expect(voice.lead(of: .shape) == .melody)
    }

    /// A pick not yet heard at its section's start leaves the channel to the table's order,
    /// then takes it once over its floor within the section, eased, and the log says the
    /// score chose it. Fails if a pick takes its channel only at a section's start (`takes`
    /// left out of the condition).
    @Test func aPickTakesItsChannelOnceHeard() {
        var voice = LeadVoice()
        var picks = Picks()
        picks[.hue] = .key
        var reports = LeadVoice.Reports()
        reports[.melody] = 0.9
        reports[.key] = 0.2
        _ = voice.step(reports, sectionStart: true, picks: picks, dt: LeadVoiceTests.dt)
        #expect(voice.lead(of: .hue) == .melody)
        reports[.key] = 0.9
        let line = voice.step(reports, sectionStart: false, picks: picks, dt: LeadVoiceTests.dt)
        #expect(voice.lead(of: .hue) == .key)
        #expect(line == "lead hue: melody → key 0.90 (score)")
        #expect(voice.share(of: .key, in: .hue) < 0.05, "eased, not jumped")
    }

    /// The director hands the lead voice the score's picks for the section the position is in
    /// while it plans from the map, and none without a map or with Plan from Map off. Fails if
    /// the picks are read while not planning (`wasPlanning` left out).
    @Test func theDirectorTakesThePicksOnlyWhilePlanning() throws {
        let map = try Self.pianoThenSong()
        func played(_ base: TuningValues, map: SongMap?) -> Director {
            var director = Director()
            director.startTrack(nil, seed: 7)
            if let map { director.useMap(map) }
            for frame in 0..<Int(25 * SongPlanTests.fps) {
                let time = Double(frame) / SongPlanTests.fps
                _ = director.step(
                    features: DirectorTests.hard(time), occupancy: nil,
                    dt: Float(1 / SongPlanTests.fps), base: base, position: time)
            }
            return director
        }
        let planned = played(TuningValues(), map: map)
        #expect(planned.leadPicks() == Self.picks(map)[1])
        #expect(planned.leadPicks()[.hue] == .melody)
        #expect(
            planned.log.lines.contains {
                $0.contains("section 2 of 3") && $0.contains("hue melody")
            })
        var off = TuningValues()
        off[.planFromMap] = 0
        #expect(played(off, map: map).leadPicks() == Picks())
        #expect(played(TuningValues(), map: nil).leadPicks() == Picks())
    }
}
