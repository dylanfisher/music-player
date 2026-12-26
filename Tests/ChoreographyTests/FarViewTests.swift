import Testing
import simd

@testable import Choreography

/// A view from far off that stays alive (ADR 0596).
@Suite struct FarViewTests {
    static let dt: Float = 1.0 / 30

    /// A rig and a far view stepped together for `seconds` round a flock of reach 1 that asks for the
    /// camera `asks` off; what each frame showed.
    private static func run(
        _ seconds: Float, asks: Float = 4.5, drive: Float, lever: Float = 1, seed: UInt32 = 5
    ) -> [(pose: CameraRig.Pose, frame: FarView.Frame, isVisited: Bool)] {
        var (rig, view) = (CameraRig(), FarView())
        return (0..<Int(seconds / dt)).map { _ in
            view.step(
                FarView.Moment(drive: drive, calm: 1 - drive), seed: seed, lever: lever, dt: dt)
            var inputs = CameraRig.Inputs()
            (inputs.dt, inputs.orbitSpeed) = (dt, 0.02)
            (inputs.lookDistance, inputs.nearSeconds) = (asks, 1)
            inputs.floor.follow(1, dt: 1)
            inputs.knot = SIMD3(0.4, 0.2, 0)
            inputs.far = view.frame
            let pose = rig.step(inputs)
            view.saw(pose, reach: 1, wide: 0)
            return (pose, view.frame, view.visit.isOn)
        }
    }

    @Test func aFarViewGoesRoundTheDensestPartAndDriftsInSmoothly() throws {
        let frames = Self.run(60, drive: 1)
        let early = frames[Int(8 / Self.dt)]
        #expect(early.pose.floored > 4.4)
        #expect(early.frame.orbit > 0.05)
        // The densest part is what it looks at, and the body's own place on the frame isn't given up.
        let camera = early.pose.camera
        let off = camera.target - SIMD3(0.4, 0.2, 0)
        #expect(simd_length(SIMD2(simd_dot(off, camera.right), simd_dot(off, camera.up))) < 0.15)
        #expect(early.pose.aim == .zero)
        let last = try #require(frames.last)
        #expect(last.pose.floored < 3)
        #expect(abs(last.pose.asked - 4.5) < 0.01)
        // One slow move: never fast, and never a jump in its speed.
        let distances = frames.map(\.pose.floored)
        let speeds = zip(distances.dropFirst(), distances).map { ($0 - $1) / Self.dt }
        #expect(try #require(speeds.map(abs).max()) < 0.6)
        let jolts = zip(speeds.dropFirst(), speeds).map { abs($0 - $1) / Self.dt }
        #expect(try #require(jolts.max()) < 0.5)
    }

    @Test func calmMusicWaitsLongerAndACloseViewIsLeftAlone() throws {
        func start(_ drive: Float) throws -> Int {
            try #require(Self.run(120, drive: drive).firstIndex { $0.frame.near > 0.05 })
        }
        #expect(try start(0) > 2 * start(1))
        let close = Self.run(60, asks: 2, drive: 1)
        #expect(close.allSatisfy { $0.frame.orbit < 1e-3 && $0.frame.near == 0 && !$0.isVisited })
    }

    @Test func eachTrackLeansItsOwnWayAndTheSameSeedTheSame() {
        func visits(_ seed: UInt32) -> [Bool] {
            Self.run(90, drive: 1, seed: seed).map(\.isVisited)
        }
        #expect(visits(3) == visits(3))
        let all = (UInt32(1)...8).map(visits)
        #expect(all.contains { $0.contains(true) } && Set(all).count > 4)
    }

    @Test func aHitIsStrongerOnlyFromFarOffAndNeverOnCalmMusic() {
        func pushed(_ distance: Float, calm: Float) -> Float {
            var view = FarView()
            var inputs = CameraRig.Inputs()
            inputs.lookDistance = distance
            var rig = CameraRig()
            for _ in 0..<600 {
                view.saw(rig.step(inputs), reach: 1, wide: 0)
                view.step(FarView.Moment(calm: calm), seed: 1, lever: 1, dt: Self.dt)
            }
            var direction = Direction(base: TuningValues())
            direction.orchestrated[.kickWavePush] = 1
            view.strengthen(&direction, calm: calm, lever: 1)
            return direction.orchestrated[.kickWavePush]
        }
        #expect(pushed(5, calm: 0) > 1.7)
        #expect(pushed(2, calm: 0) == 1)
        #expect(pushed(5, calm: 1) == 1)
    }

    @Test func atNoneNothingHappens() {
        let frames = Self.run(60, drive: 1, lever: 0)
        #expect(frames.allSatisfy { $0.frame == FarView.Frame() && !$0.isVisited })
        #expect(frames.allSatisfy { $0.pose.camera.target == .zero && $0.pose.floored == 4.5 })
    }

    @Test func aVisitsPlaceIsPastTheEyeAndTheRestStay() throws {
        let camera = FlockCamera(azimuth: 0.5, elevation: 0.3, distance: 3.2)
        let view = try #require(
            OpenSpaceView.View(
                camera.viewProjection(fieldOfView: 1, aspect: 16.0 / 9), facing: camera.facing,
                reach: 0.8, stretch: 1, lit: 0.1))
        #expect(simd_length(view.eyeAt - camera.eye) < 0.01)
        var frame = OpenSpace.Frame()
        frame.share = 0.5
        for index in frame.masses.indices {
            frame.masses[index].share = [0.5, 0.35, 0.15][index]
            frame.masses[index].out = 0.5
        }
        frame.visit = OpenSpace.Visit(isOn: true, angle: 1, aside: 0.6)
        var space = OpenSpaceView()
        for _ in 0..<1200 { space.step(frame, view, weight: 1, dt: Self.dt) }
        func ahead(_ place: OpenSpaceView.Place) -> Float {
            simd_dot(place.far * place.way, camera.back)
        }
        #expect(ahead(space.places[2]) > 3.2)
        #expect(ahead(space.places[0]) < 1)
    }
}
