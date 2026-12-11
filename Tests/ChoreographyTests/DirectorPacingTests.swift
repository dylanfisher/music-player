import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// The pace the director keeps its drifted values to (`Director.Paced`, ADR 0260).
extension DirectorTests {
    /// At a drift depth of 0 the pace changes nothing: over 300 s of the test pattern and of
    /// hard music, the director's drifted values are bit for bit the ones a second director
    /// gives unpaced, its pace started over every frame, which hands the values through.
    @Test(arguments: [false, true])
    func noDriftLeavesEveryValueUnpaced(hard: Bool) {
        var base = TuningValues()
        base[.driftDepth] = 0
        var paced = Director()
        var unpaced = Director()
        var shaping = AudioShaping()
        var differing: [String] = []
        for index in 0..<Int(300 * Self.fps) {
            let time = Double(index) / Self.fps
            let features = shaping.features(
                live: hard ? Self.hard(time) : Self.pattern(time), mode: .live,
                smoothingSeconds: base[.audioSmoothing], dt: 1 / Self.fps)
            unpaced.paced.started = false
            let shown = paced.step(
                features: features, occupancy: nil, dt: Float(1 / Self.fps), base: base)
            let given = unpaced.step(
                features: features, occupancy: nil, dt: Float(1 / Self.fps), base: base)
            for tune in Director.Paced.tunes
            where shown.value(of: tune)!.bitPattern != given.value(of: tune)!.bitPattern {
                differing.append(
                    "\(tune.rawValue) at \(time) s: \(shown.value(of: tune)!) for "
                        + "\(given.value(of: tune)!)")
            }
        }
        #expect(differing.isEmpty, "\(differing.count) values paced: \(differing.prefix(5))")
    }
}
