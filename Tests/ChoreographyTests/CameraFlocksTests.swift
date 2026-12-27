import Foundation
import Testing
import simd

@testable import Choreography

/// The camera and the flocks that have parted from the body (ADR 0643).
@Suite(.largeStack) struct CameraFlocksTests {
    private static let dt: Float = 1.0 / 60

    private static func place(_ at: SIMD3<Float>, stands: Float = 0.8) -> FlockPlaces.Place {
        var place = FlockPlaces.Place()
        (place.at, place.wide, place.stands, place.share) = (at, 0.3, stands, 0.03)
        return place
    }

    /// The rig's inputs outside a flock of reach 1, with `place` beside it, which the subject is on if
    /// `looks`.
    private static func inputs(
        _ place: FlockPlaces.Place?, looks: Bool, counts: Float = 1
    ) -> CameraRig.Inputs {
        var inputs = CameraRig.Inputs()
        (inputs.dt, inputs.orbitSpeed, inputs.lookDistance) = (dt, 0.04, 2.4)
        inputs.floor.follow(1, dt: 1)
        inputs.move.subject.flocks = counts
        if looks {
            inputs.move.subject.kind = .flock
            (inputs.move.subject.share, inputs.move.subject.count) = (1, 1)
        }
        if let place { (inputs.flocks.drawn, inputs.flocks.places) = (place, [place]) }
        return inputs
    }

    /// Where `at` is on the frame of `pose`, right and up in frame halves.
    private static func seen(_ at: SIMD3<Float>, _ pose: CameraRig.Pose) -> SIMD2<Float> {
        let clip = pose.viewProjection * SIMD4(at, 1)
        return SIMD2(clip.x, clip.y) / clip.w + pose.aim
    }

    /// It is looked at while it stands out, and let go as it joins the body, though the director still
    /// asks for it.
    @Test func aFlockThatStandsOutDrawsTheViewAndLetsGoAsItJoins() {
        var rig = CameraRig()
        let flock = SIMD3<Float>(1.2, 0.5, 0)
        var target = SIMD3<Float>.zero
        for frame in 0..<4800 {
            let stands: Float = frame < 1500 ? 0.8 : max(0.8 - Float(frame - 1500) / 300, 0)
            target =
                rig.step(Self.inputs(Self.place(flock, stands: stands), looks: true))
                .camera.target
            if frame == 1499 { #expect(simd_dot(target, simd_normalize(flock)) > 0.5, "\(target)") }
        }
        #expect(target == .zero)
    }

    /// One the frame's edge cuts comes into it, by a little: the body stays near the middle.
    @Test func aFlockAtTheEdgeIsKeptInTheFrame() {
        func run(_ counts: Float) -> (flock: Float, body: Float, back: Float) {
            var rig = CameraRig()
            var ends = (flock: Float(0), body: Float(0), back: Float(1))
            var up = SIMD3<Float>(0, 1, 0)
            for _ in 0..<1800 {
                // Always the same way off the middle of the view, off its top.
                let at = 1.25 * up
                let pose = rig.step(Self.inputs(Self.place(at), looks: false, counts: counts))
                ends = (Self.seen(at, pose).y, Self.seen(.zero, pose).y, pose.back)
                up = pose.camera.up
            }
            return ends
        }
        let (with, without) = (run(1), run(0))
        #expect(with.flock < without.flock - 0.15, "\(with) \(without)")
        #expect(abs(with.body) < 0.45 && with.back > 1.01 && with.back < 1.25, "\(with)")
        #expect(without.back == 1)
    }

    /// Flocks that come and go at once, on any side, near the eye or far, never move the view faster
    /// than the course lets an eased move turn.
    @Test func noMoveIsFasterThanTheCoursesLimit() {
        var random = SeededRandom(seed: 9)
        var (rig, still) = (CameraRig(), CameraRig())
        var last: SIMD3<Float>?
        var (fastest, farthest) = (Float(0), Float(0))
        var place: FlockPlaces.Place?
        for frame in 0..<7200 {
            if frame % 45 == 0 {
                let way = SIMD3(random.next(), random.next(), random.next()) * 2 - 1
                place =
                    random.next() < 0.2
                    ? nil : Self.place(simd_normalize(way) * (1 + 1.2 * random.next()))
            }
            let pose = rig.step(Self.inputs(place, looks: frame % 1800 < 1200))
            // The orbit turns both alike, so all that differs is what the flocks ask for.
            let bare = still.step(Self.inputs(nil, looks: false))
            #expect(pose.camera.orientation == bare.camera.orientation)
            if let last {
                let moved = simd_length(pose.camera.target - last) / Self.dt
                fastest = max(fastest, moved / pose.camera.distance)
            }
            farthest = max(farthest, simd_length(pose.camera.target))
            last = pose.camera.target
        }
        #expect(farthest > 0.2)
        #expect(fastest < CameraCourse.speeds.lowerBound, "\(fastest)")
    }

    /// With Camera Flocks at 0 the frames are the old ones to the bit, and the subject's draws are what
    /// they are without a flock to draw.
    @Test func atNoneTheCameraIsAsItWas() {
        var (with, without) = (CameraRig(), CameraRig())
        for _ in 0..<600 {
            let near = Self.place(SIMD3(1.1, 0.6, 0.4))
            let a = with.step(Self.inputs(near, looks: false, counts: 0))
            let b = without.step(Self.inputs(nil, looks: false, counts: 0))
            #expect(a.viewProjection == b.viewProjection && a.floored == b.floored)
        }
        for lever in [0.0, 1] {
            var base = TuningValues()
            (base[.cameraFlocks], base[.director]) = (lever, 1)
            var director = Director(seed: 3)
            var most: Float = 0
            for frame in 0..<1800 {
                let direction = director.step(
                    features: DirectorTests.hard(Double(frame) / 60), occupancy: nil, dt: Self.dt,
                    base: base)
                most = max(most, direction.camera.subject.flocks)
                if lever == 0 { #expect(direction.camera.subject.kind != .flock) }
            }
            #expect(lever == 0 ? most == 0 : most > 0.5, "\(lever) \(most)")
        }
    }
}

/// The places of the tempers' grid that stand out (ADR 0643).
@Suite struct FlockPlacesTests {
    private static let share: Float = 0.000421
    private static let width: Float = 5.8 / Float(FlockPlaces.side)

    /// Adds a flock of `temper` holding `part` of the whole in the block at `cell`, `wide` across.
    private static func add(
        _ blocks: inout [FlockPlaces.Block], _ cell: SIMD3<Int>, part: Float,
        temper: SIMD3<Float>, wide: Float, body: Float = 0, heading: SIMD3<Float> = .zero
    ) {
        let index = cell.x + FlockPlaces.side * (cell.y + FlockPlaces.side * cell.z)
        let number = part / share
        let at = middle(cell)
        blocks[index].like += SIMD4(number * temper, body / share)
        blocks[index].going += SIMD4(number * heading, number)
        blocks[index].at += number * SIMD4(at, simd_length_squared(at) + wide * wide)
    }

    private static func middle(_ cell: SIMD3<Int>) -> SIMD3<Float> {
        (SIMD3<Float>(cell) + 0.5) * width - 2.9
    }

    private static func grid(joined: Bool = false) -> [FlockPlaces.Block] {
        var blocks = [FlockPlaces.Block](
            repeating: FlockPlaces.Block(),
            count: FlockPlaces.side * FlockPlaces.side * FlockPlaces.side)
        // A tight one, of which the body is all round it once it has joined; and a loose one as large.
        add(
            &blocks, SIMD3(9, 6, 6), part: 0.03, temper: SIMD3(1, 0, 0), wide: 0.2,
            body: joined ? 0.4 : 0, heading: SIMD3(0, 0.4, 0))
        add(&blocks, SIMD3(2, 5, 6), part: 0.03, temper: SIMD3(0, 1, 0), wide: 0.9)
        return blocks
    }

    @Test func theTightOneStandsOutUntilItJoinsTheBody() throws {
        var places = FlockPlaces()
        for _ in 0..<4 { places.take(Self.grid(), share: Self.share, after: 0.5) }
        let drawn = try #require(places.seen.drawn)
        #expect(simd_distance(drawn.at, Self.middle(SIMD3(9, 6, 6))) < 0.01)
        #expect(places.seen.places.count == 2 && drawn.sight > 0.8, "\(places.seen)")
        // Half a second on it is where it was heading.
        #expect(abs(places.seen.moved(0.5).drawn!.at.y - drawn.at.y - 0.2) < 0.01)
        for _ in 0..<4 { places.take(Self.grid(joined: true), share: Self.share, after: 0.5) }
        let joined = places.seen.places.first { $0.temper.x > 0.9 }
        #expect(try #require(joined).sight == 0, "\(places.seen)")
    }

    /// The one looked at is kept against one that stands out somewhat more, and not for ever.
    @Test func aLookLastsAWhileAndThenMayPassOn() {
        var places = FlockPlaces()
        func grid(_ second: Float) -> [FlockPlaces.Block] {
            var blocks = Self.grid()
            Self.add(
                &blocks, SIMD3(6, 10, 3), part: second, temper: SIMD3(0, 0, -1), wide: 0.2)
            return blocks
        }
        places.take(grid(0.0006), share: Self.share, after: 0)
        var passed: Float?
        for step in 1...240 {
            places.take(grid(0.06), share: Self.share, after: 0.5)
            if passed == nil, places.seen.drawn!.temper.z < -0.9 { passed = Float(step) / 2 }
        }
        #expect(passed.map { $0 > 6 && $0 < 60 } == true, "\(String(describing: passed))")
    }
}
