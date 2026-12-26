import Foundation
import Testing
import simd

@testable import Choreography

/// The camera's two-step (ADR 0446): a move is one ease, and the levers' old values are the
/// old picture.
@Suite struct CameraGlideTests {
    /// FNV-1a over the bits of the values a run gives.
    struct Print {
        var value: UInt64 = 0xcbf2_9ce4_8422_2325

        mutating func add(_ x: Float) {
            for byte in withUnsafeBytes(of: x.bitPattern, Array.init) {
                value = (value ^ UInt64(byte)) &* 0x100_0000_01b3
            }
        }

        mutating func add(_ matrix: simd_float4x4) {
            for column in [matrix.columns.0, matrix.columns.1, matrix.columns.2, matrix.columns.3] {
                for index in 0..<4 { add(column[index]) }
            }
        }
    }

    /// The cuts and a rig after them over two minutes each of medium, hard and calm music at
    /// 139.5 BPM, a section every 32 beats and a phrase every 16, the shown formation turning
    /// through shapes with views and the older looks, with the clock's beat expected; the rig
    /// frames each formation as the look would.
    static func run(seed: UInt32) -> (frames: [CameraCuts.Frame], poses: [CameraRig.Pose]) {
        var cuts = CameraCuts(seed: seed)
        var rig = CameraRig()
        let dt: Float = 1 / 120
        let beat: Float = 60 / 139.5
        let formations: [Formation] = [.columns, .torus, .lattice, .rings, .sheets, .helix]
        let characters: [(hardness: Float, calm: Float)] = [(0.45, 0.1), (0.9, 0.1), (0.2, 0.8)]
        var (frames, poses) = ([CameraCuts.Frame](), [CameraRig.Pose]())
        var (time, beats) = (Float(0), 0)
        for character in characters {
            for _ in 0..<(120 * 120) {
                time += dt
                let phase = time / beat - (time / beat).rounded(.down)
                let began = Int((time / beat).rounded(.down)) > beats
                if began { beats += 1 }
                let due = ShotMove.fires(timeToBeat: (1 - phase) * beat, dt: dt)
                let formation = formations[(beats / 32) % formations.count]
                let moment = CameraCuts.Moment(
                    beatBegan: began, barLine: began && beats % 4 == 0,
                    downbeat: began && beats % 16 == 0, sectionStart: began && beats % 32 == 0,
                    hardness: character.hardness, calm: character.calm, formation: formation,
                    beatDue: due, barDue: due && (beats + 1) % 4 == 0,
                    timeToBeat: (1 - phase) * beat, beatSeconds: beat, turnCeiling: 2.5,
                    // The even sizes of before Praised Leanings (ADR 0502), which the old
                    // prints drew.
                    rollCeiling: 0.06, beats: beats, sizes: CameraShot.evenSizes)
                var inputs = CameraRig.Inputs()
                inputs.dt = dt
                inputs.orbitSpeed = 0.04
                var shape = LookShape()
                shape.framing = formation.cameraFraming
                inputs.shape = shape
                inputs.move = cuts.step(dt: dt, moment: moment, rate: 1)
                frames.append(inputs.move)
                poses.append(rig.step(inputs))
            }
        }
        return (frames, poses)
    }

    /// The run's print: each frame's move and each pose's matrix.
    static func print(_ run: (frames: [CameraCuts.Frame], poses: [CameraRig.Pose])) -> UInt64 {
        var print = Print()
        for frame in run.frames {
            for value in [frame.angle, frame.elevation, frame.distance, frame.cut ? 1 : 0] {
                print.add(value)
            }
        }
        for pose in run.poses { print.add(pose.viewProjection) }
        return print.value
    }

    /// The prints `run` gave on seeds 1 to 3 at 0a2dae7b, before Camera Glide and Camera
    /// Pace, with the tier turning hard at once when the music does (ADR 0458), not at the
    /// next section's start: the run's medium music turns hard 9 beats before one. Of the same
    /// code optimized, which moves last bits alone.
    static let old: [UInt64] = [
        0x8cc9_fe0f_a5e0_98a5, 0xd1d9_cbf2_2f9d_8444, 0x7b51_94d4_eb7b_baad,
    ]

    /// At Camera Glide 0 and Camera Pace 0 the cuts and the rig give the old picture, bit for
    /// bit, held to the prints of the tip before them.
    @Test func theLeversOldValuesAreTheOldPicture() {
        let prints = (UInt32(1)...3).map { Self.print(Self.run(seed: $0)) }
        #expect(prints == Self.old, "\(prints.map { String(format: "0x%016llx", $0) })")
    }
}

extension CameraGlideTests {
    /// The angle the view turns between each frame and the next, over `dt`, in radians a
    /// second, the rig stepped on `inputs` frame by frame.
    static func speeds(glide: Float, frames: Int, _ inputs: (Int) -> CameraRig.Inputs) -> [Float] {
        var rig = CameraRig()
        var last: simd_quatf?
        var speeds: [Float] = []
        for index in 0..<frames {
            var step = inputs(index)
            step.glideSeconds = glide
            let way = rig.step(step).camera.orientation
            if let last {
                let turn = way * last.inverse
                speeds.append(2 * atan2(simd_length(turn.imag), abs(turn.real)) / step.dt)
            }
            last = way
        }
        return speeds
    }

    /// The peaks of `speeds`: local maxima over a fifth of the highest, each with a dip under
    /// 0.7 of the lower of it and the one before between them.
    static func peaks(_ speeds: [Float]) -> Int {
        let top = speeds.max() ?? 0
        var count = 0
        var lastPeak: Float?
        var dip = Float.infinity
        for index in 1..<(speeds.count - 1) {
            dip = min(dip, speeds[index])
            guard speeds[index] > speeds[index - 1], speeds[index] >= speeds[index + 1],
                speeds[index] > 0.2 * top
            else { continue }
            if let previous = lastPeak, dip > 0.7 * min(previous, speeds[index]) {
                lastPeak = max(previous, speeds[index])
            } else {
                count += 1
                lastPeak = speeds[index]
            }
            dip = speeds[index]
        }
        return count
    }

    static let dt: Float = 1 / 120

    /// A turn of the way the parts give: the move layer eased by `move`, the columns' framing
    /// when `framed`, with no orbit.
    static func turn(
        framed: Bool, move: @escaping (Float) -> CameraCuts.Frame
    ) -> (Int) -> CameraRig.Inputs {
        { index in
            var inputs = CameraRig.Inputs()
            inputs.dt = dt
            inputs.orbits = false
            if framed {
                var shape = LookShape()
                shape.framing = Formation.columns.cameraFraming
                inputs.shape = shape
            }
            inputs.move = move(Float(index) * dt)
            return inputs
        }
    }

    /// A move over 2 s that carries the way over the columns' equator, where the framing's
    /// pull toward one pole fades out and the other's in: at Camera Glide 0 the view turns in
    /// two steps, each about ten times the move's own speed (the owner's "two quick movements
    /// instead of one fluid"); at the default 0.3 s, in one. Mutation: `CameraRig.glided`
    /// returns `target`, fails.
    @Test func aTurnAcrossAFramingsBandIsOneStep() {
        let across = Self.turn(framed: true) { t in
            CameraCuts.Frame(
                angle: 0.3,
                elevation: -0.7 + ShotMove.moved(1.4, along: .minimumJerk, at: t / 2, speed: 0))
        }
        let stepped = Self.speeds(glide: 0, frames: 480, across)
        #expect(Self.peaks(stepped) == 2, "the cause: \(Self.peaks(stepped)) peaks")
        let glided = Self.speeds(glide: 0.3, frames: 480, across)
        #expect(Self.peaks(glided) == 1, "\(Self.peaks(glided)) peaks")
        #expect(glided.max()! < 0.5 * stepped.max()!, "\(glided.max()!) of \(stepped.max()!)")
    }

    /// An eased move that goes by near the tunnel's axis: its framing holds the view off the axis on
    /// the side the move is on, which changes sides in a few frames and whips the view round. Held to the
    /// move's pace (`FramingBias`), it sets off about half as hard. A quick move with the framing on
    /// one side is as quick as without.
    @Test func aMoveByTheTunnelsLineDoesNotWhipTheView() throws {
        func speeds(_ bound: Bool, from: Float, by turn: Float, over seconds: Float) -> [Float] {
            Self.speeds(glide: 0.3, frames: 720) { index in
                let share = ShotMove.moved(
                    1, along: .minimumJerk, at: Float(index) * Self.dt / seconds, speed: 0)
                var inputs = Self.turn(framed: false) { _ in
                    CameraCuts.Frame(angle: 0.1, elevation: from + turn * share)
                }(index)
                inputs.shape.framing = CameraFraming(end: 1)
                inputs.axis = simd_normalize(SIMD3(0.15, 1, 0))
                inputs.nearSeconds = bound ? 0.3 : 0
                return inputs
            }
        }
        func jolt(_ speeds: [Float]) throws -> Float {
            try #require(zip(speeds, speeds.dropFirst()).map { abs($1 - $0) / Self.dt }.max())
        }
        let (loose, held) = (
            speeds(false, from: 0.6, by: 1.9, over: 4), speeds(true, from: 0.6, by: 1.9, over: 4)
        )
        #expect(held.max()! < 0.8 * loose.max()!, "\(held.max()!) of \(loose.max()!)")
        let (before, after) = (try jolt(loose), try jolt(held))
        #expect(after < 0.6 * before, "\(after) of \(before)")
        let (quick, same) = (
            speeds(false, from: -0.2, by: 0.7, over: 0.5),
            speeds(true, from: -0.2, by: 0.7, over: 0.5)
        )
        #expect(same.max()! > 0.95 * quick.max()!, "\(same.max()!) of \(quick.max()!)")
    }

    /// Two moves of a second each, the second starting as the first comes to rest, as a
    /// pattern's arrivals or a rotation after a return chain: at Camera Glide 0 the view stops
    /// between them; at 0.3 s they are one turn with one peak. Mutation: `CameraRig.glided`
    /// returns `target`, fails.
    @Test func twoMovesInARowAreOneTurn() {
        let chain = Self.turn(framed: false) { t in
            CameraCuts.Frame(
                angle: ShotMove.moved(0.6, along: .minimumJerk, at: t, speed: 0)
                    + ShotMove.moved(0.6, along: .minimumJerk, at: t - 1, speed: 0),
                elevation: 0.3)
        }
        #expect(Self.peaks(Self.speeds(glide: 0, frames: 600, chain)) == 2)
        #expect(Self.peaks(Self.speeds(glide: 0.3, frames: 600, chain)) == 1)
    }

    /// A way that steps without a cut, as a target replaced partway through a turn, is
    /// followed from the view's speed, which rises from rest: the first frame after the step
    /// turns at under a tenth of the turn's fastest, and the view comes to the new way within
    /// 2.5 s. Mutation: `CameraGlide.follow` forgets its speed each frame, fails: the view
    /// creeps and is still turning.
    @Test func aWayThatStepsIsFollowedFromRest() {
        let stepped = Self.turn(framed: false) { t in
            CameraCuts.Frame(angle: t < 0.5 ? 0 : 0.5, elevation: 0.2)
        }
        let speeds = Self.speeds(glide: 0.3, frames: 360, stepped)
        let after = Int(0.5 / Self.dt)
        let fastest = speeds.max()!
        #expect(speeds[after - 1] < 0.1 * fastest, "\(speeds[after - 1]) of \(fastest)")
        #expect(speeds.suffix(30).allSatisfy { $0 < 0.02 * fastest })
    }

    /// A cut takes its view whole, glide or not: the frame that cuts shows the way the parts
    /// give, as a rig that has shown nothing before does. Mutation: `CameraRig.glided`
    /// follows on a cut, fails.
    @Test func aCutTakesItsViewWhole() {
        let turning = Self.turn(framed: true) { t in CameraCuts.Frame(angle: t, elevation: 0.2) }
        func inputs(_ index: Int) -> CameraRig.Inputs {
            var inputs = turning(index)
            inputs.glideSeconds = 0.3
            if index == 120 { inputs.move = CameraCuts.Frame(angle: 2, elevation: -0.4, cut: true) }
            return inputs
        }
        var rig = CameraRig()
        for index in 0..<120 { _ = rig.step(inputs(index)) }
        var fresh = CameraRig()
        #expect(
            rig.step(inputs(120)).camera.orientation.vector
                == fresh.step(inputs(120)).camera.orientation.vector)
    }

    /// The renderer's and the corpus runs' inputs read Camera Glide from the panel, 0.3 s by
    /// default, so the glide is on in the app.
    @Test func theInputsReadTheLever() {
        var base = TuningValues()
        #expect(base.float(.cameraGlide) == 0.3)
        base[.cameraGlide] = 0.7
        let direction = Direction(base: base)
        let inputs = CameraRig.Inputs(
            dt: Self.dt, DirectedTuning(base: base, direction: direction), orbits: true,
            look: direction.look, organic: direction.shapeOrganic,
            ambience: direction.ambience, direction: direction, move: direction.camera)
        #expect(inputs.glideSeconds == 0.7)
    }

    /// With the director off the panel's camera is its own: the glide smoothed it too. A rig
    /// fed the panel's inputs, no direction, at Camera Glide 0.7, turns through the orbit and
    /// a change of framing as one at Glide 0 does, bit for bit.
    @Test func theDirectorOffHasNoGlide() {
        var base = TuningValues()
        base[.cameraGlide] = 0.7
        let direction = Direction(base: base)
        var (rig, old, gliding) = (CameraRig(), CameraRig(), CameraRig())
        var differs = false
        for index in 0..<240 {
            var inputs = CameraRig.Inputs(
                dt: Self.dt, base, orbits: true, look: direction.look,
                organic: direction.shapeOrganic, ambience: direction.ambience, direction: nil,
                move: CameraCuts.Frame())
            inputs.orbitSpeed = 0.5
            if index >= 120 { inputs.shape.framing = Formation.columns.cameraFraming }
            var (zero, glide) = (inputs, inputs)
            (zero.glideSeconds, glide.glideSeconds) = (0, 0.7)
            #expect(inputs.glideSeconds == 0)
            let shown = rig.step(inputs).viewProjection
            #expect(shown == old.step(zero).viewProjection, "frame \(index)")
            differs = differs || shown != gliding.step(glide).viewProjection
        }
        // The run is one the glide would have changed.
        #expect(differs)
    }
}
