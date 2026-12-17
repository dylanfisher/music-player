import Testing

@testable import Choreography
@testable import Visualizer

/// The sphere's hold gives near the clump line (ADR 0435).
@Suite(.largeStack) struct SphereGiveTests {
    /// The sphere's pull is whole well above the clump line and gives as the occupancy falls to
    /// it, by the sphere's share of the mix, both weights alike; another shape's never gives.
    @Test func theSpheresHoldGivesNearTheClumpLine() {
        func give(_ shapes: ShapeMix, _ occupancy: Float?) -> Float {
            FlockRenderer.sphereGive(shapes, occupancy: occupancy, clumped: 0.1)
        }
        let sphere = ShapeMix(.sphere)
        #expect(give(sphere, nil) == 1)
        #expect(give(sphere, 0.2) == 1)
        #expect(abs(give(sphere, 0.1) - FlockRenderer.ringsLeast) < 1e-6)
        #expect(give(sphere, 0.125) < 1 && give(sphere, 0.125) > FlockRenderer.ringsLeast)
        #expect(give(ShapeMix(.helix), 0.05) == 1)
        #expect(give(ShapeMix(), 0.05) == 1)
        // Half sphere, half helix gives half as far.
        let half = ShapeMix(strongestOf: [
            .init(kind: .sphere, variant: 0, weight: 0.5),
            .init(kind: .helix, variant: 0, weight: 0.5),
        ])
        #expect(abs(give(half, 0.05) - (1 - 0.5 * (1 - FlockRenderer.ringsLeast))) < 1e-6)
    }

    /// Hard techno with the formation held to the sphere and the orbs fixed from the panel does
    /// not hold the flock under the clump line for a tenth of the run. Before the give the
    /// share of samples under 0.05 was 0.131 in a ring of 7 and 0.174 on paths of 7, with
    /// the director's own draw at 0.054 (mbp2021). Reverting the multiplication by
    /// `sphereGive` in `makeUniforms` brings those back. The run is a fixed 150 s of simulated
    /// time, about 20 s a case on a quiet Mac, so it needs no other ceiling.
    @Test(.soak, arguments: [OrbArrangement.ring, .paths])
    func aSphereWithFixedOrbsStaysOffTheClumpLine(_ arrangement: OrbArrangement) throws {
        let run = try HardTechnoRun.play(
            configure: HardTechnoRun.holdingSphere(orbs: 7, in: arrangement))
        print("sphere with 7 orbs on \(arrangement): collapsed \(run.collapsedShare)")
        #expect(run.collapsedShare < 0.1, "\(arrangement): \(run.collapsedShare)")
    }
}
