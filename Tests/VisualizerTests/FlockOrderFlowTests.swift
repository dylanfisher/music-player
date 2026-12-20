import Testing

@testable import Choreography
@testable import Visualizer

/// Order against the flow (plan entry 6, step 4, ADR 0480).
@Suite(.largeStack) struct FlockOrderFlowTests {
    /// With the flow on and Flock Order at 1, the cells where the flock's current is coherent
    /// are more ordered than those where it isn't, by more than with the current's lock off
    /// (the tip's steer). Fails if the lock doesn't reach the steer pass or works backwards.
    @Test func streamsLockInACurrentAndBoilInAnEddy() throws {
        let set: [Tune: Double] = [.flowStrength: Tune.flowStrength.defaultValue, .flockOrder: 1]
        let locked = try split(try FlockOrderMeasure.stepped(.flock, set))
        let tip = try split(
            try FlockOrderMeasure.stepped(.flock, set) { $0.localOrder.y = 0 })
        print("order against the flow: locked \(locked), tip \(tip)")
        #expect(
            locked.coherent - locked.eddy > tip.coherent - tip.eddy + 0.05,
            "locked \(locked), tip \(tip)")
    }

    private func split(_ made: FlockRenderer) throws -> (coherent: Float, eddy: Float) {
        FlockOrderMeasure.current(
            positions: try made.readPositions(), velocities: try made.readVelocities())
    }
}
