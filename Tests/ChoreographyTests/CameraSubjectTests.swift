import Testing
import simd

@testable import Choreography

/// What the camera looks at besides the flock's middle (ADR 0561).
@Suite struct CameraSubjectTests {
    /// The rig's inputs with the camera outside a flock of reach 1, looking at `subject`.
    private func inputs(_ subject: CameraSubject.Frame) -> CameraRig.Inputs {
        var inputs = CameraRig.Inputs()
        inputs.dt = 1.0 / 60
        inputs.orbitSpeed = 0.04
        inputs.floor.follow(1, dt: 1)
        inputs.body.aim = SIMD2(0.3, 0.1)
        inputs.move.subject = subject
        return inputs
    }

    @Test func theAimTurnsToAPartAndComesHome() {
        var subject = CameraSubject.Frame()
        (subject.kind, subject.share, subject.count) = (.part, 1, 1)
        var (rig, speed, fastest) = (CameraRig(), Float.zero, Float.zero)
        var last = SIMD3<Float>.zero
        for frame in 0..<3600 {
            if frame == 1200 { subject.share = 0 }
            var given = inputs(subject)
            given.body.apart = 1
            let pose = rig.step(given)
            let moved = simd_length(pose.camera.target - last) * 60
            fastest = max(fastest, abs(moved - speed) * 60)
            (last, speed) = (pose.camera.target, moved)
            if frame == 1199 {
                #expect(simd_length(pose.camera.target) > 0.4)
                // The body's own place on the frame gives way, or the two would add up.
                #expect(simd_length(pose.aim) < 0.02)
            }
        }
        #expect(last == .zero)
        #expect(rig.look.given == 0)
        // It leaves and arrives at a smooth speed, in units a second a second.
        #expect(fastest < 0.4)
    }

    @Test func aPointBehindTheMiddleTakesTheEyeNoNearer() {
        let back = SIMD3<Float>(0, 0, 1)
        #expect(simd_dot(CameraLook.level(SIMD3(0.2, 0, -0.6), back: back), back) >= 0)
        #expect(CameraLook.level(SIMD3(0.5, 0.1, 0), back: back).x == 0.5)
    }

    @Test func aKnotIsWhereOneSideIsDenserAndABallHasNone() throws {
        let camera = FlockCamera(azimuth: 0.4, elevation: 0.2, distance: 2)
        let view = CameraKnot.View(
            projection: camera.viewProjection(fieldOfView: 1.2, aspect: 16.0 / 9),
            right: camera.right, up: camera.up)
        let (across, down) = (32, 18)
        func cells(_ lump: SIMD2<Float>?) -> [Float] {
            (0..<across * down).map { index in
                let at = SIMD2(
                    (Float(index % across) + 0.5) / 16 - 1, (Float(index / across) + 0.5) / 9 - 1)
                let wide = SIMD2<Float>(16.0 / 9, 1)
                let ball: Float = simd_length(at * wide) < 0.8 ? 10 : 0
                let lit = lump.map { simd_length((at - $0) * wide) < 0.25 } ?? false
                return ball + (lit ? 60 : 0)
            }
        }
        #expect(CameraKnot.find(cells(nil), across: across, view: view, last: nil) == nil)
        let found = try #require(
            CameraKnot.find(
                cells(SIMD2(0.35, -0.2)), across: across, view: view, last: nil))
        #expect(simd_dot(found, camera.right) > 0.3)
        #expect(simd_dot(found, camera.up) < -0.1)
        #expect(abs(simd_dot(found, camera.back)) < 0.01)
    }

    /// Every phrase draws, with an edge and a space there, over ten minutes.
    private func course(_ seed: UInt32, lever: Float = 1) -> [CameraSubject.Kind] {
        var subject = CameraSubject(seed: seed)
        var moment = CameraSubject.Moment()
        moment.there[CameraSubject.Kind.edge.rawValue] = 0.9
        moment.there[CameraSubject.Kind.space.rawValue] = 0.5
        moment.there[CameraSubject.Kind.knot.rawValue] = 0.6
        var kinds: [CameraSubject.Kind] = []
        for step in 0..<6000 {
            moment.barLine = step % 20 == 0
            moment.phrase = step % 80 == 0
            subject.step(moment, lever: lever, dt: 0.1)
            if subject.shown.count > 0 || step % 80 == 0 { kinds.append(subject.shown.kind) }
        }
        return kinds
    }

    @Test func eachTrackLooksItsOwnWayAndTheSameSeedTheSame() {
        #expect(course(3) == course(3))
        #expect(Set((1...6).map { course($0).map(\.rawValue) }).count == 6)
        for seed in UInt32(1)...6 {
            let seen = Set(course(seed))
            #expect(seen.contains(.body) && seen.count > 2)
            #expect(!seen.contains(.part), "looked at what isn't there")
        }
    }

    @Test func atNoneNothingIsDrawn() {
        #expect(Set(course(3, lever: 0)) == [.body])
    }
}
