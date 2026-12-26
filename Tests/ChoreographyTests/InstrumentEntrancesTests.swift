import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// Instruments coming in and going out (`InstrumentEntrances`) and Entrance Answer
/// (`EntranceAnswer`, ADR 0479), on generated maps at 138 BPM whose sound names are written.
@Suite(.largeStack) struct InstrumentEntrancesTests {
    static let bar = 4 * SongPlanTests.beat

    /// A minute of one main part with the piano at 0.8 in the seconds `piano` holds, on
    /// `parts` if given.
    static func map(
        piano: (Int) -> Bool,
        parts: [SongPlanTests.Part] = [SongPlanTests.Part(start: 0, kind: .main, intensity: 0.8)]
    ) throws -> SongMap {
        try ScoreLeadsTests.named(SongPlanTests.map(duration: 60, parts)) { second in
            piano(second) ? ["piano": 0.8, "music": 1] : ["music": 1]
        }
    }

    /// The piano in from 28 s, bar 17, to 46 s.
    static func pianoIn() throws -> SongMap { try map { (28..<46).contains($0) } }

    /// A piano rising on bar 17 and holding is one entrance there, sure and standing well
    /// over the track's level, and its exit is on the bar where it falls; the plan answers it.
    @Test func aPianoComingInIsOneEntranceAndOneExit() throws {
        let map = try Self.pianoIn()
        let found = InstrumentEntrances.entrances(in: map)
        #expect(found.count == 1, "\(found)")
        let entrance = try #require(found.first)
        #expect(entrance.family == .keys && abs(entrance.seconds - 16 * Self.bar) < 1e-6)
        let exit = try #require(entrance.exit)
        #expect(abs(exit - 46) <= Self.bar, "\(entrance)")
        #expect(entrance.confidence > 0.6 && entrance.size == 1, "\(entrance)")
        #expect(SongPlan(map: map, families: [], phraseBeats: 32).entrances == [entrance])
    }

    /// The acid line comes in on the bar nearest the first stretch of its course, a whole
    /// entrance, and goes out on the bar nearest its end, with no names read; the plan answers
    /// it. Fails without the course's entrance.
    @Test func theAcidLineComesInWhereItsCourseBegins() throws {
        var map = SongFollowerTests.deepened(
            SongPlanTests.map(
                duration: 60,
                [
                    SongPlanTests.Part(start: 0, kind: .main, intensity: 0.8)
                ]))
        map.deep?.acid = Course(
            values: [Float](repeating: 0.5, count: 60),
            heard: (0..<60).map { (28..<46).contains($0) },
            heldSeconds: 4, durationSeconds: 60)
        let found = InstrumentEntrances.entrances(in: map)
        #expect(found.count == 1, "\(found)")
        let entrance = try #require(found.first)
        #expect(entrance.family == .acid && abs(entrance.seconds - 16 * Self.bar) < 1e-6)
        #expect(abs(try #require(entrance.exit) - 46) <= Self.bar && entrance.size == 1)
        #expect(SongPlan(map: map, families: [], phraseBeats: 32).entrances == [entrance])
    }

    /// A piano heard for a second, or for the whole track, comes in nowhere.
    @Test func aFlickerOrAConstantIsNone() throws {
        #expect(InstrumentEntrances.entrances(in: try Self.map { $0 == 20 }).isEmpty)
        #expect(InstrumentEntrances.entrances(in: try Self.map { _ in true }).isEmpty)
    }

    /// Where a section starts on the piano's bar, the section answers it: the plan drops it.
    @Test func anEntranceOnABoundaryIsDropped() throws {
        let map = try Self.map(
            piano: { (28..<46).contains($0) },
            parts: [
                SongPlanTests.Part(start: 0, kind: .main, intensity: 0.5),
                SongPlanTests.Part(start: 16 * Self.bar, kind: .main, intensity: 0.8),
            ])
        #expect(InstrumentEntrances.entrances(in: map).count == 1)
        #expect(SongPlan(map: map, families: [], phraseBeats: 32).entrances.isEmpty)
    }

    /// Raised, the hue leans and the swell rises on the entrance's bar and not before, and
    /// the lean is gone a bar after its lead ends; at 0 the direction is that of the map with
    /// no names, the marker 0 throughout.
    @Test func theHueLeanAndTheSwellLandOnTheBar() throws {
        let map = try Self.pianoIn()
        let at = 16 * Self.bar
        func run(_ lever: Double, _ map: SongMap)
            -> (frames: [Direction], aims: [Float], views: [Float])
        {
            var base = TuningValues()
            base[.entranceAnswer] = lever
            // Under Part Leads the lead wanes instead (ADR 0635, `PartClaimsTests`).
            base[.partLeads] = 0
            var director = Director(seed: 3)
            director.useMap(map)
            var frames: [Direction] = []
            var (aims, views) = ([Float](), [Float]())
            for index in 0..<Int(50 * DirectorTests.fps) {
                let time = Double(index) / DirectorTests.fps
                frames.append(
                    director.step(
                        features: DirectorTests.hard(time), occupancy: nil,
                        dt: Float(1 / DirectorTests.fps), base: base, position: time))
                aims.append(director.swellAim)
                views.append(director.cuts.viewLean)
            }
            return (frames, aims, views)
        }
        let raised = run(1, map)
        let off = run(0, map)
        let before = Int((at - 0.05) * DirectorTests.fps)
        let led = Int((at + Self.bar) * DirectorTests.fps)
        #expect(raised.aims[..<before].allSatisfy { $0 == 0 })
        #expect(raised.aims[Int((at + 0.05) * DirectorTests.fps)] > 0.2)
        #expect(raised.frames[before] == off.frames[before])
        #expect(raised.frames[led].instrumentEntrance > 0.9)
        #expect(raised.frames[led].baseHue != off.frames[led].baseHue)
        let gone = Int((at + (EntranceAnswer.leadBars + 3) * Self.bar) * DirectorTests.fps)
        #expect(raised.frames[gone].instrumentEntrance < 0.1)
        #expect(off.frames.allSatisfy { $0.instrumentEntrance == 0 })
        #expect(off.aims.allSatisfy { $0 == 0 })
        // The camera's lean has hardly begun on the entrance's bar and is a close view's later.
        #expect(raised.views[Int((at + 0.05) * DirectorTests.fps)] < 0.05)
        #expect(raised.views[Int((at + 6 * Self.bar) * DirectorTests.fps)] > 0.8)
        #expect(off.views.allSatisfy { $0 == 0 })
    }

    /// An eased move draws a nearer view while a piano leads and a further one under strings,
    /// on a shape's views and without, never beyond the range or the sizes it draws among; a
    /// cut is drawn as before. Mutation: `drawShot` or `gentleDistance` not leaned fails.
    @Test func theNextEasedMoveLeansToAViewThatSuitsTheInstrument() {
        #expect(InstrumentEntrances.Family.keys.isClose)
        #expect(!InstrumentEntrances.Family.strings.isClose)
        let seeds = UInt32(1)...100
        func drawn(_ lean: Float, _ formation: Formation, cut: Bool = false) -> [Float] {
            seeds.map { seed in
                var cuts = CameraCuts(seed: seed)
                cuts.viewLean = lean
                let moment = CameraCuts.Moment(formation: formation)
                if cut {
                    cuts.cut(
                        to: formation.shotViews, moment: moment, jumpCut: false, turning: 0)
                    return cuts.cutDistance
                }
                cuts.startRotation(formation.shotViews, moment: moment, beats: 8)
                return cuts.tween!.toDistance
            }
        }
        for formation in [Formation.torus, .director] {
            let (near, even, far) = (
                drawn(1, formation), drawn(0, formation), drawn(-1, formation)
            )
            func mean(_ values: [Float]) -> Float { values.reduce(0, +) / Float(values.count) }
            #expect(mean(near) < mean(even) - 0.05, "\(formation)")
            #expect(mean(far) > mean(even) + 0.05, "\(formation)")
            #expect(near.min()! >= even.min()! - 0.01 && far.max()! <= even.max()! + 0.01)
        }
        #expect(drawn(1, .torus, cut: true) == drawn(0, .torus, cut: true))
    }

    /// Strings strengthen the flow and hats open the grain, with the light nearly as it was; one
    /// taking over from the other steps nothing, and both leave the flock at rest after.
    @Test func stringsCarryTheFlowAndHatsOpenTheGrain() {
        func entrance(_ family: InstrumentEntrances.Family, from: Double, to: Double)
            -> InstrumentEntrances.Entrance
        {
            InstrumentEntrances.Entrance(
                seconds: from, family: family, exit: to, confidence: 1, standing: 1)
        }
        let entrances = [
            entrance(.strings, from: 2, to: 30), entrance(.hats, from: 12, to: 20),
        ]
        let still = Direction(base: TuningValues())
        var answer = EntranceAnswer()
        var frames: [Direction] = []
        for index in 0..<(60 * 60) {
            _ = answer.step(
                entrances, at: Double(index) / 60, lever: 1, seed: 3, barSeconds: 2, dt: 1 / 60)
            var direction = still
            answer.apply(to: &direction)
            frames.append(direction)
        }
        func grain(_ direction: Direction) -> Float { direction.orchestrated[.separation] }
        let (strings, hats) = (frames[Int(11.9 * 60)], frames[Int(17.9 * 60)])
        #expect(strings.flowStrength > still.flowStrength * 1.25 && grain(strings) == grain(still))
        #expect(grain(hats) > grain(still) * 1.3 && hats.flowStrength < strings.flowStrength)
        #expect(frames.allSatisfy { $0.light <= still.light * 1.05 })
        #expect(frames.last!.flowStrength == still.flowStrength)
        #expect(grain(frames.last!) == grain(still))
        for value in [{ $0.flowStrength }, grain, { $0.spread }] as [(Direction) -> Float] {
            let steps = zip(frames, frames.dropFirst()).map { abs(value($1) - value($0)) }
            #expect(steps.max()! < 0.03, "\(steps.max()!)")
        }
    }

    /// Applause loosens the body and opens its grain for its length, with no hue lean.
    @Test func applauseLoosensTheBodyForItsLength() throws {
        let map = try ScoreLeadsTests.named(
            SongPlanTests.map(
                duration: 60, [SongPlanTests.Part(start: 0, kind: .main, intensity: 0.8)])
        ) { second in (28..<50).contains(second) ? ["applause": 0.9, "music": 1] : ["music": 1] }
        func frames(_ lever: Double) -> [DirectorTests.Frame] {
            var base = TuningValues()
            base[.entranceAnswer] = lever
            return DirectorTests.run(
                seconds: 46, base: base, director: Director(seed: 3), map: map,
                source: DirectorTests.hard)
        }
        let (raised, off) = (frames(1), frames(0))
        let inside = Int(45 * DirectorTests.fps)
        #expect(raised[inside].direction.instrumentEntrance > 0.9)
        #expect(raised[inside].direction.spread > off[inside].direction.spread)
        #expect(
            raised[inside].direction.orchestrated[.separation]
                > off[inside].direction.orchestrated[.separation])
        #expect(raised[inside].direction.baseHue == off[inside].direction.baseHue)
    }
}
