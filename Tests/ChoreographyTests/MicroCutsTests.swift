import Testing
import simd

@testable import Analysis
@testable import Choreography

/// Small cuts on a run of hits (`MicroCuts`, ADR 0633).
@Suite(.largeStack) struct MicroCutsTests {
    static let dt: Float = 1 / 60
    static let beat: Float = 0.45

    /// Hits on each beat, and for the last of every four bars on each sixteenth, over a hard
    /// part: every step's cuts, stepped as the director steps them.
    static func run(
        seed: UInt32, lever: Float = 1, arcs: Float = 0, bars: Int = 128, energy: Float = 0.9,
        wild: Float = 1, hardness: Float = 0.8, calm: Float = 0, fills: Bool = true,
        change: (Int, inout CameraCuts.Moment) -> Void = { _, _ in }
    ) -> [CameraCuts] {
        var cuts = CameraCuts(seed: seed)
        (cuts.micro.share, cuts.arcs.share, cuts.course.energy) = (lever, arcs, energy)
        cuts.course.wild = wild
        var frames: [CameraCuts] = []
        var before = 0
        for index in 0..<Int(Float(4 * bars) * beat / dt) {
            let beats = Float(index) * dt / beat
            let sixteenth = Int(beats * 4)
            let isFill = fills && sixteenth / 4 % 16 >= 12
            if sixteenth != before, isFill || sixteenth % 4 == 0 {
                cuts.micro.hear(.init(strength: 0.7, late: 0))
            }
            before = sixteenth
            var moment = CameraCuts.Moment(hardness: hardness, calm: calm)
            let whole = Int(beats)
            moment.beatBegan = Int(max(beats - dt / beat, 0)) != whole
            moment.barLine = moment.beatBegan && whole % 4 == 0
            moment.beats = whole
            moment.beatSeconds = beat
            moment.timeToBeat = (1 - (beats - Float(whole))) * beat
            moment.swings = true
            change(index, &moment)
            _ = cuts.step(dt: dt, moment: moment, rate: 0.5)
            frames.append(cuts)
        }
        return frames
    }

    /// The angle between two steps' laid turns.
    static func turned(_ from: CameraCuts, _ to: CameraCuts) -> Float {
        let step = from.laid.frame.turn.inverse * to.laid.frame.turn
        return 2 * asin(min(simd_length(step.imag), 1))
    }

    @Test func aFillShiftsTheViewALittleAndKeepsTheTrails() {
        var courses: Set<[Int]> = []
        for seed: UInt32 in 1...3 {
            let frames = Self.run(seed: seed)
            var shifts: [Int] = []
            for index in 1..<frames.count where Self.turned(frames[index - 1], frames[index]) > 0.01
            {
                guard !frames[index].frame.cut, !frames[index].laid.goesHome else { continue }
                shifts.append(index)
                #expect(Self.turned(frames[index - 1], frames[index]) < 0.24)
            }
            // They come in the fills, which are a quarter of the time.
            let inFills = shifts.filter { Int(Float($0) * Self.dt / Self.beat) % 16 >= 12 }
            #expect(shifts.count > 8, "\(shifts.count)")
            #expect(Double(inFills.count) > 0.8 * Double(shifts.count))
            courses.insert(shifts)
        }
        #expect(courses.count == 3)
    }

    /// A tom or a clap heats the run by when it struck, told late or answered as it sounds.
    @Test func aTomCountsFromWhenItStruck() {
        func rise(late: Int, clap: Bool) -> Float {
            var cuts = CameraCuts(seed: 3)
            var rise: Float = 0
            // A kick at frame 12, and a tom struck 18 frames after it.
            for frame in 1...60 {
                var features = LiveFeatures(bands: .zero, level: 0.5, onsets: .zero, isTapped: true)
                if frame == 12 { (features.drums.kick, features.drums.kickConfidence) = (0.8, 1) }
                if frame == 30 + late {
                    let seconds = Float(late) / 120
                    if clap {
                        (features.drums.clap, features.drums.clapLateSeconds) = (0.8, seconds)
                    } else {
                        (features.drums.tom, features.drums.tomLateSeconds) = (0.8, seconds)
                    }
                }
                cuts.hear(features, riff: .none)
                let cooled = cuts.micro.run * exp(-1 / (120 * MicroCuts.coolBeats * 0.5))
                _ = cuts.micro.step(dt: 1 / 120, beat: 0.5, share: 1, onBar: false)
                if frame == 30 + late { rise = cuts.micro.run - cooled }
            }
            return rise
        }
        for clap in [false, true] {
            let now = rise(late: 0, clap: clap)
            #expect(now > 0.1)
            for late in [12, 24] { #expect(abs(rise(late: late, clap: clap) - now) < 1e-3) }
        }
    }

    /// The rig shows a shift whole in its frame, and says no cut, at which trails would start over.
    @Test func aShiftShowsAtOnceWithNoCut() {
        var rig = CameraRig()
        var inputs = CameraRig.Inputs()
        (inputs.dt, inputs.orbits, inputs.glideSeconds) = (Self.dt, false, 0.6)
        let before = rig.step(inputs)
        var laid = CameraLaid()
        laid.move(by: SIMD2(0.08, 0.03), near: 0.97)
        inputs.move.laid = laid.frame
        let after = rig.step(inputs)
        let turn = acos(min(simd_dot(before.camera.back, after.camera.back), 1))
        #expect(abs(turn - 0.0854) < 1e-3, "\(turn)")
        #expect(abs(after.camera.distance / before.camera.distance - 0.97) < 1e-3)
        #expect(!after.cut)
    }

    @Test func aSteadyBeatCalmMusicAndTheLeverAtZeroGetNone() {
        func shifted(_ frames: [CameraCuts]) -> Bool { frames.contains { !$0.laid.frame.isLevel } }
        for seed: UInt32 in 1...3 {
            #expect(!shifted(Self.run(seed: seed, fills: false)))
            #expect(!shifted(Self.run(seed: seed, hardness: 0.1, calm: 0.9)))
            #expect(!shifted(Self.run(seed: seed, energy: 0.1, hardness: 0.3)))
            #expect(!shifted(Self.run(seed: seed, lever: 0)))
            #expect(!shifted(Self.run(seed: seed, wild: 0)))
        }
    }

    /// The quickest moves are for the wild parts (round 27): a breakdown at Androgenous's middling
    /// energy, 0.55, has next to none of them, a main part and drums that play alone have them whole.
    @Test func theQuickestMovesWaitForAWildPart() {
        #expect(CameraCourse.wild(0.55, solo: 0) < 0.1)
        #expect(CameraCourse.wild(0.7, solo: 0) > 0.5)
        #expect(CameraCourse.wild(0.95, solo: 0) == 1)
        #expect(CameraCourse.wild(0.3, solo: 1) == 1)
        // A half turn as a sequence's eased step: its fastest point, by how wild the part is.
        func fastest(_ wild: Float) -> Float {
            var cuts = CameraCuts(seed: 1)
            (cuts.course.share, cuts.course.wild) = (1, wild)
            let seconds = cuts.unwhipped(0.35, turn: .pi, to: 0)
            return ShotMove.minimumJerkPeak * .pi / seconds
        }
        #expect(abs(fastest(0) - 0.7) < 0.01 && abs(fastest(1) - 2.2) < 0.01)
        // A break's jumps, thick enough for the closest step where the part is wild.
        var pace = BreakPace()
        for _ in 0..<600 {
            pace.advance(slope: 1, density: 1, threshold: 0.6, beat: 0.5, dt: 1 / 120)
        }
        #expect(pace.step(lever: 1) == 3 && pace.step(lever: 0.1) == nil)
    }
}
