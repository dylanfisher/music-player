import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// A track with a grid is planned as before the plan read spans (ADR 0529), value for value.
@Suite struct SteadyPlanTests {
    /// Everything a plan says of `map`, played through at 20 steps a second.
    static func read(_ map: SongMap) -> String {
        var plan = SongPlan(map: map, families: [], phraseBeats: 16, seed: 7)
        var said = "\(plan.score) \(plan.camera) \(plan.turns) \(plan.entrances) \(plan.entering)"
        // The reading's shares are in a dictionary, whose order is no one's.
        said += "\(plan.traits) \(plan.partShifts) \(String(describing: plan.reading.top))"
        said += plan.summary
        for index in 0..<Int(map.durationSeconds * 20) {
            let at = Double(index) / 20
            said += "\(plan.advance(to: at, dt: 0.05, leadBeats: 16)) \(plan.beat(at: at) ?? -1)"
            said += "\(plan.opensSection(at: at)) \(plan.isFirstBeat(at: at))"
        }
        // What a found drop adds to an event (ADRs 0541 and 0560), which these maps have none of.
        return said.replacingOccurrences(of: ", found: nil, from: nil, swelling: 0.0", with: "")
            // Nor one held for its cycle's turn (ADR 0545).
            .replacingOccurrences(of: ", isHeld: false", with: "")
            // Nor a return for the camera's memory (ADR 0583).
            .replacingOccurrences(of: ", returns: [:]", with: "")
            // Nor how intense a drop is in itself, which it is whole until it fires (ADR 0593).
            .replacingOccurrences(of: ", stature: 1.0", with: "")
    }

    /// A map with a drop and no deep map, and one with sure bars and the drums' courses. The
    /// hash is the plans' before.
    @Test func aTrackWithAGridKeepsItsPlan() {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for map in [
            SongPlanTests.dropMap,
            DrumEntranceMusic(bpm: 128, away: 8, onSection: true).map,
        ] {
            for byte in Self.read(map).utf8 {
                hash = (hash ^ UInt64(byte)) &* 0x0000_0100_0000_01b3
            }
        }
        #expect(String(hash, radix: 16) == "275950206b82ce1b")
    }
}
