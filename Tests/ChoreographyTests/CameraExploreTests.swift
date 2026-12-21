import Foundation
import Testing
import simd

@testable import Choreography

/// The camera's look round from inside (`CameraExplore`).
@Suite struct CameraExploreTests {
    /// Six minutes of medium music at 139.5 BPM, a section every 32 beats, on the torus, the
    /// cuts and a rig stepped as the director steps them, the look round at `depth` and
    /// `lean`; nil steps no look round at all, as before it.
    static func run(seed: UInt32, depth: Float?, seconds: Float = 360, lean: Float = 0) -> (
        frames: [CameraCuts.Frame], poses: [CameraRig.Pose]
    ) {
        var cuts = CameraCuts(seed: seed)
        var rig = CameraRig()
        let dt: Float = 1 / 120
        let beat: Float = 60 / 139.5
        var (frames, poses) = ([CameraCuts.Frame](), [CameraRig.Pose]())
        var (time, beats) = (Float(0), 0)
        for _ in 0..<Int(seconds / dt) {
            time += dt
            let phase = time / beat - (time / beat).rounded(.down)
            let began = Int((time / beat).rounded(.down)) > beats
            if began { beats += 1 }
            let due = ShotMove.fires(timeToBeat: (1 - phase) * beat, dt: dt)
            let moment = CameraCuts.Moment(
                beatBegan: began, barLine: began && beats % 4 == 0,
                downbeat: began && beats % 16 == 0, sectionStart: began && beats % 32 == 0,
                holding: depth != nil && cuts.explore.holding, hardness: 0.45, calm: 0.1,
                formation: .torus, beatDue: due, barDue: due && (beats + 1) % 4 == 0,
                timeToBeat: (1 - phase) * beat, beatSeconds: beat, turnCeiling: 2.5,
                rollCeiling: 0.06, pace: 4, beats: beats)
            var inputs = CameraRig.Inputs()
            (inputs.dt, inputs.orbitSpeed, inputs.glideSeconds) = (dt, 0.04, 0.3)
            var shape = LookShape()
            shape.framing = Formation.torus.cameraFraming
            inputs.shape = shape
            if let depth {
                cuts.explore.step(
                    dt: dt, moment: moment, tier: cuts.tier, depth: depth, lean: lean)
                inputs.move = cuts.explore.applied(to: cuts.step(dt: dt, moment: moment, rate: 1))
            } else {
                inputs.move = cuts.step(dt: dt, moment: moment, rate: 1)
            }
            frames.append(inputs.move)
            poses.append(rig.step(inputs))
        }
        return (frames, poses)
    }

    /// At Camera Explore 0 the cuts and the rig give, bit for bit, what they gave before the
    /// look round existed.
    @Test func atZeroItIsTheOldPicture() {
        for seed in UInt32(1)...2 {
            let old = Self.run(seed: seed, depth: nil)
            let off = Self.run(seed: seed, depth: 0)
            #expect(off.frames == old.frames, "seed \(seed)")
            #expect(
                off.poses.map(\.viewProjection) == old.poses.map(\.viewProjection), "seed \(seed)")
        }
    }

    /// At the default the look round comes in, goes in, turns the
    /// view more than a radian about the center on a smooth path, and comes back out; every
    /// pose is finite.
    @Test func atTheDefaultItLooksRoundFromInside() {
        let depth = Float(TuningValues().float(.cameraExplore))
        #expect(depth > 0)
        let run = Self.run(seed: 3, depth: depth)
        let shares = run.frames.map(\.explore)
        #expect(shares.contains(depth), "never all the way in")
        #expect(
            run.poses.allSatisfy { pose in
                (0..<4).allSatisfy { column in
                    let c = pose.viewProjection[column]
                    return c.x.isFinite && c.y.isFinite && c.z.isFinite && c.w.isFinite
                }
            })
        func mean(_ values: [Float]) -> Float { values.reduce(0, +) / Float(max(values.count, 1)) }
        let inside = mean(
            run.frames.indices.filter { run.frames[$0].explore == depth }.map {
                run.poses[$0].camera.distance
            })
        let outside = mean(
            run.frames.indices.filter { run.frames[$0].explore == 0 }.map {
                run.poses[$0].camera.distance
            })
        #expect(inside < 0.5 * outside, "inside \(inside), outside \(outside)")
        let turns = run.frames.map { 2 * acos(min(abs($0.exploreTurn.real), 1)) }
        #expect((turns.max() ?? 0) > 1, "the view turned \(turns.max() ?? 0) rad at most")
        // One slow path: the turn changes by under a hundredth of a radian a frame.
        let steps = zip(run.frames, run.frames.dropFirst()).map { a, b in
            2 * acos(min(abs(simd_dot(a.exploreTurn.vector, b.exploreTurn.vector)), 1))
        }
        #expect((steps.max() ?? 0) < 0.01, "a step of \(steps.max() ?? 0) rad")
    }

    /// On a calm part of a fast track (plan entry 4p) the look round comes sooner and stays
    /// longer: over ten minutes on the same seed it is in for more of the time, and music
    /// that isn't both leans none. Mutation: the step ignoring `lean`.
    @Test func aCalmPartOfAFastTrackLooksRoundMore() {
        #expect(CameraExplore.lean(pace: 0.9, calm: 0.6) == 1)
        #expect(CameraExplore.lean(pace: 0.9, calm: 0.1) == 0)
        #expect(CameraExplore.lean(pace: 0.3, calm: 0.6) == 0)
        // A quiet part of a fast, hard track leans too under Praised Leanings (ADR 0502), as
        // at Lover's Acid 5:01 (the track's calm 0.09, the part's energy 0.07); a loud part
        // leans none, and with the lever off the quiet part as before.
        #expect(CameraExplore.lean(pace: 0.9, calm: 0.09, partEnergy: 0.07, leanings: 1) == 1)
        #expect(CameraExplore.lean(pace: 0.9, calm: 0.09, partEnergy: 0.7, leanings: 1) == 0)
        #expect(CameraExplore.lean(pace: 0.9, calm: 0.09, partEnergy: 0.07, leanings: 0) == 0)
        #expect(CameraExplore.lean(pace: 0.3, calm: 0.09, partEnergy: 0.07, leanings: 1) == 0)
        func inside(_ lean: Float) -> Float {
            let frames = Self.run(seed: 3, depth: 1, seconds: 600, lean: lean).frames
            return Float(frames.filter { $0.explore > 0 }.count) / Float(frames.count)
        }
        let (usual, leaning) = (inside(0), inside(1))
        #expect(leaning > 1.4 * usual && usual > 0, "\(usual) to \(leaning)")
    }

    /// While the look round is in, the aim wanders off the center about the eye, slowly, and
    /// never steps; the eye's way from the center is the turn's, as before. Mutation: the rig
    /// not turning the aim keeps it on the center.
    @Test func insideTheAimWandersSlowlyAndNeverSteps() {
        let run = Self.run(seed: 3, depth: 1)
        // How far the view looks off the center, in radians.
        let off = run.poses.map { pose in
            let toCenter = simd_normalize(-pose.camera.eye)
            return acos(min(max(simd_dot(-pose.camera.back, toCenter), -1), 1))
        }
        let inside = run.frames.indices.filter { run.frames[$0].explore == 1 }
        #expect(inside.map { off[$0] }.max()! > 0.2, "the aim stayed on the center")
        #expect(
            run.frames.indices.filter { run.frames[$0].explore == 0 }.allSatisfy {
                off[$0] < 1e-3
            })
        let steps = zip(off, off.dropFirst()).map { abs($1 - $0) }
        // Under 0.6 rad a second, at 120 frames a second.
        #expect(steps.max()! < 0.005, "a step of \(steps.max()!) rad")
        for second in stride(from: Float(0), to: 300, by: 1.0 / 60) {
            let a = InsideLook.angles(clock: second, share: 1)
            let b = InsideLook.angles(clock: second + 1.0 / 60, share: 1)
            #expect(simd_length(b - a) < 0.1 / 60 && all(abs(a) .<= InsideLook.reach))
        }
    }
}
