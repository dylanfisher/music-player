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

    /// Kicks that change the reach twice a second hardly move a drop's camera, and it starts to
    /// close in gently.
    @Test func aDropsCameraDoesntPumpWithTheKicks() throws {
        var floor = CameraFloor()
        floor.follow(1, dt: 1 / 60)
        floor.follow(0.5, dt: 1 / 60)
        #expect(try #require(floor.massReach) > 0.9)
        var seen: [Float] = []
        for index in 0..<360 {
            floor.follow(0.5 + 0.1 * sin(Float(index) / 60 * 4 * .pi), compression: 1, dt: 1 / 60)
            if index > 180 { seen.append(try #require(floor.massReach)) }
        }
        let swing = try #require(seen.max()) - (try #require(seen.min()))
        #expect(swing < 0.2 * 0.2, "\(swing)")
    }

    /// A drop's compression frames the mass on the reach gliding over `massSeconds`, not the
    /// floor's slow one, at `DropMoves.compressFill` of the half height whatever the floor
    /// says.
    @Test func aCompressionFramesTheMassAsMeasured() {
        var floor = CameraFloor()
        floor.follow(1, dt: 1 / 60)
        for _ in 0..<120 { floor.follow(0.3, dt: 1 / 60) }
        let mass = CameraFloor.least(
            reach: 0.3, fieldOfView: Self.fieldOfView, fill: DropMoves.compressFill)
        let framed = floor.framed(
            0.2, fieldOfView: Self.fieldOfView, outside: 1, compression: 1)
        #expect(abs(framed - mass) < 0.01 * mass, "\(framed) for \(mass)")
        let floored = floor.distance(0.2, fieldOfView: Self.fieldOfView, outside: 1)
        let unframed = floor.framed(
            0.2, fieldOfView: Self.fieldOfView, outside: 1, compression: 0)
        #expect(unframed == floored)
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

    /// The floor acts on the measured fog on calm music: a calm frame measuring under what's
    /// allowed lets the camera in within seconds, and one over it brings the floor back. On
    /// music that isn't calm the floor stays whole, whatever the fog.
    @Test func calmMusicLetsTheCameraInUnlessTheFrameIsFog() {
        var floor = CameraFloor()
        floor.follow(1, dt: 1 / 60)
        let least = CameraFloor.least(reach: 1, fieldOfView: Self.fieldOfView)
        for _ in 0..<600 { floor.heed(fog: 0.3, calm: 1, dt: 1 / 60) }
        #expect(floor.engaged == 0)
        #expect(floor.distance(0.6, fieldOfView: Self.fieldOfView, outside: 1) == 0.6)
        for _ in 0..<600 { floor.heed(fog: 0.8, calm: 1, dt: 1 / 60) }
        #expect(floor.engaged > 0.9)
        var loud = CameraFloor()
        loud.follow(1, dt: 1 / 60)
        for _ in 0..<600 { loud.heed(fog: 0, calm: 0, dt: 1 / 60) }
        #expect(abs(loud.distance(0.6, fieldOfView: Self.fieldOfView, outside: 1) - least) < 1e-5)
        // No count yet changes nothing, and each step moves the floor by little.
        var waiting = CameraFloor()
        waiting.heed(fog: nil, calm: 1, dt: 1)
        #expect(waiting.engaged == 1)
        waiting.heed(fog: 0, calm: 1, dt: 1 / 60)
        #expect(waiting.engaged > 0.99)
    }

    /// The floor starts to give way gently: in the first tenth of a second of a calm frame
    /// far under the fog allowed it moves under 0.005, where a steady rate moved it 0.025.
    @Test func theFloorEasesOutOfItsEnds() {
        var floor = CameraFloor()
        for _ in 0..<6 { floor.heed(fog: 0.3, calm: 1, dt: 1 / 60) }
        #expect(1 - floor.engaged < 0.005, "moved \(1 - floor.engaged)")
    }

    /// The count's fog has the fog figure's form: none for a black frame or one whose cells
    /// differ as much as their mean, all of the lit share for an even one.
    @Test func theCountsFogIsTheLitShareOfAnEvenFrame() {
        #expect(CameraFloor.fog(lit: 0.9, spread: 0) == 0.9)
        #expect(CameraFloor.fog(lit: 0.9, spread: 1.2) == 0)
        #expect(CameraFloor.fog(lit: 0, spread: 0.2) == 0)
        #expect(abs(CameraFloor.fog(lit: 0.8, spread: 0.25) - 0.6) < 1e-6)
    }

    /// The tunnel is seen from inside, and the cells look half (ADR 0275); the inside move
    /// alone isn't, nor any other formation.
    @Test func onlyTheTunnelAndTheCellsAreWithin() {
        for formation in Formation.allCases where formation != .director {
            let look = Look(
                formation: formation, palette: .hues, law: .bright, camera: .inside,
                arrangement: .paths, orbs: 4)
            let within: Float = formation == .tunnel ? 1 : formation == .cells ? 0.5 : 0
            #expect(LookShape.of(look).within == within, "\(formation)")
        }
        let tunnel = LookShape.of(
            Look(
                formation: .tunnel, palette: .hues, law: .bright, camera: .orbit,
                arrangement: .paths, orbs: 4))
        #expect(LookShape().mixed(with: tunnel, 0.25).within == 0.25)
    }

    /// A shape whose pull a calm haze or a takeover gave away is loose, and the floor keeps
    /// the camera out of it whatever the look's inside views and the calm let go, at the whole
    /// ball's fill; a shape held firm, a free look and the lever at 0 change nothing, to the bit.
    @Test func aLooseFormKeepsTheCameraOut() {
        var shape = LookShape()
        shape.shapes = ShapeMix(.helix)
        #expect(CameraFloor.loose(shape: shape, formationPull: 0.3, depth: 1) == 1)
        #expect(CameraFloor.loose(shape: shape, formationPull: 0.7, depth: 1) == 0)
        #expect(CameraFloor.loose(shape: shape, formationPull: 0.3, depth: 0) == 0)
        #expect(CameraFloor.loose(shape: LookShape(), formationPull: 0.3, depth: 1) == 0)
        var cells = LookShape()
        cells.cells = 1
        #expect(CameraFloor.loose(shape: cells, formationPull: 0.3, depth: 0.5) == 0.5)

        var floor = CameraFloor()
        floor.follow(1, dt: 1 / 60)
        let least = CameraFloor.least(reach: 1, fieldOfView: Self.fieldOfView)
        for outside: Float in [0, 0.5, 1] {
            let out = floor.distance(
                0.6, fieldOfView: Self.fieldOfView, outside: outside, fill: 2, loose: 1)
            #expect(abs(out - least) < 1e-5, "outside \(outside)")
            #expect(
                floor.distance(0.6, fieldOfView: Self.fieldOfView, outside: outside, loose: 0)
                    == floor.distance(0.6, fieldOfView: Self.fieldOfView, outside: outside))
        }
        // Half loose takes back half of what the inside view let go.
        let half = floor.distance(0.6, fieldOfView: Self.fieldOfView, outside: 0, loose: 0.5)
        #expect(abs(half - (0.6 + least) / 2) < 1e-5)
    }

    /// On calm music with the counted fog low, a loose form seen from outside stays where the
    /// look put it: the floor has given way, and the calm haze holds the frame lit from there.
    /// The look round from inside comes out only to where the reach takes the calm's near
    /// fill, the haze close round the frame; the look's own inside view, and the look round
    /// on music that isn't calm, to the whole ball.
    @Test func aLooseCalmFormIsSeenCloseFromOutside() {
        var floor = CameraFloor()
        floor.follow(1, dt: 1 / 60)
        floor.heed(fog: 0, calm: 1, dt: 2)
        #expect(floor.engaged == 0 && floor.heldBack == 0)
        let fov = Self.fieldOfView
        let held = floor.distance(0.6, fieldOfView: fov, outside: 1, fill: 2, loose: 1, calm: 1)
        #expect(held == 0.6)
        let close = CameraFloor.least(reach: 1, fieldOfView: fov, fill: CameraFloor.calmFill)
        let whole = CameraFloor.least(reach: 1, fieldOfView: fov)
        let explored = floor.distance(
            0.6, fieldOfView: fov, outside: 0, loose: 1, calm: 1, explored: 1)
        #expect(abs(explored - close) < 1e-5)
        let within = floor.distance(0.6, fieldOfView: fov, outside: 0, loose: 1, calm: 1)
        #expect(abs(within - whole) < 1e-5)
        let hard = floor.distance(0.6, fieldOfView: fov, outside: 0, loose: 1, explored: 1)
        #expect(abs(hard - whole) < 1e-5)
        // Half explored, half the look's own inside view: half of each.
        let half = floor.distance(
            0.6, fieldOfView: fov, outside: 0, loose: 1, calm: 1, explored: 0.5)
        #expect(abs(half - (close + whole) / 2) < 1e-5)
    }

    /// A field form's view that fogs the frame gets the floor back, slowly, and lets it go
    /// again once the frame clears; a takeover's fog brings none back (ADR 0531).
    @Test func aFoggedViewGetsTheFloorBack() {
        let dt: Float = 1 / 60
        var floor = CameraFloor()
        var last: Float = 0
        for _ in 0..<600 {
            floor.heed(fog: 0.6, calm: 0, dt: dt)
            #expect(floor.regained >= last && floor.regained - last < 0.01)
            last = floor.regained
        }
        #expect(last == 1)
        var organic = ShapeOrganic.Frame.legacy
        organic.follow = 1
        let shape = LookShape()
        #expect(CameraFloor.outside(shape, organic: organic) == 0)
        #expect(CameraFloor.outside(shape, organic: organic, regained: last) > 0.99)
        for _ in 0..<900 { floor.heed(fog: 0, calm: 0, dt: dt) }
        #expect(floor.regained == 0)
        for _ in 0..<600 { floor.heed(fog: 0.6, calm: 0, dt: dt, takeover: 1) }
        #expect(floor.regained == 0)
    }
}
