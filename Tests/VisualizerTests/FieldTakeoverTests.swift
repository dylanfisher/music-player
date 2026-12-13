import Foundation
import Metal
import TestSupport
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The field takeovers of medium and fast music and their beat-locked excitement (ADR 0257).
@Suite(.largeStack) struct FieldTakeoverTests {
    /// A core is brighter at the top of a field takeover's pulse and as it was at its rest.
    @Test func theCoresPulse() {
        #expect(FlockRenderer.pulsed(3, pulse: 0) == 3)
        #expect(FlockRenderer.pulsed(3, pulse: 1) == 3 * (1 + FlockRenderer.fieldPulse))
    }
}
