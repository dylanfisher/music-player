import Foundation
import Testing

@testable import Analysis
@testable import Visualizer

/// Every parameter orchestrated in a table (ADR 0267): starts at the panel's value, stays within
/// its slider range without jumping over 10-minute calm and hard tracks, morphs over minutes,
/// diverges between calm and hard music, and flows through `FlockEvents`.
@Suite struct OrchestratorTests {
    static let fps = 60.0

    @Test func tenMinuteCalmAndHardRunsMoveAllOrchestratedValuesSmoothly() {
        func run(hard: Bool) -> [Direction] {
            var director = Director(seed: hard ? 7 : 3)
            let base = TuningValues()
            var shaping = AudioShaping()
            let dt = Float(1 / Self.fps)
            var out: [Direction] = []
            out.reserveCapacity(600)
            // Step 10 minutes (600 s) at 60 fps, recording 1-second samples and checking every step.
            var previous: Direction?
            for frame in 0..<Int(600 * Self.fps) {
                let time = Double(frame) / Self.fps
                let live = hard ? DirectorTests.hard(time) : DirectorTests.ambient(time)
                let features = shaping.features(
                    live: live, mode: .live, smoothingSeconds: 0, dt: Double(dt))
                let direction = director.step(
                    features: features, occupancy: 0.4, dt: dt, base: base)
                if let prev = previous {
                    for spec in ParameterOrchestrator.specs {
                        let a = prev.value(of: spec.tune)!
                        let b = direction.value(of: spec.tune)!
                        let span = Float(spec.tune.range.upperBound - spec.tune.range.lowerBound)
                        #expect(
                            abs(b - a) <= 0.5 * span * dt,
                            "\(spec.tune.rawValue) jumped \(abs(b - a) / (span * dt)) spans/s")
                        #expect(
                            Double(b) >= spec.tune.range.lowerBound
                                && Double(b) <= spec.tune.range.upperBound,
                            "\(spec.tune.rawValue) out of range: \(b)")
                    }
                }
                previous = direction
                if frame % 60 == 0 { out.append(direction) }
            }
            return out
        }

        let calm = run(hard: false)
        let hard = run(hard: true)
        let base = TuningValues()
        // Both runs start right from the panel's values and move every orchestrated parameter.
        for spec in ParameterOrchestrator.specs {
            let span = Float(spec.tune.range.upperBound - spec.tune.range.lowerBound)
            let start = base.float(spec.tune)
            #expect(abs(calm[0].value(of: spec.tune)! - start) < 0.02 * span)
            #expect(abs(hard[0].value(of: spec.tune)! - start) < 0.02 * span)
            let calmVals = calm.map { $0.value(of: spec.tune)! }
            let hardVals = hard.map { $0.value(of: spec.tune)! }
            #expect(
                calmVals.max()! - calmVals.min()! > 0.02 * span,
                "calm held \(spec.tune.rawValue) still")
            #expect(
                hardVals.max()! - hardVals.min()! > 0.02 * span,
                "hard held \(spec.tune.rawValue) still")
        }
        // Hard music reaches higher peak burst/shock levels than calm music over 10 minutes.
        let calmMaxBurst = calm.map(\.orchestrated.burstKick).max()!
        let hardMaxBurst = hard.map(\.orchestrated.burstKick).max()!
        let calmMaxShock = calm.map(\.orchestrated.shockKick).max()!
        let hardMaxShock = hard.map(\.orchestrated.shockKick).max()!
        #expect(hardMaxBurst > calmMaxBurst, "burst \(hardMaxBurst) vs \(calmMaxBurst)")
        #expect(hardMaxShock > calmMaxShock, "shock \(hardMaxShock) vs \(calmMaxShock)")
    }

    /// The color values the panel adds (ADR 0258) are the director's to move: more heat and
    /// overlap turned to color in hard music, more depth hue and trail cooling in calm.
    @Test func theColorValuesAreOrchestrated() throws {
        let moved: [Tune] = [.heatColor, .trailCooling, .depthHue, .densityRamp]
        let direction = Direction(base: TuningValues())
        #expect(moved.allSatisfy { direction.value(of: $0) != nil })
        func spec(_ tune: Tune) throws -> ParameterOrchestrator.Spec {
            try #require(ParameterOrchestrator.specs.first { $0.tune == tune })
        }
        #expect(try spec(.heatColor).hardFactor.upperBound > spec(.heatColor).calmFactor.upperBound)
        #expect(try spec(.depthHue).calmFactor.upperBound > spec(.depthHue).hardFactor.upperBound)
    }

    @Test func zeroedPanelValuesStayZeroAndTrackChangesCrossfadeSmoothly() {
        var base = TuningValues()
        base[.alignment] = 0
        base[.chainLightning] = 0
        base[.minorShocks] = 0
        var director = Director(seed: 1)
        var shaping = AudioShaping()
        let dt = Float(1 / Self.fps)
        var last: Direction?
        for frame in 0..<Int(40 * Self.fps) {
            if frame == Int(20 * Self.fps) {
                director.startTrack(
                    VisualizedTrack(title: "Next", artist: nil, genre: nil), seed: 9)
            }
            let live = DirectorTests.hard(Double(frame) / Self.fps)
            let features = shaping.features(
                live: live, mode: .live, smoothingSeconds: 0, dt: Double(dt))
            let current = director.step(features: features, occupancy: 0.4, dt: dt, base: base)
            #expect(current.value(of: .alignment) == 0)
            #expect(current.value(of: .chainLightning) == 0)
            #expect(current.value(of: .minorShocks) == 0)
            if let prev = last {
                let delta = abs(current.orchestrated.burstKick - prev.orchestrated.burstKick)
                #expect(delta < 0.05, "burstKick snapped across track change: \(delta)")
            }
            last = current
        }
    }

    @Test func flockEventsReadsDirectedEventValues() {
        let base = TuningValues()
        var direction = Direction(base: base)
        direction.orchestrated.burstKick = Float(Tune.burstKick.range.upperBound)
        direction.orchestrated.cometKick = Float(Tune.cometKick.range.lowerBound)
        var events = FlockEvents()
        events.advance(dt: 1 / 60, tuning: DirectedTuning(base: base, direction: direction))
        events.startBurst(size: 1)
        let burstShapes = events.shapes
        #expect(burstShapes.shocks[0].shape.x > 0)

        var plainEvents = FlockEvents()
        plainEvents.advance(dt: 1 / 60, tuning: base)
        plainEvents.startBurst(size: 1)
        #expect(burstShapes.shocks[0].shape.x > plainEvents.shapes.shocks[0].shape.x * 4)
    }
}
