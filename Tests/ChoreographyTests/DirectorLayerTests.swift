import Foundation
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography

/// What the director answers of the map's sound layers (ADR 0279), on the hand-built maps of
/// `DirectorPhraseTests`: one main part of 60 s with bars at 138 BPM.
@Suite(.largeStack) struct DirectorLayerTests {
    static let duration = 60.0

    /// A layer present over `stretches`.
    static func layer(_ stretches: [(Double, Double)], duration: Double = duration)
        -> SoundLayers.Layer
    {
        SoundLayers.Layer(
            reader: .musicUnderstanding,
            strength: Data(count: SoundLayers.secondCount(durationSeconds: duration)),
            present: stretches.map { SoundLayers.Stretch(startSeconds: $0.0, endSeconds: $0.1) })
    }

    /// The main part with `layers`.
    static func map(_ layers: SoundLayers?) -> SongMap {
        var map = DirectorPhraseTests.map(duration: duration) {
            DirectorPhraseTests.deep(
                grid: $0.beats!, phraseFirstBar: 0, downbeat: 0.9, sections: $0.sections)
        }
        map.layers = layers
        return map
    }

    /// The drums out from 20 s to 36 s, the bass from 24 s to 34 s, and the voice in from
    /// 20 s to 50 s, each alone.
    static let drums = SoundLayers(drums: layer([(0, 20), (36, 60)]))
    static let bass = SoundLayers(bass: layer([(0, 24), (34, 60)]))
    static let voice = SoundLayers(voice: layer([(20, 50)]))

    /// What the answers read of `map`'s layers and its plan.
    static func schedule(_ map: SongMap) -> LayerAnswers.Schedule {
        LayerAnswers.Schedule(
            events: LayerEvents(map: map), plan: SongPlan(map: map, families: [], phraseBeats: 16))
    }

    /// The values the renderer reads, `tunes`, at `at`, playing `map` from `at - 4` with
    /// `features`, the hard music by default.
    static func read(
        _ map: SongMap, at: Double, _ tunes: [Tune],
        features: (Double) -> LiveFeatures = DirectorTests.hard, base: TuningValues = TuningValues()
    ) -> [Float] {
        let fps = 20.0
        var director = DirectorPhraseTests.director(map, at: at - 4)
        var direction: Direction?
        for index in 1...Int(4 * fps) {
            let time = at - 4 + Double(index) / fps
            direction = director.step(
                features: features(time), occupancy: nil, dt: Float(1 / fps),
                base: base, position: time)
        }
        let tuning = DirectedTuning(base: base, direction: direction)
        return tunes.map { tuning.float($0) }
    }

    /// The drums' dropout reaches the renderer with the swarm's noise higher than with no
    /// layers (the spread is at its most on this hard part either way). Fails if `apply`
    /// drops the noise line.
    @Test func theDrumsOutReachTheRenderer() {
        let out = Self.read(Self.map(Self.drums), at: 30, [.swarmJitter])
        let plain = Self.read(Self.map(nil), at: 30, [.swarmJitter])
        #expect(out[0] > plain[0], "\(out) \(plain)")
    }

    /// With the intensity's push on the spread off, so the spread has room, the drums' dropout
    /// reaches the renderer spread wider; their return, a quarter beat after their bar, reaches it gathered: the
    /// spread lower and the orbs' pull higher. Fails if `apply` drops the drums' share from
    /// the spread's line, or the return's from the pull's.
    @Test func theDrumsOutAndBackMoveTheSpreadAndThePull() throws {
        var base = TuningValues()
        base[.dynamicSpread] = 0
        let out = Self.read(Self.map(Self.drums), at: 30, [.spread], base: base)
        let plain = Self.read(Self.map(nil), at: 30, [.spread], base: base)
        #expect(out[0] > plain[0], "\(out) \(plain)")
        let back =
            try #require(
                LayerEvents(map: Self.map(Self.drums)).events.first { $0.kind == .drumsBack }
            ).seconds + SongPlanTests.beat / 4
        let gathered = Self.read(Self.map(Self.drums), at: back, [.spread, .orbAttraction])
        let loose = Self.read(Self.map(nil), at: back, [.spread, .orbAttraction])
        #expect(gathered[0] < loose[0] && gathered[1] > loose[1], "\(gathered) \(loose)")
    }

    /// The bass's dropout reaches the renderer with the orbs' pull lower. Fails if `apply`
    /// drops the bass's share from the pull's line.
    @Test func theBassOutReachesTheRenderer() {
        let out = Self.read(Self.map(Self.bass), at: 30, [.orbAttraction])
        let plain = Self.read(Self.map(nil), at: 30, [.orbAttraction])
        #expect(out[0] < plain[0], "\(out) \(plain)")
    }

    /// The voice reaches the renderer with the orbs' pull higher. Fails if `apply` drops the
    /// voice's share from the pull's line.
    @Test func theVoiceReachesTheRenderer() {
        let sung = Self.read(Self.map(Self.voice), at: 30, [.orbAttraction])
        let plain = Self.read(Self.map(nil), at: 30, [.orbAttraction])
        #expect(sung[0] > plain[0], "\(sung) \(plain)")
    }

    /// A seek into the middle of the drums' and the bass's dropouts shows them within a beat.
    /// Fails if `followBeats` is a bar (4) in place of a quarter beat.
    @Test func aSeekIntoADropoutShowsItWithinABeat() {
        let map = Self.map(SoundLayers(drums: Self.drums.drums, bass: Self.bass.bass))
        var director = DirectorPhraseTests.director(map, at: 10)
        let beat = SongPlanTests.beat
        for index in 1...Int(beat * 20) + 1 {
            let time = 30 + Double(index) / 20
            _ = director.step(
                features: DirectorTests.hard(time), occupancy: nil, dt: 0.05,
                base: TuningValues(), position: time, seeks: 1)
        }
        #expect(director.layers.drums.value > 0.9 && director.layers.bass.value > 0.9)
    }

    /// The drums back within the give-way window of a fake are left to it, as is the end of
    /// their dropout; the same return with a main part in place of the fake tightens the
    /// flock. Fails if `target`'s `open` is always 1.
    @Test func aReturnBesideAPlannedEventIsLeftToThePlan() {
        let layers = SoundLayers(drums: Self.layer([(0, 70), (80, 120)], duration: 120))
        func target(fake: Bool, at seconds: Double) -> LayerAnswers.Target {
            var map = DirectorLeadInTests.onlyFake(fake)
            map.layers = layers
            return Self.schedule(map).target(at: seconds)
        }
        #expect(target(fake: true, at: 80.2).back == 0 && target(fake: true, at: 79).drums == 0)
        #expect(target(fake: false, at: 80.2).back > 0.5 && target(fake: false, at: 79).drums > 0.9)
    }

    /// A bass dropout of 6 s does nothing; one of 10 s does. Fails if `target` answers every
    /// bass dropout (no `bassLeastSeconds`).
    @Test func aShortBassDropoutDoesNothing() {
        func bass(_ back: Double, at seconds: Double) -> Float {
            let map = Self.map(SoundLayers(bass: Self.layer([(0, 24), (back, 60)])))
            return Self.schedule(map).target(at: seconds).bass
        }
        #expect(bass(30, at: 27) == 0)
        #expect(bass(34, at: 29) > 0.9)
    }

    /// A map with only a voice layer, as below macOS 27, answers the voice after a quiet
    /// stretch, on over a gap of 7 s, and nothing of the drums or the bass. Fails if
    /// `voiced` drops the `answering` branch that carries a stretch over a short gap.
    @Test func aMapWithOnlyAVoiceAnswersTheVoice() {
        let map = Self.map(SoundLayers(voice: Self.layer([(20, 40), (47, 58)])))
        let schedule = Self.schedule(map)
        let sung = schedule.target(at: 50)
        #expect(sung.voice > 0.9 && sung.drums == 0 && sung.back == 0 && sung.bass == 0)
        #expect(schedule.target(at: 10) == LayerAnswers.Target())
    }

    /// A track change drops the last track's events and eases its answers out. Fails if
    /// `Director.startTrack` doesn't start the layers over.
    @Test func aTrackChangeClearsTheLayers() {
        var director = DirectorPhraseTests.director(Self.map(Self.drums), at: 30)
        #expect(director.layers.events != nil)
        director.startTrack(nil, seed: 2)
        #expect(director.layers.events == nil)
        for index in 1...20 {
            _ = director.step(
                features: DirectorTests.hard(Double(index) / 20), occupancy: nil, dt: 0.05,
                base: TuningValues())
        }
        #expect(director.layers.drums.value < 0.01)
    }
}
