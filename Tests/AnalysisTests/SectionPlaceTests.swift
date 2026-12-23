import Foundation
import Testing

@testable import Analysis

/// A section starts on the beat the music steps on (ADR 0527), on generated feature curves at
/// 128 BPM whose change is at 60 s, a beat: the onset density and the intensity averaged over
/// 3 s as the map's are, the bands and the level not.
@Suite struct SectionPlaceTests {
    static let frameSeconds = SongMap.frameSeconds
    static let dimensions = SongMapBuilder.profileDimensions
    static let beat = 60.0 / 128
    static let step = 60.0

    /// Each section's start in `duration` seconds of music whose energy follows `energy`,
    /// every band carrying it by its own share, with the bands' beat in it, or at `held`.
    static func starts(
        duration: Double = 120, held: Float? = nil, _ energy: (Double) -> Float
    ) -> [Double] {
        let count = Int(duration / frameSeconds)
        let raw = (0..<count).map { energy(Double($0) * frameSeconds) }
        let smooth = centeredMean(raw, radius: SongMapBuilder.smoothingRadius)
        var profiles: [Float] = []
        for frame in 0..<count {
            let phase = (Double(frame) * frameSeconds / beat).truncatingRemainder(dividingBy: 1)
            for band in 0..<(dimensions - 1) {
                let kick: Float = band < 4 && phase < 0.4 ? 1.3 : 1
                profiles.append((held ?? raw[frame]) * kick * (0.4 + 0.03 * Float(band)))
            }
            profiles.append(SectionFinder.onsetWeight * smooth[frame])
        }
        return SectionFinder.sections(
            profiles: profiles, dimensions: dimensions, intensity: smooth,
            hitRate: [Float](repeating: 3, count: count), level: raw,
            frameSeconds: frameSeconds, durationSeconds: duration,
            beat: TrackBeat(
                grid: BeatGrid(
                    firstSeconds: 0, beatSeconds: beat, count: Int(duration / beat),
                    confidence: 0.8), spans: nil),
            allowsDrops: true
        ).map(\.startSeconds)
    }

    /// The changes a section starts at: a plain step; one at the end of a filter opening over
    /// 8 s; one whose bass goes on climbing for 4 s after the drums; one after a bar's thin
    /// fill; and a breakdown after a bar's loud fill.
    enum Change: CaseIterable {
        case step, afterARamp, thenAClimb, afterAThinFill, afterALoudFill

        func energy(_ seconds: Double) -> Float {
            let since = seconds - SectionPlaceTests.step
            let isIn = since > -1e-6
            let isFill = !isIn && since >= -4 * SectionPlaceTests.beat - 1e-6
            switch self {
            case .step: return isIn ? 0.9 : 0.3
            case .afterARamp:
                return isIn ? 0.9 : 0.2 + 0.25 * Float(min(max((since + 8) / 8, 0), 1))
            case .thenAClimb:
                return isIn ? 0.45 + 0.45 * Float(min(since / 4, 1)) : 0.2
            case .afterAThinFill: return isIn ? 0.9 : isFill ? 0.1 : 0.5
            case .afterALoudFill: return isIn ? 0.2 : isFill ? 0.9 : 0.6
            }
        }
    }

    @Test(arguments: Change.allCases) func aSectionStartsOnTheStep(_ change: Change) {
        let starts = Self.starts(change.energy)
        #expect(starts.count == 2, "\(change): \(starts)")
        #expect(abs(starts.last! - Self.step) <= Self.beat + 1e-6, "\(change): \(starts)")
    }

    /// Inside a section read again on its own, a 15 s break's two sides are on their beats,
    /// also where only the level falls and the bands hold.
    @Test(arguments: [nil, Float(0.7)])
    func aBreakInALongSectionStartsAndEndsOnItsBeats(held: Float?) {
        let starts = Self.starts(duration: 200, held: held) {
            $0 >= 90 - 1e-6 && $0 < 105 - 1e-6 ? 0.45 : 0.8
        }
        #expect(starts.count == 3, "\(starts)")
        guard starts.count == 3 else { return }
        #expect(abs(starts[1] - 90) <= Self.beat + 1e-6, "\(starts)")
        #expect(abs(starts[2] - 105) <= Self.beat + 1e-6, "\(starts)")
    }

    /// A fade over 12 s has no step, so its section keeps the middle of the change.
    @Test func aSlowFadeKeepsItsPlace() {
        let starts = Self.starts { 0.2 + 0.7 * Float(min(max(($0 - 54) / 12, 0), 1)) }
        #expect(starts.count == 2, "\(starts)")
        #expect(abs(starts.last! - 60) <= 2 * Self.beat, "\(starts)")
    }
}
