import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

extension Tune {
    /// The default as the shaders read it.
    var initial: Float { Float(defaultValue) }
}

extension Orbs {
    /// The orbs `seconds` into a run at the default path speed and hue drift.
    mutating func update(_ features: LiveFeatures, at seconds: Float) {
        // A step long enough that the eased energy and pulse reach the features'.
        update(
            features, seconds: seconds, huePhase: seconds / Tune.hueDriftSeconds.initial, dt: 10,
            tuning: TuningValues())
    }
}

@Suite struct OrbsTests {
    static let quiet = LiveFeatures(bands: .zero, level: 0, onsets: .zero, isTapped: false)

    @Test func theyMoveSlowlyInsideTheBoundsAndStaySpreadOut() {
        var orbs = Orbs()
        orbs.update(Self.quiet, at: 0)
        var previous = orbs.orbs
        for step in 1...6000 {
            // Steps as long as the time between them, since the arrangement's turn adds up.
            let seconds = Float(step) / 10
            orbs.update(
                Self.quiet, seconds: seconds, huePhase: seconds / Tune.hueDriftSeconds.initial,
                dt: 0.1, tuning: TuningValues())
            for (orb, before) in zip(orbs.orbs, previous) {
                let center = SIMD3(orb.center.x, orb.center.y, orb.center.z)
                #expect(simd_length(center) < FlockRenderer.sphereRadius)
                // Under 0.2 units a second.
                let moved = simd_distance(
                    center, SIMD3(before.center.x, before.center.y, before.center.z))
                #expect(moved < 0.02)
                #expect(abs(simd_length(SIMD3(orb.axis.x, orb.axis.y, orb.axis.z)) - 1) < 1e-4)
            }
            let middle =
                orbs.orbs.reduce(SIMD3<Float>.zero) {
                    $0 + SIMD3($1.center.x, $1.center.y, $1.center.z)
                }
                / Float(orbs.orbs.count)
            #expect(simd_length(middle) < 0.2)
            previous = orbs.orbs
        }
    }
}
