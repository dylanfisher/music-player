import TestSupport
import Testing

@testable import Analysis
@testable import Choreography

/// Who the snare's throw takes on a look with swimmers (ADR 0440), as the director directs it.
@Suite(.largeStack) struct SnareTargetTests {
    /// Over 3,000 draws each of the three comes about as often as its weight, and every draw
    /// takes one number. Mutation: a weight of 0 for the swimmers alone fails.
    @Test func eachTargetComesAboutAsOftenAsItsWeight() {
        var random = SeededRandom(seed: 7)
        var counts: [SnareTarget.Who: Int] = [:]
        let draws = 3000
        for _ in 0..<draws { counts[SnareTarget.draw(&random), default: 0] += 1 }
        let total = SnareTarget.weights.reduce(0) { $0 + $1.1 }
        for (who, weight) in SnareTarget.weights {
            let share = Float(counts[who] ?? 0) / Float(draws)
            #expect(abs(share - weight / total) < 0.04, "\(who): \(share)")
        }
    }

    /// The snare takes the body while no swimmers are out and at Swimmers feel the body 0,
    /// whatever was drawn; else the draw. Mutation: `who` returning the draw at feel 0 fails.
    @Test func theBodyUnlessSwimmersFeelIt() {
        var target = SnareTarget()
        target.pinned = .swimmers
        target.follow(seed: 3, changes: 1)
        var frame = Swimmers.Frame()
        #expect(target.who(frame) == .body)
        frame.share = 0.3
        #expect(target.who(frame) == .body)
        frame.feel = 1
        #expect(target.who(frame) == .swimmers)
        frame.share = 0
        #expect(target.who(frame) == .body)
    }

    /// Over a calm and a hard run of the director, the draw moves only on a step where the
    /// look's count of changes moved, and it does move. Mutation: drawing again on each snare
    /// heard moves it with no change of look. Without the longer mingles (ADR 0495), which
    /// leave the calm run one or two changes.
    @Test func theDrawChangesOnlyWithTheLook() {
        let base = TuningValues().beforeSlowMingles
        for source in [DirectorTests.ambient, DirectorTests.hard] {
            var director = Director(seed: 5)
            var shaping = AudioShaping()
            let dt = 1.0 / 30
            var draws: Set<SnareTarget.Who> = []
            var last: (changes: Int, drawn: SnareTarget.Who)?
            let took = ContinuousClock().measure {
                for index in 1...Int(150 / dt) {
                    let features = shaping.features(
                        live: source(Double(index) * dt), mode: .live, smoothingSeconds: 0.3,
                        dt: dt)
                    _ = director.step(
                        features: features, occupancy: nil, dt: Float(dt), base: base)
                    let now = (director.looks.changes, director.heardSnare.target.drawn)
                    if let last, now.1 != last.drawn {
                        #expect(now.0 != last.changes, "the draw moved with no change of look")
                    }
                    draws.insert(now.1)
                    last = now
                }
            }
            #expect(took < .seconds(60), "took \(took)")
            #expect(draws.count >= 2, "\(draws) over \(director.looks.changes) looks")
        }
    }
}
