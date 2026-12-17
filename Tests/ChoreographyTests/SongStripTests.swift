import Foundation
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography

/// The tuning panel's song strip laid out from a plan, its lanes from the map's sound layers,
/// and the panel's beat-source and analysis lines (ADR 0280), on the hand-built maps of
/// `SongPlanTests`, 120 s at 138 BPM in 480 points: 4 points a second.
@Suite(.largeStack) struct SongStripTests {
    typealias Part = SongPlanTests.Part
    static let width = 480.0

    static func plan(_ map: SongMap) -> SongPlan {
        SongPlan(map: map, families: [], phraseBeats: 16)
    }

    static func layout(_ map: SongMap) -> SongStrip.Layout {
        SongStrip.layout(of: plan(map), width: width)
    }

    @Test func timeMapsAcrossTheWholeWidth() {
        let spans = Self.layout(SongPlanTests.dropMap).spans
        #expect(spans.map(\.from) == [0, 240, 320])
        #expect(spans.last?.to == Self.width)
        #expect(SongStrip.x(at: -5, duration: 120, width: Self.width) == 0)
        #expect(SongStrip.x(at: 125, duration: 120, width: Self.width) == Self.width)
    }

    @Test func eachDropAndArrivalHasAMarkerLabelledByItsRank() throws {
        let drops = Self.layout(
            SongPlanTests.map(
                duration: 120,
                [
                    Part(start: 0, kind: .main, intensity: 0.6),
                    Part(start: 30, kind: .build, intensity: 0.5),
                    Part(start: 50, kind: .drop, intensity: 0.8, dropRank: 2),
                    Part(start: 70, kind: .breakdown, intensity: 0.2),
                    Part(start: 90, kind: .drop, intensity: 0.95, dropRank: 1),
                ])
        ).markers
        #expect(drops.map(\.label) == ["D2", "D1"])
        #expect(drops.allSatisfy { $0.isDrop })
        #expect(abs(drops[0].x - 200) < 2 && abs(drops[1].x - 360) < 2, "\(drops.map(\.x))")
        // The build before the first drop, from its start at 30 s.
        let build = try #require(drops[0].build)
        #expect(abs(build.from - 120) < 2 && !build.isRest, "\(build)")
        let arrivals = Self.layout(
            SongPlanTests.map(
                duration: 120,
                [
                    Part(start: 0, kind: .intro, intensity: 0.2),
                    Part(start: 30, kind: .main, intensity: 0.7, arrivalRank: 2),
                    Part(start: 60, kind: .breakdown, intensity: 0.2),
                    Part(start: 80, kind: .main, intensity: 0.9, arrivalRank: 1),
                ], calm: 0.8)
        ).markers
        #expect(arrivals.map(\.label) == ["A2", "A1"])
        #expect(!arrivals.contains { $0.isDrop })
        // A fake is marked as one, apart from the drop it pulls back before.
        let faked = Self.layout(DirectorLeadInTests.fakeThenReal(fake: true)).markers
        #expect(faked.map(\.label) == ["F2", "D1"])
        #expect(faked.map(\.isFake) == [true, false] && !faked[0].takesOver)
    }

    @Test func phraseTicksOnlyWhereTheDeepMapsBarsAreSure() {
        func map(downbeat: Float) -> SongMap {
            DirectorPhraseTests.map(duration: 120) { map in
                DirectorPhraseTests.deep(
                    grid: map.beats!, phraseFirstBar: 0, downbeat: downbeat,
                    sections: map.sections)
            }
        }
        let sure = Self.layout(map(downbeat: 0.8))
        // 8 bars of 4 beats at 138 BPM, 13.9 s, from the first beat.
        #expect(sure.ticks.first == 0)
        #expect(sure.ticks.count == 9, "\(sure.ticks)")
        #expect(abs(sure.ticks[1] - 4 * 32 * SongPlanTests.beat) < 0.01)
        #expect(sure.note == nil)
        #expect(Self.layout(map(downbeat: 0.1)).ticks.isEmpty)
        let first = Self.layout(SongPlanTests.dropMap)
        #expect(first.ticks.isEmpty && first.note == SongStrip.noDeepMap)
    }

    @Test func aPlanWithNoEventsStillDrawsTheTrack() {
        var strip = SongStrip()
        _ = strip.show(
            Self.plan(
                SongPlanTests.map(duration: 120, [Part(start: 0, kind: .main, intensity: 0.5)])),
            layers: nil, width: Self.width)
        #expect(strip.layout.markers.isEmpty)
        #expect(strip.layout.spans.count == 1 && strip.layout.message == nil)
        #expect(strip.layout.curve.count == Int(Self.width / SongStrip.curveStep) + 1)
        #expect(strip.now(at: 10, leadBeats: 8) == SongStrip.Now(playhead: 40))
    }

    @Test func noPlanOrNoLengthGivesAnEmptyLayoutThatSaysSo() {
        let none = SongStrip.layout(of: nil, width: Self.width)
        #expect(none.spans.isEmpty && none.message == SongStrip.noPlan)
        let empty = Self.layout(
            SongPlanTests.map(
                duration: 0, [Part(start: 0, kind: .main, intensity: 0.5)], grid: false))
        #expect(empty.spans.isEmpty && empty.curve.isEmpty && empty.message == SongStrip.noLength)
        let narrow = SongStrip.layout(of: Self.plan(SongPlanTests.dropMap), width: 0)
        #expect(narrow.spans.isEmpty && narrow.curve.isEmpty)
        #expect(SongStrip().now(at: 10, leadBeats: 8) == SongStrip.Now())
    }

    @Test func theLeadWindowRunsTheLeadBeatsBeforeTheNextEvent() throws {
        var strip = SongStrip()
        _ = strip.show(Self.plan(SongPlanTests.dropMap), layers: nil, width: Self.width)
        let early = try #require(strip.now(at: 70, leadBeats: 8).lead)
        #expect(abs(early.to - 320) < 0.01)
        #expect(abs(early.from - 4 * (80 - 8 * SongPlanTests.beat)) < 0.01, "\(early)")
        #expect(!early.preparing)
        #expect(strip.now(at: 78, leadBeats: 8).lead?.preparing == true)
        let after = strip.now(at: 100, leadBeats: 8)
        #expect(after.lead == nil && after.playhead == 400)
    }

    @Test func onlyAReplacedPlanOrWidthLaysTheStripOutAgain() {
        var strip = SongStrip()
        let first = strip.show(Self.plan(SongPlanTests.dropMap), layers: nil, width: Self.width)
        // The same map's plan, made again as a restart makes it.
        let again = strip.show(Self.plan(SongPlanTests.dropMap), layers: nil, width: Self.width)
        #expect(first && !again)
        var deep = SongPlanTests.dropMap
        deep.deep = DirectorPhraseTests.deep(
            grid: deep.beats!, phraseFirstBar: 0, downbeat: 0.8, sections: deep.sections)
        let replaced = strip.show(Self.plan(deep), layers: nil, width: Self.width)
        #expect(replaced && !strip.layout.ticks.isEmpty)
        let resized = strip.resize(to: 300)
        #expect(resized && strip.layout.spans.last?.to == 300)
        let gone = strip.show(nil, layers: nil, width: 300)
        #expect(gone && strip.layout.message == SongStrip.noPlan)
    }

    // MARK: Lanes

    /// `SongPlanTests.dropMap` with `layers`.
    static func layered(_ layers: SoundLayers) -> SongMap {
        var map = SongPlanTests.dropMap
        map.layers = layers
        return map
    }

    /// A layer over the 120 s map, at full strength inside `stretches` and none outside.
    static func layer(
        _ stretches: [(Double, Double)], reader: SoundLayers.Reader = .musicUnderstanding
    ) -> SoundLayers.Layer {
        SoundLayers.Layer(
            reader: reader,
            strength: Data(
                (0..<SoundLayers.secondCount(durationSeconds: 120)).map { second in
                    stretches.contains { Double(second) >= $0.0 && Double(second) < $0.1 }
                        ? 255 : 0
                }),
            present: stretches.map { SoundLayers.Stretch(startSeconds: $0.0, endSeconds: $0.1) })
    }

    /// The lanes are on the strip's time axis: the voice present from 20 s to 60 s spans
    /// 80 to 240 points, and its entrance and exit tick there; the drums out at 40 s and back
    /// at 50 s tick at 160 and 200. Fails if a tick's x is its seconds unscaled
    /// (`x(event.seconds)` to `event.seconds`), if a stretch ends at its start
    /// (`x($0.endSeconds)` to `x($0.startSeconds)`), or if arrivals and departures swap (the
    /// `true` and `false` of `arrives(_:in:)` exchanged).
    @Test func eachLaneSharesTheStripsTimeAxis() throws {
        var strip = SongStrip()
        let map = Self.layered(
            SoundLayers(
                voice: Self.layer([(20, 60)]), drums: Self.layer([(0, 40), (50, 120)]),
                bass: Self.layer([(0, 120)])))
        _ = strip.show(Self.plan(map), layers: map, width: Self.width)
        #expect(strip.layout.lanes.map(\.part) == [.voice, .drums, .bass])
        #expect(strip.layout.lanesMessage == nil)
        let voice = try #require(strip.layout.lanes[0].reading)
        #expect(voice.reader == .musicUnderstanding)
        #expect(voice.present == [SongStrip.Stretch(from: 80, to: 240)])
        #expect(
            voice.ticks == [
                SongStrip.Tick(x: 80, kind: .voiceEnters, arrives: true),
                SongStrip.Tick(x: 240, kind: .voiceLeaves, arrives: false),
            ])
        // The strength every 2 points, as the curve: none at 5 s, full at 25 s.
        #expect(voice.strength.count == strip.layout.curve.count)
        #expect(voice.strength[10] == 0 && voice.strength[50] == 1)
        let drums = try #require(strip.layout.lanes[1].reading)
        #expect(drums.ticks.map(\.x) == [160, 200] && drums.ticks.map(\.arrives) == [false, true])
        // Present all through, the bass never changes.
        #expect(strip.layout.lanes[2].reading?.ticks == [])
    }

    /// SoundAnalysis, as on a Mac before macOS 27: a voice read and heard nowhere is a lane of
    /// zeros with no stretch, and the drums and the bass, which it doesn't give, are absent.
    /// Fails if a part without a layer gets a reading (`layer(part, of: layers)` to
    /// `layer(part, of: layers) ?? layers.voice`).
    @Test func anAbsentLayerIsNotASilentOne() {
        let silent = SoundLayers.Layer(
            reader: .soundAnalysis,
            strength: Data(count: SoundLayers.secondCount(durationSeconds: 120)), present: [])
        let (lanes, message) = SongStrip.lanes(
            of: Self.layered(SoundLayers(voice: silent)), width: Self.width)
        #expect(message == nil && lanes.map(\.part) == [.voice, .drums, .bass])
        let voice = lanes[0].reading
        #expect(voice?.reader == .soundAnalysis && voice?.present == [] && voice?.ticks == [])
        #expect(voice?.strength.isEmpty == false && voice?.strength.allSatisfy { $0 == 0 } == true)
        #expect(lanes[1].reading == nil && lanes[2].reading == nil)
    }

    /// Before the layers are read the lanes say so; the map with them, after the same plan,
    /// lays the lanes out again; a reader that failed says so. Fails if a new map under the
    /// same plan isn't laid out again (`layers != self.layers ||` dropped from `show`), or if
    /// a failed read reads as one still running (its `layersFailed` return dropped).
    @Test func theLanesWaitForTheLayersAndSayWhenTheReaderFailed() {
        #expect(SongStrip.lanes(of: nil, width: Self.width).message == SongStrip.noLayersMap)
        let map = SongPlanTests.dropMap
        var strip = SongStrip()
        _ = strip.show(Self.plan(map), layers: map, width: Self.width)
        #expect(strip.layout.lanes.isEmpty && strip.layout.lanesMessage == SongStrip.layersWaiting)
        let layered = Self.layered(SoundLayers(voice: Self.layer([(20, 60)])))
        let read = strip.show(Self.plan(map), layers: layered, width: Self.width)
        #expect(read && strip.layout.lanes.count == 3 && strip.layout.lanesMessage == nil)
        let again = strip.show(Self.plan(map), layers: layered, width: Self.width)
        #expect(!again)
        var failed = map
        failed.layersFailed = true
        let failing = strip.show(Self.plan(map), layers: failed, width: Self.width)
        #expect(failing)
        #expect(strip.layout.lanes.isEmpty && strip.layout.lanesMessage == SongStrip.layersFailed)
    }

    // MARK: The panel's lines

    /// The analysis line through each stage the map arrives in. Fails if a failed reader
    /// reads as still running (the `layersFailed` branch dropped), if a first part reads as
    /// waiting for its layers (the `map.deep == nil` branch dropped), or if the parts listed
    /// are all three whatever the reader gave (`filter` dropped), or if a partial map reads
    /// as a first part (the `map.partial` branch dropped).
    @Test func theAnalysisLineFollowsTheMapsStages() {
        var deep = SongPlanTests.dropMap
        deep.deep = SongFollowerTests.deepened(deep).deep
        func status(_ map: SongMap?) -> AnalysisStatus { AnalysisStatus(map: map, playing: true) }
        #expect(AnalysisStatus(map: nil, playing: false) == .nothingPlaying)
        #expect(status(nil) == .mapping)
        #expect(status(SongPlanTests.dropMap) == .deepMapping)
        let partial = SongFollowerTests.partial(90)
        #expect(status(partial) == .partial(90))
        #expect(status(partial).text == "analysis map to 90 s so far, the file being fetched")
        #expect(status(deep) == .readingLayers)
        var failed = deep
        failed.layersFailed = true
        #expect(status(failed) == .layersFailed)
        var heard = deep
        heard.layers = SoundLayers(voice: Self.layer([(20, 60)], reader: .soundAnalysis))
        #expect(status(heard) == .done(.soundAnalysis, [.voice]))
        #expect(status(heard).text == "analysis done, layers from SoundAnalysis: voice")
        heard.layers = SoundLayers(
            voice: Self.layer([]), drums: Self.layer([(0, 120)]), bass: Self.layer([(0, 120)]))
        #expect(status(heard) == .done(.musicUnderstanding, [.voice, .drums, .bass]))
        heard.layers = SoundLayers()
        #expect(status(heard).text == "analysis done, no layer reader on this Mac")
        #expect(status(deep).text == "analysis map and deep map done, layers being read")
    }

    /// An older revision's map, layers and all, reads as standing in while this revision's is
    /// made (ADR 0436). Fails if the `map.stale` branch is dropped: it reads as done.
    @Test func theAnalysisLineSaysAnOlderMapStandsIn() {
        var older = SongPlanTests.dropMap
        older.deep = SongFollowerTests.deepened(older).deep
        older.layers = SoundLayers(voice: Self.layer([(20, 60)], reader: .soundAnalysis))
        older.stale = true
        let status = AnalysisStatus(map: older, playing: true)
        #expect(status == .olderRevision)
        #expect(status.text == "analysis map of an older analysis, this one's being made")
    }

    /// The beat source for each thing the director can count by. Fails if the grid is taken
    /// while the director isn't planning (`planning ? plan : nil` to `plan`), if the map's
    /// tempo shows where it agrees (`> Self.tempoTolerance` to `>= 0`), or if a half tempo
    /// reads as agreeing.
    @Test func theBeatSourceIsWhatTheDirectorCountsBy() {
        let grid = Self.plan(SongPlanTests.dropMap)
        let bpm = grid.map.beats!.bpm
        func source(_ planning: Bool, _ plan: SongPlan?, _ clock: Double, locked: Bool = true)
            -> BeatSource
        {
            BeatSource(
                planning: planning, plan: plan, clockBPM: clock, locked: locked, phraseBeats: 16)
        }
        let gridded = source(true, grid, bpm)
        #expect(gridded.beat == .grid(bpm: bpm, confidence: 0.8) && gridded.mapBPM == nil)
        #expect(gridded.text == "beats map grid 138.0 BPM conf 0.80  phrases counted, 16 beats")
        // Not planning, as with Plan from Map off: the live clock, the map's tempo beside it
        // where they differ.
        let live = source(false, grid, 128)
        #expect(live.beat == .clock(bpm: 128, locked: true) && live.mapBPM == bpm)
        #expect(
            live.text
                == "beats live clock locked 128.0 BPM, map 138.0 BPM  phrases counted, 16 beats")
        #expect(source(false, grid, 137).mapBPM == nil)
        #expect(source(false, grid, bpm / 2).mapBPM == bpm)
        #expect(
            source(false, nil, 120, locked: false).text
                == "beats live clock searching 120.0 BPM  phrases counted, 16 beats")
        // The deep map's sure bars phrase only while the director plans; without a grid the
        // clock counts beside the bars' tempo.
        var barred = DirectorPhraseTests.map(duration: 120) { map in
            DirectorPhraseTests.deep(
                grid: map.beats!, phraseFirstBar: 0, downbeat: 0.8, sections: map.sections)
        }
        #expect(source(true, Self.plan(barred), bpm).phrase == .bars(SongPlan.Phrases.bars))
        #expect(source(false, Self.plan(barred), bpm).phrase == .counted(beats: 16))
        barred.beats = nil
        let bars = source(true, Self.plan(barred), 100)
        #expect(bars.beat == .clock(bpm: 100, locked: true) && bars.mapBPM == bpm)
        #expect(bars.phrase == .bars(SongPlan.Phrases.bars))
    }

    /// The director's source is its last step's choice: none planned before a step, the map's
    /// grid while it plans, the clock with Plan from Map off. Fails if `beatSource` reads
    /// `plan != nil` for whether the director planned.
    @Test func theDirectorsBeatSourceIsItsLastSteps() {
        var director = Director()
        director.useMap(SongPlanTests.dropMap)
        func isGrid() -> Bool {
            if case .grid = director.beatSource.beat { true } else { false }
        }
        #expect(!isGrid())
        _ = director.step(
            features: .untapped, occupancy: nil, dt: 1.0 / 60, base: TuningValues(), position: 10)
        #expect(isGrid())
        var off = TuningValues()
        off[.planFromMap] = 0
        _ = director.step(
            features: .untapped, occupancy: nil, dt: 1.0 / 60, base: off, position: 10.1)
        #expect(!isGrid())
    }

    /// The lanes come from the follower's map on main and the plan through the render queue,
    /// so after a track change the two can be of different tracks: the lanes wait for the
    /// plan's. Fails if `show` lays out the lanes of any map (`sameTrack ? layers : nil` to
    /// `layers`).
    @Test func theLanesWaitForThePlansTrack() {
        let layered = Self.layered(SoundLayers(voice: Self.layer([(20, 60)])))
        let last = SongPlanTests.map(duration: 90, [Part(start: 0, kind: .main, intensity: 0.5)])
        var strip = SongStrip()
        _ = strip.show(Self.plan(last), layers: layered, width: Self.width)
        #expect(strip.layout.lanes.isEmpty && strip.layout.lanesMessage == SongStrip.noLayersMap)
        _ = strip.show(Self.plan(SongPlanTests.dropMap), layers: layered, width: Self.width)
        #expect(strip.layout.lanes.count == 3)
    }

    // MARK: The look

    static let sheets = Look(
        formation: .sheets, palette: .mono, law: .bright, camera: .orbit, arrangement: .paths,
        orbs: 6)

    static func look(progress: Float, since: Float, from: Look = .start) -> LookStatus {
        LookStatus(
            look: sheets, from: from, reason: .section, change: .ease(seconds: 3),
            progress: progress, elapsed: 3 * progress, since: since, arrived: 40)
    }

    /// The look line for a look coming in, with its progress, the moment it is in, and some
    /// time after; a wipe where both looks are library shapes. Fails if the elapsed seconds are
    /// the progress alone (`progress * change.seconds` to `progress`), if the line reads as
    /// done while it eases (`progress < 1` to `progress <= 0`), or if a change between a
    /// library shape and an older formation reads as a wipe (`look.formation.shapeKind !=
    /// .none` dropped).
    @Test func theLookLineReadsTheLookAndItsChange() {
        #expect(
            Self.look(progress: 0.4, since: 1.2).lines == [
                "look Ribbons/Hues/Orbit → Sheets/Mono/Orbit",
                "  ease ■■■■□□□□□□ 1.20 of 3.00 s, section start",
            ])
        #expect(
            Self.look(progress: 1, since: 3).lines == [
                "look Sheets/Mono/Orbit  (was Ribbons/Hues/Orbit)",
                "  arrived 3.0 s ago, section start, ease of 3.00 s",
            ])
        #expect(Self.look(progress: 1, since: 75).lines[1].hasPrefix("  arrived 1:15 ago"))
        var helix = Self.look(progress: 0.5, since: 1.5, from: Self.sheets)
        helix.look.formation = .helix
        #expect(helix.lines[1].hasPrefix("  ease "))
        helix.from.formation = .galaxy
        #expect(helix.lines[1].hasPrefix("  wipe ■■■■■□□□□□ 1.50 of 3.00 s"))
        helix.look.formation = .sheets
        #expect(helix.lines[1].hasPrefix("  ease "))
    }

    /// A mingle's line names it, with its seconds and its live side change, and the director's
    /// status is a mingle while one runs. Fails if the kind reads the change as a wipe or an
    /// ease (`case .mingle: "mingle"` dropped), if the side change is left out (`sides` to
    /// ""), or if `LookStatus.init` reads every change as an ease.
    @Test func aMinglesLookLineNamesItsSides() throws {
        var mingle = Self.look(progress: 0.37, since: 5.1, from: Self.sheets)
        (mingle.look.formation, mingle.from.formation) = (.helix, .galaxy)
        (mingle.change, mingle.elapsed, mingle.reason) = (
            .mingle(seconds: 13.7, sideBars: 2), 5.1, .cut
        )
        #expect(
            mingle.lines[1]
                == "  mingle ■■■□□□□□□□ 5.10 of 13.70 s, sides every 2.0 bars, phrase cut")
        var director = Director()
        _ = director.step(
            features: .untapped, occupancy: nil, dt: 0.25, base: TuningValues(), position: 10)
        director.nextLook(base: TuningValues())
        _ = director.step(
            features: .untapped, occupancy: nil, dt: 0.25, base: TuningValues(), position: 10.25)
        let state = try #require(director.mingleState)
        #expect(
            director.lookStatus.change
                == .mingle(seconds: state.length, sideBars: director.looks.mingleSideBars))
        #expect(director.looks.mingleSideBars > 0)
    }

    /// The look's arrival on the strip, at 40 s of 120 in 480 points, and while it comes in
    /// a band from there to the playhead. Fails if the band runs to the arrival's x
    /// (`max(playhead, x)` to `x`), or stays once the look has come in (`look.isChanging ?
    /// … : nil` to the band always).
    @Test func theLookMarkSitsAtItsArrivalWithItsBandToThePlayhead() {
        var strip = SongStrip()
        _ = strip.show(Self.plan(SongPlanTests.dropMap), layers: nil, width: Self.width)
        let coming = strip.now(at: 41, leadBeats: 8, look: Self.look(progress: 0.3, since: 1))
        #expect(coming.look == SongStrip.LookMark(x: 160, bandTo: 164))
        let come = strip.now(at: 50, leadBeats: 8, look: Self.look(progress: 1, since: 10))
        #expect(come.look == SongStrip.LookMark(x: 160, bandTo: nil))
        var unknown = Self.look(progress: 1, since: 10)
        unknown.arrived = nil
        #expect(strip.now(at: 50, leadBeats: 8, look: unknown).look == nil)
    }

    /// The director's look status is its own state at its last step: the look and the one it
    /// left, the change's progress and length, and where in the track it came, known from the
    /// next step with a position. Fails if `from` isn't set in `LookDirector.change`, or if
    /// the arrival is that step's position (`- Double(sinceLook)` dropped).
    @Test func theDirectorsLookStatusIsItsLastSteps() {
        var director = Director()
        let base = TuningValues()
        func step(at position: Double?) {
            _ = director.step(
                features: .untapped, occupancy: nil, dt: 0.25, base: base, position: position)
        }
        step(at: 10)
        director.nextLook(base: base)
        let before = director.looks.look
        director.nextLook(base: base)
        var status = director.lookStatus
        #expect(status.look == director.looks.look && status.from == before)
        #expect(status.reason == .hand && status.progress == 0 && status.arrived == nil)
        step(at: nil)
        step(at: 10.5)
        status = director.lookStatus
        #expect(status.progress == director.looks.progress && status.progress > 0)
        #expect(status.since == director.sinceLook && status.since == 0.5)
        let lead = Double(base.float(.mapLead))
        #expect(
            abs(status.arrived! - (10.25 - lead)) < 1e-9, "\(String(describing: status.arrived))")
    }

    /// A change cut short by the next names the look it came from and how far it had gone,
    /// and a wipe is read from every shape in the picture. Fails if `LookDirector` keeps no
    /// change cut short (`progress < 1 ? (from, progress) : nil` to `nil`), or if the kind
    /// reads only the look it leaves (`+ [earlier?.from.formation]…` dropped).
    @Test func aChangeCutShortNamesTheLookItCameFrom() {
        var looks = LookDirector()
        var random = SeededRandom(seed: 1)
        looks.change(.section, traits: .neutral, fixed: nil, over: 10, random: &random)
        let cut = looks.look
        looks.step(dt: 3)
        looks.change(.hand, traits: .neutral, fixed: nil, over: 4, random: &random)
        let status = LookStatus(looks, since: 0, arrived: nil)
        #expect(status.earlier == LookStatus.Earlier(from: .start, progress: 0.3))
        #expect(
            status.lines[0]
                == "look Ribbons → \(cut.formation.label) (30% in) → "
                + LookStatus.label(looks.look))
        var shapes = Self.look(progress: 0.5, since: 1.5, from: Self.sheets)
        shapes.look.formation = .helix
        shapes.earlier = LookStatus.Earlier(from: Look.start, progress: 0.4)
        shapes.earlier?.from.formation = .galaxy
        #expect(shapes.lines[1].hasPrefix("  wipe "))
    }

    /// A comeback shortens a change's ease: its length is the seconds it takes, while it runs
    /// and after. Fails if the length is the planned seconds (`looks.elapsed + (1 -
    /// looks.progress) * looks.easeTime` to `looks.seconds`), or if the seconds run aren't
    /// counted (`elapsed + min(dt, …)` to `elapsed`).
    @Test func aComebacksShorterEaseShowsItsOwnLength() {
        var looks = LookDirector()
        var random = SeededRandom(seed: 1)
        looks.change(.section, traits: .neutral, fixed: nil, over: 12, random: &random)
        looks.step(dt: 0.5, fastest: 1)
        let running = LookStatus(looks, since: 0.5, arrived: nil)
        #expect(running.change == .ease(seconds: 1) && running.elapsed == 0.5)
        looks.step(dt: 0.5, fastest: 1)
        looks.step(dt: 0.5)
        let done = LookStatus(looks, since: 1.5, arrived: nil)
        #expect(done.change == .ease(seconds: 1) && done.lines[1].hasSuffix("ease of 1.00 s"))
    }

    /// A new track forgets the last one's arrival, which its strip would otherwise mark until
    /// the first change. Fails without `lookArrival` cleared in `startTrack`.
    @Test func aNewTrackForgetsTheLooksArrival() {
        var director = Director()
        _ = director.step(
            features: .untapped, occupancy: nil, dt: 0.25, base: TuningValues(), position: 10)
        #expect(director.lookStatus.arrived != nil)
        director.startTrack(nil, seed: 1)
        #expect(director.lookStatus.arrived == nil)
    }
}
