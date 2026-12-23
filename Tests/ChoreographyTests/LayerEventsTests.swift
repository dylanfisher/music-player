import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// The voice, drum and bass events of a map's sound layers (ADR 0279).
@Suite struct LayerEventsTests {
    static let duration = 100.0

    /// A layer of `reader` present over `stretches` of a track `duration` long.
    static func layer(_ stretches: [(Double, Double)], reader: SoundLayers.Reader = .soundAnalysis)
        -> SoundLayers.Layer
    {
        SoundLayers.Layer(
            reader: reader,
            strength: Data(count: SoundLayers.secondCount(durationSeconds: duration)),
            present: stretches.map { SoundLayers.Stretch(startSeconds: $0.0, endSeconds: $0.1) })
    }

    static func events(_ layers: SoundLayers?, bars: DeepMap.Bars? = nil) -> LayerEvents {
        LayerEvents(layers: layers, bars: { _ in bars }, durationSeconds: duration)
    }

    static func summary(_ events: LayerEvents) -> [String] {
        events.events.map {
            "\($0.kind.rawValue) \($0.seconds) for \($0.holdSeconds)\($0.snapped ? " snapped" : "")"
        }
    }

    /// A gap of a second inside the voice doesn't end it, a blip of two seconds isn't an
    /// entrance, and the track's end isn't the voice leaving. Fails if the join over a short
    /// gap is dropped (`< hold` to `< 0`), if short stretches are kept (no `removeAll`), or if
    /// `events(from:to:)` takes its start (`>` to `>=`).
    @Test func theVoiceEntersAndLeavesOnceTheChangeHolds() {
        let events = Self.events(
            SoundLayers(voice: Self.layer([(10, 30), (31, 40), (50, 52), (60, 100)])))
        #expect(
            Self.summary(events) == [
                "voice enters 10.0 for 30.0", "voice leaves 40.0 for 20.0",
                "voice enters 60.0 for 40.0",
            ])
        #expect(events.events(from: 10, to: 40).map(\.kind) == [.voiceLeaves])
        #expect(events.presence(at: 30.5) == LayerEvents.Presence(voice: true))
        #expect(events.presence(at: 51).voice == false)
    }

    /// No layers, a voice all through (its edges a second short), and a voice never present
    /// give no event, and a part without a layer has no presence. Fails if a short absence at
    /// the track's start isn't joined to the stretch after it (`first.start < hold` to
    /// `false`).
    @Test func aMissingWholeOrSilentLayerGivesNone() {
        #expect(Self.events(nil).events.isEmpty)
        #expect(Self.events(nil).presence(at: 5) == LayerEvents.Presence())
        let whole = Self.events(SoundLayers(voice: Self.layer([(1, 99.5)])))
        #expect(whole.events.isEmpty, "\(Self.summary(whole))")
        #expect(whole.presence(at: 0.5) == LayerEvents.Presence(voice: true))
        let silent = Self.events(SoundLayers(voice: Self.layer([])))
        #expect(silent.events.isEmpty)
        #expect(silent.presence(at: 50) == LayerEvents.Presence(voice: false))
    }

    /// Four seconds of drums in the intro, then none until the beat, are no dropout and no
    /// return; drums that played 20 s drop out for 3 s and come back. The bass's gap of a
    /// second and a half is no dropout, its ten seconds are. Fails without the drums' 8 s
    /// before a dropout (`part == .bass ||` to `true ||`).
    @Test func theDrumsDropOutOnlyAfterTheyHavePlayed() {
        let events = Self.events(
            SoundLayers(
                voice: Self.layer([]),
                drums: Self.layer([(2, 6), (20, 40), (43, 100)], reader: .musicUnderstanding),
                bass: Self.layer([(0, 30), (31.5, 50), (60, 100)], reader: .musicUnderstanding)))
        #expect(
            Self.summary(events) == [
                "drums out 40.0 for 3.0", "drums back 43.0 for 57.0", "bass out 50.0 for 10.0",
                "bass back 60.0 for 40.0",
            ])
        #expect(
            events.presence(at: 41) == LayerEvents.Presence(voice: false, drums: false, bass: true))
    }

    /// Bars of 2 s from 1 s in: a voice entering at 10.6 s moves to the bar line at 11 s; one
    /// leaving at 30.2 s moves to 31 s on a grid that reaches it and keeps its time past the
    /// grid's end, and without bars both keep theirs. Fails if the bar is rounded down
    /// (`.rounded()` to `.rounded(.down)`) or a bar line further than half a bar is taken
    /// (no distance guard).
    @Test func aChangeMovesToTheNearestBarLineWithinHalfABar() {
        func bars(beats: Int) -> DeepMap.Bars {
            DeepMap.Bars(
                grid: BeatGrid(firstSeconds: 0.5, beatSeconds: 0.5, count: beats, confidence: 1),
                beatsPerBar: 4, firstDownbeat: 1, meterConfidence: 1, downbeatConfidence: 1,
                phraseBars: 8, phraseFirstBar: 0, phraseConfidence: 1, doubledByMids: 0,
                halfTimeFeel: 0)
        }
        let voice = SoundLayers(voice: Self.layer([(10.6, 30.2)]))
        #expect(
            Self.summary(Self.events(voice, bars: bars(beats: 200))) == [
                "voice enters 11.0 for 20.0 snapped", "voice leaves 31.0 for 69.0 snapped",
            ])
        #expect(
            Self.summary(Self.events(voice, bars: bars(beats: 40))) == [
                "voice enters 11.0 for 19.2 snapped", "voice leaves 30.2 for 69.8",
            ])
        #expect(
            Self.summary(Self.events(voice)).map { $0.hasSuffix("snapped") } == [false, false])
    }
}
