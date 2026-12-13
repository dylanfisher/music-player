import TestSupport
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The flock's own motion eased to the panel's while a field holds the form (ADR 0276).
@Suite(.largeStack) struct FlockOrganicMotionTests {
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

    /// With the director on and the panel's formation moved from the helix to the torus knot,
    /// the director crossfades the look over a bar, the slots swapping halfway. The field's
    /// share the uniforms carry, `organicD.w`, moves at most 0.02 in a frame through it: the
    /// prominence's own pace, where a share that read the first slot alone dropped to 0.
    @Test func theFieldsShareEasesThroughACrossfade() throws {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 1_000)
        made.tuning[.formation] = Double(Formation.allCases.firstIndex(of: .helix)!)
        var shaping = AudioShaping()
        var last: Float?
        var most: Float = 0
        var held: Float = 0
        var crossed = false
        for frame in 0..<(60 * 12) {
            if frame == 60 * 6 {
                held = last ?? 0
                made.tuning[.formation] = Double(Formation.allCases.firstIndex(of: .torusKnot)!)
            }
            let features = shaping.features(
                live: DirectorTests.ambient(Double(frame) / 60), mode: .live, smoothingSeconds: 0,
                dt: 1.0 / 60)
            let share = made.makeUniforms(features, dt: 1 / 60, headroom: 1, width: 64, height: 64)
                .organicD.w
            let shapes = try #require(made.direction).look.shape.shapes
            crossed = crossed || shapes.first.kind == .torusKnot && shapes.second.kind == .helix
            if let last { most = max(most, abs(share - last)) }
            last = share
        }
        #expect(held > 0.05 && crossed, "the helix's share \(held), the slots swapped: \(crossed)")
        #expect(most < 0.02, "the share moved \(most) in a frame")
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
