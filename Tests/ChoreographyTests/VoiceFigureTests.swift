import TestSupport
import Testing

@testable import Analysis
@testable import Choreography

/// The voice's figure (99w4b, ADR 0321): on once a voice is sure for long enough, through a
/// phrase's gaps, off once none is, its weight eased and its height the voice's pitch.
@Suite(.largeStack) struct VoiceFigureTests {
    static let dt: Float = 1.0 / 60

    static func sung(_ confidence: Float, hertz: Float = 330) -> VocalFeatures {
        VocalFeatures(confidence: confidence, pitchHz: hertz, syllable: 0.5, vibrato: 0.5)
    }

    /// Steps `figure` through `seconds` of `vocal`.
    static func run(_ figure: inout VoiceFigure, _ vocal: VocalFeatures, seconds: Float) {
        for _ in 0..<Int((seconds / dt).rounded()) {
            figure.step(vocal, heard: true, fade: 1, dt: dt)
        }
    }

    /// A sure voice must hold for half a second before the figure comes on, and a confidence
    /// between the two thresholds never starts it. Fails if the hold is left out
    /// (`crossed >= onSeconds` made `crossed >= 0`).
    @Test func aVoiceMustHoldBeforeTheFigureComesOn() {
        var figure = VoiceFigure()
        Self.run(&figure, Self.sung(0.5), seconds: 5)
        #expect(!figure.isOn && figure.weight == 0)
        Self.run(&figure, Self.sung(0.9), seconds: 0.4)
        #expect(!figure.isOn && figure.weight == 0)
        #expect(figure.target(seconds: 3) == .zero)
        Self.run(&figure, Self.sung(0.9), seconds: 0.2)
        #expect(figure.isOn)
        Self.run(&figure, Self.sung(0.9), seconds: 3)
        #expect(figure.weight > 0.9, "\(figure.weight)")
        #expect(figure.target(seconds: 3).w == figure.weight)
    }

    /// A gap shorter than a second keeps the figure; a longer silence turns it off and its
    /// weight eases out to exactly 0, so the steer pass skips it again. Fails if the weight
    /// never snaps to 0 (the snap under `gone` dropped).
    @Test func theFigureHoldsThroughAGapAndGoesWhenTheVoiceDoes() {
        var figure = VoiceFigure()
        Self.run(&figure, Self.sung(0.9), seconds: 3)
        Self.run(&figure, Self.sung(0.1), seconds: 0.8)
        #expect(figure.isOn)
        Self.run(&figure, Self.sung(0.9), seconds: 1)
        Self.run(&figure, Self.sung(0.1), seconds: 1.2)
        #expect(!figure.isOn)
        #expect(figure.weight > 0 && figure.weight < 1, "eases out, \(figure.weight)")
        Self.run(&figure, Self.sung(0.1), seconds: 15)
        #expect(figure.weight == 0)
        #expect(figure.target(seconds: 20) == .zero)
    }

    /// Untapped, the detector's confidence is heard as none, and a higher voice sits higher.
    /// Fails if `heard` is ignored (`sure` made `vocal.confidence`).
    @Test func anUntappedVoiceIsNoneAndAHigherVoiceSitsHigher() {
        var untapped = VoiceFigure()
        for _ in 0..<300 { untapped.step(Self.sung(0.9), heard: false, fade: 1, dt: Self.dt) }
        #expect(!untapped.isOn && untapped.weight == 0)
        var low = VoiceFigure()
        var high = VoiceFigure()
        Self.run(&low, Self.sung(0.9, hertz: 150), seconds: 3)
        Self.run(&high, Self.sung(0.9, hertz: 700), seconds: 3)
        #expect(high.height > low.height + 0.2, "\(low.height) to \(high.height)")
    }

    /// The gate (99w3b, ADR 0324): a sure detector brings the figure on only where the stored
    /// map names a voice, through the director planning from the map; with no names it is the
    /// detector alone. Fails if the director leaves the names out (`named:` made nil in
    /// `stepVoice`) or the figure ignores them (`gated` made true).
    @Test func theMapsNamesGateTheDetector() throws {
        func weight(_ heard: [String: Double]?) throws -> Float {
            let map = try heard.map { try TrackReadingTests.named(TrackReadingTests.plain, $0) }
            let frames = DirectorTests.run(
                seconds: 6, map: map ?? TrackReadingTests.plain
            ) { seconds in
                var features = DirectorTests.pattern(seconds)
                features.vocal = Self.sung(0.9)
                return features
            }
            return frames.last!.direction.voice.w
        }
        #expect(try weight(["music": 0.9]) == 0)
        #expect(try weight(["singing": 0.8, "music": 0.9]) > 0.25)
        #expect(try weight(nil) > 0.25)
        var figure = VoiceFigure()
        for _ in 0..<120 {
            figure.step(Self.sung(0.9), heard: true, named: 0.1, fade: 1, dt: Self.dt)
        }
        #expect(!figure.isOn)
    }

    /// Where the map has a voice layer it alone decides (ADR 0485): present, the figure comes
    /// on with the detector silent; absent, a sure detector doesn't bring it on. Fails if the
    /// layer is ignored (`if let layer` dropped).
    @Test func theMapsVoiceLayerDecidesWhereThereIsOne() {
        var sung = VoiceFigure()
        for _ in 0..<180 {
            sung.step(Self.sung(0, hertz: 0), heard: true, layer: true, fade: 1, dt: Self.dt)
        }
        #expect(sung.isOn && sung.weight > 0.9, "\(sung.weight)")
        var absent = VoiceFigure()
        for _ in 0..<180 {
            absent.step(Self.sung(0.9), heard: true, layer: false, fade: 1, dt: Self.dt)
        }
        #expect(!absent.isOn && absent.weight == 0)
        // The detector still shapes it: its pitch lifts it and its cues swell it.
        #expect(absent.height != 0 && absent.swell > 0.4, "\(absent.height) \(absent.swell)")
    }

    /// Through the director, a map whose voice layer is present from 10 s to 30 s and from
    /// 31 s to 45 s brings the figure on with the detector at 0, holds it over the gap of a
    /// second, and eases it out after 45 s; the same map without the layer never brings it on.
    /// Fails if `stepVoice` leaves the layer out (`layer:` made nil).
    @Test func theDirectorTakesTheFigureFromTheMapsVoiceLayer() {
        func weights(_ layers: SoundLayers?) -> [Float] {
            let map = DirectorLayerTests.map(layers)
            let frames = DirectorTests.run(seconds: 55, map: map) { seconds in
                var features = DirectorTests.hard(seconds)
                features.vocal = Self.sung(0, hertz: 0)
                return features
            }
            return [8, 25, 30.5, 31, 44, 54].map { at in
                frames.first { $0.time >= at }!.direction.voice.w
            }
        }
        let voice = SoundLayers(
            voice: DirectorLayerTests.layer([(10, 30), (31, 45)]))
        let layered = weights(voice)
        #expect(layered[0] == 0, "\(layered)")
        #expect(layered[1...4].allSatisfy { $0 > 0.9 }, "\(layered)")
        #expect(layered[5] < 0.1, "\(layered)")
        #expect(weights(nil).allSatisfy { $0 == 0 })
    }
}
