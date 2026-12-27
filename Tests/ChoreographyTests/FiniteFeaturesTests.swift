import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// A sound value, or a frame's time, with no number is stopped where the features come in, so
/// no follower of the director's keeps it (plan entry 4j, ADR 0423).
@Suite(.largeStack) struct FiniteFeaturesTests {
    typealias Value = WritableKeyPath<LiveFeatures, Float>

    /// Every value of the features, a vector's lanes each.
    static var values: [Value] {
        (0..<16).flatMap { [\LiveFeatures.bands[$0], \.pitchClasses[$0]] }
            + (0..<8).map { \.notes[$0] }
            + (0..<3).flatMap { [\LiveFeatures.onsets[$0], \.stereo.pan[$0]] }
            + [
                \.level, \.piano, \.stereo.width, \.stereo.onsetBias, \.stereo.widening,
                \.vocal.confidence, \.vocal.pitchHz, \.vocal.syllable, \.vocal.vibrato,
                \.vocal.open.band, \.vocal.open.syllable, \.vocal.open.vibrato,
                \.vocal.open.pitchHz, \.vocal.open.openness, \.vocal.open.noise,
                \.accents.hiHatPulse, \.accents.hiHatRate, \.accents.accentStrength,
                \.synth.acidFrequency, \.synth.acidResonance, \.synth.acidSweepVelocity,
                \.synth.acidTravel,
                \.synth.motifConfidence, \.synth.motifFrequency, \.synth.motifResonance,
                \.synth.motifChanged, \.melody.key, \.melody.confidence,
                \.melody.share,
            ] + sweeps + hits
    }

    static var sweeps: [Value] {
        [\LiveFeatures.stereo.midSweep, \.stereo.highSweep].flatMap {
            (path: WritableKeyPath<LiveFeatures, PanMotion>) -> [Value] in
            [
                path.appending(path: \.rateHz), path.appending(path: \.depth),
                path.appending(path: \.confidence), path.appending(path: \.offset),
            ]
        } + [
            \.sweep.resonanceHz, \.sweep.bassHz, \.sweep.prominenceDB, \.sweep.extentOctaves,
            \.sweep.cycleSeconds, \.sweep.confidence,
        ]
    }

    static var hits: [Value] {
        [
            \.drums.kick, \.drums.snare, \.drums.hat, \.drums.kickConfidence,
            \.drums.snareConfidence, \.drums.hatConfidence, \.drums.snareLateSeconds,
            \.drums.hatLateSeconds, \.drums.tom, \.drums.tomPitchHz, \.drums.tomStep, \.drums.clap,
            \.drums.tomLateSeconds, \.drums.clapLateSeconds,
            \.echo.gapSeconds, \.echo.feedback, \.echo.confidence, \.echo.heard!.share,
            \.echo.heard!.seconds,
        ]
    }

    /// The pattern's features with an echo's repeat, so each value is there to spoil.
    static func heard(_ seconds: Double) -> LiveFeatures {
        var features = TestPattern.at(seconds)
        features.echo.heard = EchoReading.Repeat(share: 0.5, seconds: 0.3)
        return features
    }

    /// How many floats `value` holds, all the way down.
    static func floats(in value: Any) -> Int {
        switch value {
        case is Float: return 1
        case is SIMD3<Float>: return 3
        case is SIMD8<Float>: return 8
        case is SIMD16<Float>: return 16
        default: return Mirror(reflecting: value).children.reduce(0) { $0 + floats(in: $1.value) }
        }
    }

    /// Each value in turn is NaN or infinite for one frame in 12 of a loud pattern, and the
    /// director's direction is finite on every frame; the same frame given straight to a director
    /// leaves it with no number for good. Fails if a value, a new one too, isn't guarded.
    @Test func aValueWithNoNumberNeverReachesTheDirector() {
        let values = Self.values
        #expect(Self.floats(in: Self.heard(0)) == values.count)
        func isFinite(_ direction: Direction) -> Bool {
            !String(describing: direction).contains(/[ (](-?inf|-?nan)\b/)
        }
        var (director, shaping) = (Director(seed: 3), AudioShaping())
        let base = TuningValues()
        for index in 0..<(12 * (values.count + 1)) {
            var live = Self.heard(Double(index) / 60)
            let spoiled = index % 12 == 11 && index / 12 < values.count
            if spoiled { live[keyPath: values[index / 12]] = index % 24 > 12 ? .nan : .infinity }
            let features = shaping.features(
                live: live, mode: .live, smoothingSeconds: base[.audioSmoothing], dt: 1.0 / 60)
            #expect(shaping.mended.count == (spoiled ? 1 : 0), "value \(index / 12)")
            let direction = director.step(
                features: features, occupancy: nil, dt: 1.0 / 60, base: base)
            #expect(isFinite(direction), "value \(index / 12), \(shaping.mended)")
        }
        var bad = Self.heard(0)
        bad.level = .nan
        _ = director.step(features: bad, occupancy: nil, dt: 1.0 / 60, base: base)
        let after = director.step(
            features: Self.heard(0), occupancy: nil, dt: 1.0 / 60, base: base)
        #expect(!isFinite(after))
    }

    /// An ordinary frame passes as it is, a bad value takes the last frame's, and a bad hit is
    /// none, not the last one struck again. Fails if a finite frame is touched.
    @Test func onlyTheBadValueIsReplaced() {
        var (first, second) = (Self.heard(0), Self.heard(0.1))
        let untouched = second
        first.drums.kick = 0.9
        #expect(second.mend(from: first).isEmpty && second == untouched)
        (second.level, second.drums.snare) = (.nan, -.infinity)
        #expect(second.mend(from: first) == ["the level", "the drums"])
        #expect(second.level == first.level && second.drums == .none)
        #expect(second.bands == untouched.bands)
    }

    /// A frame time with no number steps the screen's interval and leaves the averages finite.
    @Test func aFrameTimeWithNoNumberStepsTheScreensInterval() {
        for timestep in [TimestepMode.measured, .smoothed, .fixed] {
            var model = VisualizerModel(particles: 1000)
            let steps = [1, .nan, 1.02, 1.03].map {
                model.step(now: $0, nominal: 0.01, timestep: timestep, halving: true) ?? .nan
            }
            #expect(steps.allSatisfy { $0.isFinite && $0 > 0 }, "\(steps)")
            #expect(model.frameSeconds?.isFinite == true && !model.mendedStep)
        }
    }

    /// Values replaced are journaled at their onset, by name, not on each frame they go on.
    @Test func aReplacedValueIsJournaledOnce() throws {
        var watch = MendedWatch()
        let asks = [[], ["level"], ["level"], [], ["bands"]].map { watch.onset($0) }
        #expect(asks == [nil, .notFinite(["level"]), nil, nil, .notFinite(["bands"])])
        let event = try #require(asks[1])
        let text = FrameJournal.text(
            FrameJournal.Dump(entries: [.init(time: 1, entry: .event(event))], end: 1),
            refresh: 1.0 / 60)
        #expect(text.contains("no finite number for level"))
    }
}
