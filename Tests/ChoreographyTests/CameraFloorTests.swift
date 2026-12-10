import Foundation
import Testing

@testable import Choreography

/// The camera's floor (quality round 1): the camera stays far enough from a spread flock to
/// see it as a form with black around it, unless the formation is seen from inside.
@Suite struct CameraFloorTests {
    static let fieldOfView = Float(Tune.fieldOfView.defaultValue)

    /// A flock spread evenly through the unit sphere: its light by shell grows with the
    /// shell's area, and its reach is where `reachShare` of it lies, (0.85)^(1/3) of the radius.
    @Test func theReachOfAnEvenBall() throws {
        let width: Float = 0.05
        let bins = (0..<32).map { index -> UInt32 in
            let r = (Float(index) + 0.5) * width
            return r < 1 ? UInt32(r * r * 10_000) : 0
        }
        let reach = try #require(CameraFloor.reach(of: bins, width: width))
        #expect(abs(reach - pow(CameraFloor.reachShare, 1 / 3)) < 0.03)
        #expect(CameraFloor.reach(of: [UInt32](repeating: 0, count: 8), width: width) == nil)
    }

    /// At the floor a ball of the reach takes `fill` of the frame's half height: its edge's
    /// angle from the view's axis, tan'd, is `fill` of the half field of view's.
    @Test func theFloorFitsTheReachInTheFrame() {
        let reach: Float = 1
        let distance = CameraFloor.least(reach: reach, fieldOfView: Self.fieldOfView)
        let edge = asin(reach / distance)
        #expect(abs(tan(edge) / tan(Self.fieldOfView / 2) - CameraFloor.fill) < 1e-4)
        // The default camera, 1.5 from the center, is inside that for a flock filling the
        // sphere, which is what drew the fog.
        #expect(distance > Float(Tune.cameraDistance.defaultValue))
    }

    /// Outside, a camera nearer than the floor is raised to it and one farther is left alone;
    /// inside (the tunnel), it is left where the look put it; between, part of the way.
    @Test func outsideRaisesTheCameraAndInsideLeavesIt() {
        var floor = CameraFloor()
        #expect(floor.distance(0.6, fieldOfView: Self.fieldOfView, outside: 1) == 0.6)
        floor.follow(1, dt: 1 / 60)
        let least = CameraFloor.least(reach: 1, fieldOfView: Self.fieldOfView)
        #expect(abs(floor.distance(0.6, fieldOfView: Self.fieldOfView, outside: 1) - least) < 1e-5)
        #expect(floor.distance(4, fieldOfView: Self.fieldOfView, outside: 1) == 4)
        #expect(floor.distance(0.6, fieldOfView: Self.fieldOfView, outside: 0) == 0.6)
        let half = floor.distance(0.6, fieldOfView: Self.fieldOfView, outside: 0.5)
        #expect(abs(half - (0.6 + least) / 2) < 1e-5)
    }

    /// A new count eases the reach in, so the camera never jumps in a frame when the flock
    /// spreads or gathers.
    @Test func theReachEasesToANewCount() throws {
        var floor = CameraFloor()
        floor.follow(0.5, dt: 1 / 60)
        var last = try #require(floor.reach)
        for _ in 0..<600 {
            floor.follow(1, dt: 1 / 60)
            let reach = try #require(floor.reach)
            #expect(reach - last < 0.02)
            last = reach
        }
        #expect(abs(last - 1) < 0.01)
        // A frame with no count changes nothing.
        floor.follow(nil, dt: 1)
        #expect(floor.reach == last)
    }

    /// The tunnel is seen from inside; the inside move alone isn't, nor any other formation.
    @Test func onlyTheTunnelIsWithin() {
        for formation in Formation.allCases where formation != .director {
            let look = Look(
                formation: formation, palette: .hues, law: .bright, camera: .inside,
                arrangement: .paths, orbs: 4)
            #expect(LookShape.of(look).within == (formation == .tunnel ? 1 : 0), "\(formation)")
        }
        let tunnel = LookShape.of(
            Look(
                formation: .tunnel, palette: .hues, law: .bright, camera: .orbit,
                arrangement: .paths, orbs: 4))
        #expect(LookShape().mixed(with: tunnel, 0.25).within == 0.25)
    }
}
