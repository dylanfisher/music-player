import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// A heavy kick heard over little else hits as a loud part's kick does (item 23, part 3): the
/// floor's size by the kick's weight and the drive, its fall, and on a planned breakdown with
/// a lone kick the kick's waves against Lone Kick 0.
@Suite(.largeStack) struct LoneKickTests {
    static let dt: Float = 1.0 / 60
    static let beat: Float = 0.5

    /// A heavy kick over silence sets the whole floor; a light kick, a loud part or Lone Kick 0
    /// set none; and the floor falls by e over half a beat. Fails if the drive or the kick's
    /// weight is left out of the floor.
    @Test func theFloorFollowsTheKicksWeightAndTheQuiet() {
        func floor(strength: Float, drive: Float, lever: Float = 1) -> Float {
            var lone = LoneKick()
            lone.step(
                heard: true, strength: strength, drive: drive, lever: lever, beat: Self.beat,
                dt: Self.dt)
            return lone.floor
        }
        #expect(abs(floor(strength: 0.55, drive: 0) - LoneKick.most) < 1e-5)
        #expect(floor(strength: 0.1, drive: 0) == 0)
        #expect(floor(strength: 0.55, drive: 0.6) == 0)
        #expect(floor(strength: 0.55, drive: 0, lever: 0) == 0)
        #expect(floor(strength: 0.35, drive: 0.3) > 0.1)
        #expect(floor(strength: 0.35, drive: 0.3) < 0.5 * LoneKick.most)
        var lone = LoneKick()
        lone.step(heard: true, strength: 1, drive: 0, lever: 1, beat: Self.beat, dt: Self.dt)
        let frames = Int((LoneKick.fallBeats * Self.beat / Self.dt).rounded())
        for _ in 0..<frames {
            lone.step(heard: false, strength: 1, drive: 0, lever: 1, beat: Self.beat, dt: Self.dt)
        }
        #expect(abs(lone.floor - LoneKick.most / Float(M_E)) < 0.01, "\(lone.floor)")
    }

    /// Hard music, then a planned breakdown from 60 to 80 s where only a heavy kick plays,
    /// every other beat, then the drop.
    static func breakdownKick(_ seconds: Double) -> LiveFeatures {
        guard seconds >= 60, seconds < 80 else { return SongPlanTests.lull(seconds) }
        let period = 2 * SongPlanTests.beat
        let since = (seconds - 60).truncatingRemainder(dividingBy: period)
        let kick = Float(exp(-since / 0.12))
        var features = LiveFeatures(
            bands: SIMD16(repeating: 0.2), level: 0.3 + 0.2 * kick,
            onsets: SIMD3(kick, 0, 0), isTapped: true)
        for band in Orbs.lowBands { features.bands[band] = 0.3 + 0.5 * kick }
        if since < 1 / SongPlanTests.fps {
            features.drums = DrumReading(
                kick: 0.5, snare: 0, hat: 0, kickConfidence: 0.4, snareConfidence: 0,
                hatConfidence: 0)
        }
        return features
    }

    /// On the planned breakdown each lone kick's wave, once the drive has fallen, is several
    /// times its size at Lone Kick 0, where the drive leaves it near nothing; on the loud part
    /// before, where the drive's own kick carries the beat, the waves are the same. Fails if `stepDrumWaves` doesn't
    /// take the floor before it sizes the wave.
    @Test func aLoneKickInABreakdownThrowsALargerWave() {
        func waves(_ lever: Double, _ span: ClosedRange<Double>) -> [Float] {
            var base = TuningValues()
            base[.loneKick] = lever
            // Which sets a floor of its own under the same kick.
            base[.drumPresence] = 0
            let run = SongPlanTests.run(
                seconds: 67, map: SongPlanTests.dropMap, base: base, source: Self.breakdownKick)
            return run.frames.filter { span.contains($0.time) && $0.direction.kickWave > 0 }
                .map(\.direction.kickWave)
        }
        // From about 67 s the build before the drop at 80 s holds the flock, and the wave
        // gives way to it.
        let lone = waves(1, 62...66.5)
        let before = waves(0, 62...66.5)
        #expect(lone.count >= 4, "\(lone)")
        #expect(lone.count == before.count, "\(lone) \(before)")
        let mean = lone.reduce(0, +) / Float(max(lone.count, 1))
        let old = before.reduce(0, +) / Float(max(before.count, 1))
        #expect(mean > 0.2 && mean > 4 * old, "\(mean) \(old)")
        #expect(waves(1, 30...58) == waves(0, 30...58))
    }
}
