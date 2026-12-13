import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// The reading by kind (99v0d, ADR 0311) on hand-built maps and written label tables.
@Suite(.largeStack) struct TrackReadingTests {
    typealias Part = SongPlanTests.Part

    /// Two minutes of hard music with no bars, the largest drop at 80 s.
    static let plain = SongPlanTests.map(
        duration: 120,
        [
            Part(start: 0, kind: .main, intensity: 0.9),
            Part(start: 60, kind: .breakdown, intensity: 0.15),
            Part(start: 80, kind: .drop, intensity: 0.95, dropRank: 1),
        ], grid: false)

    /// `map` with SoundAnalysis's names heard as `heard`, each label at its score in every
    /// second and every other label at 0.
    static func named(_ map: SongMap, _ heard: [String: Double]) throws -> SongMap {
        var named = map
        let seconds = Int(map.durationSeconds.rounded(.up))
        let windows = (0..<seconds).map { second in
            SoundLabels.Window(
                startSeconds: Double(second), seconds: 1,
                scores: Dictionary(
                    uniqueKeysWithValues: SoundLabels.listed.map { ($0, heard[$0] ?? 0) }))
        }
        named.sounds = try SoundNames.make(windows, durationSeconds: map.durationSeconds)
        return named
    }

    /// `map` with a deep map whose bars are sure, of a half-time feel `halfTime`.
    static func barred(_ map: SongMap, halfTime: Float) -> SongMap {
        var barred = SongFollowerTests.deepened(map)
        barred.deep?.bars = DeepMap.Bars(
            grid: BeatGrid(
                firstSeconds: 0, beatSeconds: SongPlanTests.beat,
                count: Int(map.durationSeconds / SongPlanTests.beat), confidence: 0.9),
            beatsPerBar: 4, firstDownbeat: 0, meterConfidence: 0.9, downbeatConfidence: 0.5,
            phraseBars: 8, phraseFirstBar: 0, phraseConfidence: 0.5, doubledByMids: 0,
            halfTimeFeel: halfTime)
        return barred
    }

    static func reading(_ genre: String?, _ map: SongMap = plain) -> TrackReading {
        TrackReading(map: map, families: GenreFamily.families(genre: genre, styles: nil))
    }

    /// The tags alone read the kinds their families are, a tag of two families a mix of two
    /// whose weights sum to 1, and a genre the table doesn't know the general reading. Fails if
    /// `Kind.init(_:)` reads drum and bass as dance.
    @Test func theTagsReadTheirKinds() {
        #expect(Self.reading("Ambient").top == .ambient)
        #expect(Self.reading("Drum & Bass").top == .breaksAndBass)
        #expect(Self.reading("Hip Hop").top == .songs)
        let mixed = Self.reading("Jazz/House")
        #expect(Set(mixed.mix.keys) == [.jazzAndLive, .dance])
        #expect(abs(mixed.mix.values.reduce(0, +) - 1) < 1e-5)
        let unknown = Self.reading("Electronic")
        #expect(unknown.mix.isEmpty && unknown.top == nil && unknown.confidence == 0)
    }

    /// With no tags and no bars, the names tell a band with a singer from a track of no
    /// drums, voice or instrument, as the deep map can't: on the corpus both read `noPulse`.
    /// Fails if the names are left out of the evidence (`map.sounds` unread).
    @Test func theNamesTellASongFromAnAmbientTrack() throws {
        let song = try Self.named(
            Self.plain, ["singing": 0.8, "electric_guitar": 0.7, "drum_kit": 0.9, "music": 1])
        let drift = try Self.named(Self.plain, ["synthesizer": 0.6, "music": 1])
        #expect(Self.reading(nil, song).top == .songs)
        #expect(Self.reading(nil, drift).top == .ambient)
    }

    /// A piano alone reads as a solo instrument, strings with no drums as classical, a
    /// crowd as live. Fails if the solo reading ignores the drums (`1 - drums` left out of
    /// `.soloInstrument`): the piano over drums reads solo too.
    @Test func theNamesReadTheInstruments() throws {
        let piano = try Self.named(Self.plain, ["piano": 0.9, "music": 1])
        let band = try Self.named(Self.plain, ["piano": 0.9, "drum_kit": 0.9, "music": 1])
        let quartet = try Self.named(Self.plain, ["violin_fiddle": 0.8, "cello": 0.6, "music": 1])
        let live = try Self.named(Self.plain, ["applause": 0.7, "music": 1])
        #expect(Self.reading(nil, piano).top == .soloInstrument)
        #expect(Self.reading(nil, band).mix[.soloInstrument] == nil)
        #expect(Self.reading(nil, quartet).top == .classical)
        #expect(Self.reading(nil, live).top == .jazzAndLive)
    }

    /// Sure bars with a half-time feel outvote a techno tag into a mix led by breaks and
    /// bass, whose drops lead; the same bars without it read dance. Fails if the deep map's
    /// source leaves out `halfTimeFeel`.
    @Test func theBarsHalfTimeOutvotesADanceTag() {
        let halved = Self.reading("Techno", Self.barred(Self.plain, halfTime: 1))
        #expect(halved.top == .breaksAndBass && halved.mix[.dance] != nil)
        #expect(halved.dropLed)
        let straight = Self.reading("Techno", Self.barred(Self.plain, halfTime: 0))
        #expect(straight.top == .dance && !straight.dropLed)
    }

    /// A plan with neither names nor sure bars leads its drops as the tags alone did before
    /// the reading, for each family and for none. Fails if the character's source gives
    /// breaks and bass any weight (from its `drops`, say).
    @Test func withNoNamesNorBarsTheDropsLeadAsTheTagsSay() {
        let neither = SongFollowerTests.deepened(Self.plain)
        for family in [nil] + GenreFamily.allCases {
            let families = family.map { [$0] } ?? []
            for map in [Self.plain, neither] {
                let plan = SongPlan(map: map, families: families, phraseBeats: 16)
                #expect(
                    plan.dropLed
                        == families.contains { $0.prior.drops >= GenreFamily.dropLedPrior },
                    "\(family?.rawValue ?? "untagged")")
            }
        }
    }

    /// An untagged track whose names come with its layers, after its deep map, is read
    /// again: the plan made again from the layered map has the names among its sources and
    /// the log says so. Fails if `useLayers` doesn't plan again from a map that brings them.
    @Test func namesArrivingWithTheLayersReadTheTrackAgain() throws {
        var director = Director()
        director.startTrack(nil, seed: 1)
        let deep = SongFollowerTests.deepened(Self.plain)
        director.useMap(deep)
        #expect(director.plan?.reading.sources[.sounds] == nil)
        director.useLayers(try Self.named(deep, ["piano": 0.9, "music": 1]))
        #expect(director.plan?.reading.sources[.sounds] != nil)
        #expect(director.plan?.reading.top == .soloInstrument)
        #expect(director.log.lines.contains { $0.contains("names: ") })
    }

    /// A deep map that turns an untagged track's reading to breaks and bass 2 s before its
    /// largest drop doubles the drop's preparation there, and the build eases to it: it moves
    /// under a tenth a frame, where the target jumps by more than a quarter. Fails if the
    /// build takes its target at once (`build.value = planned.prepare`).
    @Test func aReadingThatLeadsTheDropMidBuildEasesIn() {
        let first = SongPlanTests.map(
            duration: 20,
            [
                Part(start: 0, kind: .main, intensity: 0.9),
                Part(start: 6, kind: .breakdown, intensity: 0.15),
                Part(start: 12, kind: .drop, intensity: 0.95, dropRank: 1),
            ])
        let deep = Self.barred(first, halfTime: 1)
        var director = Director()
        director.startTrack(nil, seed: 1)
        var shaping = AudioShaping()
        let base = TuningValues()
        let (fps, arrives) = (SongPlanTests.fps, 10.0)
        var preparation: [Float] = []
        for index in 0..<Int(11.5 * fps) {
            let time = Double(index) / fps
            if index == 0 { director.useMap(first) }
            if index == Int(arrives * fps) { director.useMap(deep) }
            let features = shaping.features(
                live: DirectorTests.hard(time), mode: .live,
                smoothingSeconds: base[.audioSmoothing], dt: 1 / fps)
            _ = director.step(
                features: features, occupancy: nil, dt: Float(1 / fps), base: base,
                position: time)
            preparation.append(director.preparation)
        }
        let at = Int(arrives * fps)
        let window = preparation[(at - 2)...]
        let steepest = zip(window, window.dropFirst()).map { abs($1 - $0) }.max() ?? 0
        #expect(steepest < 0.1)
        #expect(director.plan?.dropLed == true)
        #expect(preparation.last! > preparation[at - 1] + 0.25)
    }
}
