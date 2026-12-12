import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// The riff and the drums' pattern run live by the director on its beat clock (99v-c, ADR
/// 0261), on scripted features.
@Suite struct DirectorTrackersTests {
    static let fps = DirectorTests.fps
    /// 150 BPM, off the riff's 120 BPM of seconds, so a riff counted in seconds misreads it.
    static let beatSeconds = 0.4
    /// A four-beat figure of eighth notes, no two alike.
    static let figure: [Float] = [60, 62, 64, 65, 67, 69, 71, 72]

    /// A kick on every beat, as a low onset and as a drum hit, under the figure as the melody
    /// and the chroma.
    static func features(_ seconds: Double) -> LiveFeatures {
        let since = seconds.truncatingRemainder(dividingBy: beatSeconds)
        let kick = Float(exp(-since / 0.15))
        var bands = SIMD16<Float>(repeating: 0.5)
        for band in 0..<5 { bands[band] = 0.6 + 0.3 * kick }
        var made = LiveFeatures(
            bands: bands, level: 0.8, onsets: SIMD3(kick, 0, 0), isTapped: true)
        let key = figure[Int(seconds / (beatSeconds / 2)) % figure.count]
        made.melody = MelodyReading(key: key, confidence: 0.8)
        made.pitchClasses[Int(key) % 12] = 0.5
        if since < 1 / fps {
            made.drums = DrumReading(
                kick: 0.8, snare: 0, hat: 0, kickConfidence: 0.4, snareConfidence: 0,
                hatConfidence: 0)
        }
        return made
    }

    /// A director that heard 20 s of it.
    static func heard() -> Director {
        var director = Director()
        for frame in 0..<Int(20 * fps) {
            _ = director.step(
                features: features(Double(frame) / fps), occupancy: nil, dt: Float(1 / fps),
                base: TuningValues())
        }
        return director
    }

    /// Locked on the kick, the riff counts the figure in the clock's beats, not in seconds.
    @Test func theRiffCountsOnTheBeatClock() throws {
        let director = Self.heard()
        try #require(director.clock.isLocked && abs(director.clock.bpm - 150) < 3)
        let riff = director.trackers.riff
        #expect(!riff.inSeconds && riff.figureBeats == 4 && riff.figureConfidence >= 0.5, "\(riff)")
    }

    /// The live drums reach the pattern: a kick on every beat is four on the floor.
    @Test func thePatternHearsTheLiveDrums() {
        let pattern = Self.heard().trackers.pattern
        #expect(pattern.fourOnTheFloor, "\(pattern)")
    }

    /// A seek starts them over: what was heard before it says nothing of where it landed.
    @Test func aSeekStartsThemOver() {
        var director = Self.heard()
        _ = director.step(
            features: Self.features(20), occupancy: nil, dt: Float(1 / Self.fps),
            base: TuningValues(), seeks: 1)
        #expect(director.trackers.riff.figureBeats == 0, "\(director.trackers.riff)")
        #expect(!director.trackers.pattern.fourOnTheFloor, "\(director.trackers.pattern)")
    }
}
