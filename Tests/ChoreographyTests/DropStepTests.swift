import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// A drop is planned on its section's first beat, which the map puts where the music steps (ADR
/// 0527): the averaged intensity's ramp before it doesn't move it again.
@Test func aDropIsPlannedOnItsSectionsBeat() {
    let step = 100 * SongPlanTests.beat
    let map = SongPlanTests.map(
        duration: 90,
        [
            SongPlanTests.Part(start: 0, kind: .main, intensity: 0.2),
            SongPlanTests.Part(start: step, kind: .drop, intensity: 0.9, dropRank: 1),
        ])
    let frames = (0..<map.frameCount).map(map.frame)
    let averaged = centeredMean(frames.map(\.intensity), radius: SongMapBuilder.smoothingRadius)
    let ramped = SongMap(
        durationSeconds: map.durationSeconds,
        frames: zip(frames, averaged).map {
            SongMap.Frame(intensity: $1, level: $0.level, low: $0.low, onsetRate: $0.onsetRate)
        }, beats: map.beats, sections: map.sections, character: map.character)
    #expect(SongPlan.dropSeconds(of: ramped.sections[1], map: ramped) == step)
}
