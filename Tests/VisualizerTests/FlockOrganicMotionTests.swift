import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The flock's own motion eased to the panel's while a field holds the form (ADR 0275).
@Suite struct FlockOrganicMotionTests {
    /// The director's values for a milling ball: strong separation, no alignment, a low top
    /// speed, jitter and circling.
    static func directed() throws -> FlockUniforms {
        let renderer = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 1_000)
        var u = renderer.makeUniforms(
            LiveFeatures.untapped, dt: 1 / 60, headroom: 1, width: 96, height: 54)
        u.steer.x = 0
        u.steer.y = 0
        u.motion.y = 0.11
        u.motion.z = 0
        u.flock.x = 5.3
        u.flock.y = 4.3
        u.order.x = 1
        u.macroAt.z = 1
        return u
    }

    @Test func aFieldAtFullProminenceMovesAsTheRestPathDoes() throws {
        var u = try Self.directed()
        let rest = TuningValues()
        FlockOrganicMotion.ease(&u, toward: rest, by: 1)
        #expect(u.steer.x == rest.float(.alignment))
        #expect(u.steer.y == rest.float(.cohesion))
        #expect(u.motion.y == rest.float(.topSpeed))
        #expect(u.flock.x == rest.float(.separation))
        #expect(u.flock.y == rest.float(.flowScale))
        #expect(u.order.x == 0 && u.macroAt.z == 1)
    }

    @Test func noFieldLeavesTheDirectorsMotion() throws {
        var u = try Self.directed()
        FlockOrganicMotion.ease(&u, toward: TuningValues(), by: 0)
        #expect(u.flock.x == 5.3 && u.motion.y == 0.11 && u.order.x == 1)
    }

    /// The share is the prominence for a field form and none for a shape of places.
    @Test func onlyAFieldFormEasesIt() {
        var organic = ShapeOrganic.Frame.legacy
        organic.a.x = 0.7
        #expect(FlockOrganicMotion.share(organic, shapes: ShapeMix(.helix)) == 0.7)
        #expect(FlockOrganicMotion.share(organic, shapes: ShapeMix(.torusKnot)) == 0)
        #expect(FlockOrganicMotion.share(.legacy, shapes: ShapeMix(.helix)) == 0)
    }
}
