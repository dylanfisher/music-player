import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// The drums or the bass coming back inside a part, read from their layer's strength
/// (`LayerReturns`, `SongPlan.layerReturns(of:events:)`), and the rank-1 arrival after a
/// breakdown on a track with drops (`Score.arrivalAfterBreakdown(of:planned:)`), on
/// generated layers and maps.
@Suite(.largeStack) struct LayerReturnTests {
    static let duration = 60.0
    static let beat = SongPlanTests.beat

    /// A drums layer of `duration` seconds whose strength each second is `strength` of it.
    static func layer(duration: Double = duration, _ strength: (Int) -> Float)
        -> SoundLayers.Layer
    {
        let seconds = SoundLayers.secondCount(durationSeconds: duration)
        return SoundLayers.Layer(
            reader: .musicUnderstanding,
            strength: Data((0..<seconds).map { UInt8((strength($0) * 255).rounded()) }),
            present: [])
    }

    /// A map of one main part at `intensity` with `drums`.
    static func map(intensity: Float = 0.9, drums: SoundLayers.Layer) -> SongMap {
        var map = SongPlanTests.map(
            duration: duration, [SongPlanTests.Part(start: 0, kind: .main, intensity: intensity)])
        map.layers = SoundLayers(drums: drums)
        return map
    }

    /// The drums at 0.7, out to 0.15 from 20 s to 32 s, back at 0.75: one return at 32 s, not
    /// an entry; planned on the beat nearest it, larger than a bass return, with a light
    /// burst in an intense part and none in a quiet one.
    @Test func aReturnIsFoundOnADipAndComeback() throws {
        let drums = Self.layer { (20..<32).contains($0) ? 0.15 : $0 < 20 ? 0.7 : 0.75 }
        let steps = LayerReturns.steps(of: drums)
        #expect(steps.count == 1, "\(steps)")
        let step = try #require(steps.first)
        #expect(abs(step.seconds - 32) < 0.01 && !step.entry, "\(step)")
        let planned = SongPlan.layerReturns(of: Self.map(drums: drums), events: [])
        let back = try #require(planned.first)
        #expect(planned.count == 1 && abs(back.seconds - 32) <= Self.beat / 2 + 1e-9)
        #expect(back.size > SongPlan.bassReturnSizes.upperBound && back.burst)
        #expect(back.part == .drumsLayer)
        let quiet = SongPlan.layerReturns(of: Self.map(intensity: 0.4, drums: drums), events: [])
        #expect(quiet.count == 1 && quiet.allSatisfy { !$0.burst })
    }

    /// A steady layer that wobbles by 0.2 has no return, nor does a drum fill of 3 s out of a
    /// quiet stretch; a kick that comes in and holds is an entry, and one that holds only 6 s
    /// isn't.
    @Test func aSteadyLayerOrAFillHasNoReturn() {
        #expect(LayerReturns.steps(of: Self.layer { $0 % 2 == 0 ? 0.6 : 0.8 }).isEmpty)
        #expect(LayerReturns.steps(of: Self.layer { (30..<33).contains($0) ? 0.8 : 0.1 }).isEmpty)
        let entry = LayerReturns.steps(of: Self.layer { $0 >= 30 ? 0.8 : 0.05 })
        #expect(entry.count == 1 && entry.first?.entry == true, "\(entry)")
        #expect(LayerReturns.steps(of: Self.layer { (30..<36).contains($0) ? 0.8 : 0.05 }).isEmpty)
    }

    /// A return within a bar of a planned event, or with the event inside its low stretch, is
    /// the event's.
    @Test func aReturnAtAnEventIsTheEvents() {
        let map = Self.map(drums: Self.layer { (20..<32).contains($0) ? 0.15 : 0.7 })
        func event(at seconds: Double) -> SongPlan.Event {
            SongPlan.Event(kind: .drop(rank: 1), seconds: seconds, section: 0, size: 1)
        }
        #expect(SongPlan.layerReturns(of: map, events: [event(at: 31)]).isEmpty)
        #expect(SongPlan.layerReturns(of: map, events: [event(at: 28)]).isEmpty)
        #expect(SongPlan.layerReturns(of: map, events: [event(at: 45)]).count == 1)
    }

    /// On a track with a drop, the map's rank-1 arrival after a breakdown is planned, a
    /// lesser swell, and the drop keeps its size; one after a main part isn't.
    @Test func aRankOneArrivalAfterABreakdownIsPlannedOnATrackWithDrops() {
        func plan(before: SongSection.Kind) -> [SongPlan.Event] {
            SongPlan(
                map: SongPlanTests.map(
                    duration: 120,
                    [
                        SongPlanTests.Part(start: 0, kind: .main, intensity: 0.5),
                        SongPlanTests.Part(start: 20, kind: .drop, intensity: 0.95, dropRank: 1),
                        SongPlanTests.Part(start: 50, kind: before, intensity: 0.1),
                        SongPlanTests.Part(start: 70, kind: .main, intensity: 0.9, arrivalRank: 1),
                    ]), families: [], phraseBeats: 16
            ).events
        }
        let events = plan(before: .breakdown)
        #expect(events.map(\.kind) == [.drop(rank: 1), .arrival(rank: 1)], "\(events)")
        #expect(events.map(\.size) == [1, SongPlan.lesserSize])
        #expect(plan(before: .main).map(\.kind) == [.drop(rank: 1)])
    }

    /// The voice and the bass coming in together at 30 s, each by under 0.3, are one arrival,
    /// smaller than a layer's return, and the breakdown they start is heard as a main part;
    /// the voice alone, or parts that leave after 4 s, are none.
    @Test func smallPartsComingInTogetherAreAnArrival() throws {
        func part(from: Int = 30, to: Int = 60) -> SoundLayers.Layer {
            Self.layer { (from..<to).contains($0) ? 0.19 : 0.02 }
        }
        func map(_ layers: SoundLayers) -> SongMap {
            var map = SongPlanTests.map(
                duration: Self.duration,
                [
                    SongPlanTests.Part(start: 0, kind: .main, intensity: 0.8),
                    SongPlanTests.Part(start: 30, kind: .breakdown, intensity: 0.64),
                ])
            map.layers = layers
            return map
        }
        let together = map(SoundLayers(voice: part(), bass: part()))
        let plan = SongPlan(map: together, families: [], phraseBeats: 16)
        let back = try #require(plan.score.bassReturns.first)
        #expect(plan.score.bassReturns.count == 1 && back.part == .together)
        #expect(abs(back.seconds - 30) <= Self.beat && back.size < 0.8, "\(back)")
        #expect(plan.map.sections.map(\.kind) == [.main, .main])
        for layers in [
            SoundLayers(voice: part()),
            SoundLayers(voice: part(to: 34), bass: part(to: 34)),
            SoundLayers(voice: part(), bass: part(from: 40)),
        ] {
            #expect(SongPlan.layerReturns(of: map(layers), events: []).isEmpty)
        }
    }

    /// The director answers a drums return in an intense part on its beat with the return's
    /// lift and a light burst; at Bass Return 0 with neither.
    @Test func theDirectorAnswersAReturnWithALightBurst() throws {
        let map = Self.map(drums: Self.layer { (14..<22).contains($0) ? 0.1 : 0.8 })
        func play(_ base: TuningValues) -> [(seconds: Double, direction: Direction)] {
            let fps = 20.0
            var director = DirectorPhraseTests.director(map, at: 16, base: base)
            return (1...Int(10 * fps)).map { index in
                let time = 16 + Double(index) / fps
                return (
                    time,
                    director.step(
                        features: DirectorTests.hard(time), occupancy: nil, dt: Float(1 / fps),
                        base: base, position: time)
                )
            }
        }
        let frames = play(TuningValues())
        let answer = try #require(frames.first { $0.direction.bassReturn > 0 })
        #expect(abs(answer.seconds - 22) <= Self.beat, "\(answer.seconds)")
        #expect(answer.direction.burst > 0)
        var off = TuningValues()
        off[.bassReturn] = 0
        #expect(play(off).allSatisfy { $0.direction.bassReturn == 0 && $0.direction.burst == 0 })
    }
}
