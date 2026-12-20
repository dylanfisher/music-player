import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// The camera's tier read from the part playing, not the whole track (`PartReading`, ADR
/// 0457), on a generated hard track: a quiet intro, then a main part whose kick comes in
/// 15 s after it starts.
@Suite struct PartTierTests {
    static let kick = 75

    /// A hard track of 120 s: an intro at 0.05 to 60 s, a main part at 0.95 after it, the
    /// drums' layer at 0.1 until `kick` s and 0.8 after.
    static let plan: SongPlan = {
        var map = SongPlanTests.map(
            duration: 120,
            [
                SongPlanTests.Part(start: 0, kind: .intro, intensity: 0.05),
                SongPlanTests.Part(start: 60, kind: .main, intensity: 0.95),
            ])
        map.layers = SoundLayers(
            drums: LayerReturnTests.layer(duration: 120) { $0 < kick ? 0.1 : 0.8 })
        return SongPlan(map: map, families: [], phraseBeats: 16)
    }()

    static func tier(at seconds: Double) -> CameraTier {
        CameraTier(
            hardness: PartReading(plan: plan, position: seconds, live: 0.5).hardness(of: 0.9),
            calm: 0.1)
    }

    /// The intro and the main part before its kick are filmed as medium music, the main part
    /// after the kick as hard; with no map the director's intensity reads the part the same
    /// way.
    @Test func theTierFollowsThePart() {
        #expect(Self.tier(at: 30) == .medium)
        #expect(Self.tier(at: 65) == .medium)
        #expect(Self.tier(at: Double(Self.kick) + 1) == .hard)
        func live(_ intensity: Float) -> CameraTier {
            CameraTier(
                hardness: PartReading(plan: nil, position: nil, live: intensity).hardness(of: 0.9),
                calm: 0.1)
        }
        #expect(live(0.1) == .medium && live(0.9) == .hard)
    }

    /// The part's hardness crossing up mid-section turns the tier hard within a frame, before
    /// the next section's start; a softening still waits for it
    /// (`CameraTierTests.theTierHoldsThroughADipAndChangesAtASectionsStart`).
    @Test func aRiseMidSectionChangesTheTierAtOnce() {
        var cuts = CameraCuts(seed: 3)
        var index = 0
        func run(seconds: Float, hardness: Float) {
            for _ in 0..<Int(seconds / CameraTierTests.dt) {
                _ = cuts.step(
                    dt: CameraTierTests.dt,
                    moment: CameraTierTests.moment(index, hardness: hardness, calm: 0.1), rate: 1)
                index += 1
            }
        }
        // Sections start every 32 s.
        run(seconds: 36, hardness: 0.2)
        #expect(cuts.tier == .medium)
        run(seconds: 2 * CameraTierTests.dt, hardness: 0.9)
        #expect(cuts.tier == .hard)
    }
}
