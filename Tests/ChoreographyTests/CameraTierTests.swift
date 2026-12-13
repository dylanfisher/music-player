import Foundation
import Testing
import simd

@testable import Choreography

/// The camera's tiers (99v2d, ADR 0317): hard, medium and calm, decided per section with
/// hysteresis; medium's rotations and section-start jumps; calm's continuous path.
@Suite struct CameraTierTests {
    static let dt: Float = 1 / 60
    /// 120 beats a minute: a beat every 30 frames, a phrase every 16 beats.
    static let framesPerBeat = 30

    /// A moment on frame `index` of music `hardness` hard and `calm` calm, the beat heard on its
    /// frame and expected by the clock, a section starting every `sectionBeats` beats.
    static func moment(
        _ index: Int, hardness: Float, calm: Float, sectionBeats: Int = 64,
        formation: Formation = .director
    ) -> CameraCuts.Moment {
        let (beat, into) = index.quotientAndRemainder(dividingBy: framesPerBeat)
        let heard = into == 0
        let timeToBeat = Float(framesPerBeat - into) * dt
        return CameraCuts.Moment(
            beatBegan: heard, barLine: heard && beat % 4 == 0, downbeat: heard && beat % 16 == 0,
            sectionStart: heard && beat % sectionBeats == 0, hardness: hardness, calm: calm,
            formation: formation, timeToBeat: timeToBeat, beatSeconds: 0.5, turnCeiling: 2.5,
            rollCeiling: 0.06)
    }

    /// The tier holds through a brief dip across its threshold, at a section's start as well,
    /// and changes only at a section's start: hard music that softens to medium keeps cutting
    /// until the next section starts. Mutations: `CameraTier.next` without the band fails the
    /// dip; `decideTier` deciding on every frame fails the wait for the section.
    @Test func theTierHoldsThroughADipAndChangesAtASectionsStart() {
        var cuts = CameraCuts(seed: 3)
        var index = 0
        func run(seconds: Float, hardness: Float) {
            for _ in 0..<Int(seconds / Self.dt) {
                _ = cuts.step(
                    dt: Self.dt, moment: Self.moment(index, hardness: hardness, calm: 0.1),
                    rate: 1)
                index += 1
            }
        }
        // Sections start every 32 s.
        run(seconds: 30, hardness: 0.9)
        #expect(cuts.tier == .hard)
        // 0.62 is under the cut's threshold, 0.65, but within its band, through the section's
        // start at 32 s.
        run(seconds: 10, hardness: 0.62)
        #expect(cuts.tier == .hard, "a dip across the threshold changed the tier")
        // Medium music, but no section starts before 64 s.
        run(seconds: 20, hardness: 0.4)
        #expect(cuts.tier == .hard, "the tier changed between sections")
        run(seconds: 5, hardness: 0.4)
        #expect(cuts.tier == .medium)
    }

    /// The calm path, stepped at 60 frames a second over five minutes of calm music: its angle
    /// moves one way the whole time, its speed at each waypoint is at least the slower of the
    /// two legs' mean speeds (it never reaches 0 there), its turn and roll stay under their
    /// ceilings, its legs last 5 to 30 s, and the same seed gives the same path. Mutations:
    /// `CalmPath.slope` returns 0, each leg easing to rest, fails the waypoints; dropping the
    /// turn's clamp fails the ceiling; a sign drawn for each leg fails the one way.
    @Test func aCalmPathKeepsMovingOneWayUnderItsCeilings() {
        let drawing = CalmPath.Drawing(
            calm: 0.8, turnCeiling: 0.05, rollCeiling: 0.02, whole: false)
        func run(seed: UInt32) -> [CalmPath.Point] {
            var path = CalmPath(seed: seed, from: .zero, velocity: .zero, drawing: drawing)
            var points: [CalmPath.Point] = []
            var legStart = path.times.x
            var lastMean = Float.infinity
            for _ in 0..<(300 * 60) {
                let (point, velocity) = path.step(dt: Self.dt, drawing)
                points.append(point)
                #expect(velocity.x * path.sign > 0 || path.seconds < 0.1, "the angle turned back")
                #expect(simd_length(SIMD2(velocity.x, velocity.y)) <= drawing.turnCeiling + 1e-4)
                #expect(abs(velocity.w) <= drawing.rollCeiling + 1e-4)
                guard path.times.x != legStart else { continue }
                // A waypoint passed in this frame.
                let length = path.times.y - path.times.x
                #expect(length >= 5 - 1e-3 && length <= 30 + 1e-3, "a leg of \(length) s")
                let mean = abs(path.at(path.times.y).point.x - path.from.x) / length
                if lastMean.isFinite {
                    let speed = abs(path.at(path.times.x).velocity.x)
                    #expect(speed >= 0.99 * min(mean, lastMean), "\(speed) rad/s at a waypoint")
                }
                (legStart, lastMean) = (path.times.x, mean)
            }
            return points
        }
        let path = run(seed: 9)
        #expect(path == run(seed: 9))
        #expect(path != run(seed: 10))
        #expect(abs(path.last!.x) > 2, "the path turned \(path.last!.x) rad in five minutes")
    }

    /// Medium music, a torus showing: a phrase's downbeat starts a rotation that arrives 8
    /// beats on, on its beat, and the camera jumps only at a section's start. Mutations: the
    /// rotation's length the gentle tween's fails the first; a jump on any downbeat fails the
    /// second.
    @Test func aMediumRotationArrivesOnItsBeatAndJumpsWaitForASection() {
        var cuts = CameraCuts(seed: 5)
        var (rotations, cutCount) = (0, 0)
        var started: Int?
        for index in 0..<(240 * 60) {
            let moment = Self.moment(
                index, hardness: 0.5, calm: 0.2, sectionBeats: 64, formation: .torus)
            let tweening = cuts.isTweening
            let frame = cuts.step(dt: Self.dt, moment: moment, rate: 1)
            #expect(cuts.tier == .medium)
            if frame.cut {
                cutCount += 1
                #expect(moment.sectionStart, "a jump at frame \(index), not a section's start")
                started = nil
                continue
            }
            // A track's first seconds get the eased view change music that isn't hard always
            // got (`CameraCuts.settleSeconds`).
            let settled = Float(index) * Self.dt >= CameraCuts.settleSeconds
            if settled, !tweening, cuts.isTweening, moment.downbeat { started = index }
            if let start = started, tweening, !cuts.isTweening {
                let beats = Float(index + 1 - start) / Float(Self.framesPerBeat)
                #expect(abs(beats - 8) <= 1.5 / Float(Self.framesPerBeat), "\(beats) beats")
                rotations += 1
                started = nil
            }
        }
        #expect(rotations > 4, "\(rotations) rotations")
        #expect(cutCount > 1, "\(cutCount) jumps")
    }

    /// Through the rig, the music moving from hard to calm, medium and calm again at sections'
    /// starts: no frame but a cut turns the view by 0.25 rad, moves the eye's distance by 10%
    /// or rolls it by 0.02 rad, the bounds of `DirectorTests.theRigsViewMovesOnlyByACut`.
    /// Mutation: the calm path starts from rest at the front view, not from the frame shown,
    /// fails.
    @Test func noPoseJumpsAcrossATierChange() {
        var cuts = CameraCuts(seed: 2)
        var rig = CameraRig()
        var inputs = CameraRig.Inputs()
        (inputs.dt, inputs.orbits) = (Self.dt, false)
        inputs.shape.framing = Formation.torus.cameraFraming
        let parts: [(hardness: Float, calm: Float)] = [
            (0.9, 0.1), (0.2, 0.9), (0.5, 0.2), (0.2, 0.9),
        ]
        var last: CameraRig.Pose?
        var tiers: [CameraTier] = []
        for index in 0..<(4 * 64 * Self.framesPerBeat) {
            let part = parts[index / (64 * Self.framesPerBeat)]
            inputs.move = cuts.step(
                dt: Self.dt,
                moment: Self.moment(
                    index, hardness: part.hardness, calm: part.calm, sectionBeats: 64,
                    formation: .torus),
                rate: 1)
            if tiers.last != cuts.tier { tiers.append(cuts.tier!) }
            let pose = rig.step(inputs)
            defer { last = pose }
            guard let last, !pose.cut else { continue }
            let (a, b) = (last.camera, pose.camera)
            let turn = acos(min(simd_dot(a.back, b.back), 1))
            #expect(turn < 0.25, "frame \(index) turned \(turn)")
            #expect(abs(log(b.distance / a.distance)) < 0.1, "\(a.distance) to \(b.distance)")
            #expect(abs(b.roll - a.roll) < 0.02, "frame \(index) rolled \(b.roll - a.roll)")
        }
        #expect(tiers == [.hard, .calm, .medium, .calm], "\(tiers)")
    }
}
