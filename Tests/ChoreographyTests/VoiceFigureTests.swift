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
    /// weight eases out to exactly 0, so the steer pass skips it again. Fails if the off hold
    /// is left out (`offSeconds` made 0) or the weight never snaps to 0 (`gone` made 0).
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
        #expect(try weight(["singing": 0.8, "music": 0.9]) > 0.5)
        #expect(try weight(nil) > 0.5)
        var figure = VoiceFigure()
        for _ in 0..<120 {
            figure.step(Self.sung(0.9), heard: true, named: 0.1, fade: 1, dt: Self.dt)
        }
        #expect(!figure.isOn)
    }
}
