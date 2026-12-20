import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// A drop planned where the music steps up, not where the sections put its boundary
/// (`SongPlan.stepSeconds(into:map:)`), on generated maps at 138 BPM.
@Suite struct DropStepTests {
    static let beat = 60.0 / 138
    static let duration = 90.0
    static let boundary = 44.4

    /// A map whose raw intensity follows `raw` and is averaged over 3 s as the map's is, with
    /// a main part to `boundary` and the largest drop after it.
    static func map(_ raw: (Double) -> Float) -> SongMap {
        let count = SongMap.frameCount(durationSeconds: duration)
        let values = (0..<count).map { raw(Double($0) / SongMap.framesPerSecond) }
        let smoothed = centeredMean(values, radius: SongMapBuilder.smoothingRadius)
        let frames = smoothed.map {
            SongMap.Frame(intensity: $0, level: 0.6 + 0.35 * $0, low: 0.5, onsetRate: 8)
        }
        let sections = [
            SongSection(
                startSeconds: 0, endSeconds: boundary, kind: .main, intensity: 0.2, rise: 0),
            SongSection(
                startSeconds: boundary, endSeconds: duration, kind: .drop, intensity: 0.9,
                rise: 0.7, dropRank: 1),
        ]
        return SongMap(
            durationSeconds: duration, frames: frames,
            beats: BeatGrid(
                firstSeconds: 0, beatSeconds: beat, count: Int(duration / beat), confidence: 0.8),
            sections: sections,
            character: SongCharacter(calm: 0.1, hardness: 0.9, drops: 1, pace: 0.7))
    }

    static func dropSeconds(_ map: SongMap) -> Double {
        SongPlan.dropSeconds(of: map.sections[1], map: map)
    }

    /// The music steps at 43.0 and the sections' boundary is at the end of its averaged ramp,
    /// 44.4: the drop is planned on the beat nearest the step, not the first beat after the
    /// boundary.
    @Test func aDropIsPlannedOnTheStep() {
        let at = Self.dropSeconds(Self.map { $0 < 43.0 ? 0.2 : 0.9 })
        #expect(abs(at - 43.0) <= Self.beat / 2 + 1e-9, "\(at)")
        let grid = Self.map { _ in 0 }.beats!
        #expect(abs(grid.seconds(ofBeat: grid.nearestBeat(to: at)) - at) < 1e-9)
    }

    /// With the step after the boundary, or a build rising over 20 s into it, the drop stays on
    /// the first beat on or after the boundary.
    @Test func noStepKeepsTheFirstBeat() {
        let first = SongPlan.beatOnOrAfter(Self.boundary, in: Self.map { _ in 0 }.beats)
        #expect(Self.dropSeconds(Self.map { $0 < Self.boundary + 0.5 ? 0.2 : 0.9 }) == first)
        let build = Self.map { seconds in
            Float(min(max((seconds - 24.4) / 20, 0), 1)) * 0.7 + 0.2
        }
        #expect(Self.dropSeconds(build) == first)
    }
}
