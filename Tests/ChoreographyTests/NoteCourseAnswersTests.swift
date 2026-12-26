import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// The director's use of the melody's register, the bass's pitch and the filter's sweep over
/// the track (ADR 0507), on written courses.
@Suite(.largeStack) struct NoteCourseAnswersTests {
    static let dt: Float = 1.0 / 60
    /// A melody an octave and a half up at 60 s of 120.
    static let register = CourseScaleTests.course(120) {
        NoteCourses.register(ofKey: $0 < 60 ? 60 : 78)
    }

    /// The hue's reach, the side the melody's key is on and the camera's lean after 20 s of the
    /// melody on `key` leading, read from `at` into the track of `course`.
    static func led(_ course: Course?, key: Float, at: Double) -> (
        reach: Float, side: Float, camera: Float
    ) {
        var voice = LeadVoice()
        LeadVoiceTests.run(&voice, seconds: 20, [.melody: 0.9], section: true)
        var channels = LeadChannels()
        for index in 0..<(20 * 60) {
            channels.step(
                voice: voice, targets: (key, nil, key), strength: 1, busy: false, onsetRate: 1,
                dt: dt)
            channels.register.step(
                course, at: at + Double(index) * Double(dt), key: key, voice: voice,
                barSeconds: 2, dt: dt)
        }
        return (channels.register.hueReach, channels.side(of: key), channels.register.camera)
    }

    /// The track's top register is the furthest the hue, the place and the camera's lean go, and
    /// an early phrase stays lower, though each is all the notes played lately; with no course
    /// each is as before. Fails if a note is read against the last half minute's alone.
    @Test func theTopRegisterIsTheFurthest() {
        let early = Self.led(Self.register, key: 60, at: 10)
        let top = Self.led(Self.register, key: 78, at: 80)
        #expect(top.reach > 0.99 && early.reach < 0.6, "\(early), \(top)")
        #expect(top.side > 0.9 && early.side < -0.9)
        #expect(early.camera < -0.85 && top.camera > 0.85)
        for key: Float in [60, 78] {
            #expect(Self.led(nil, key: key, at: 10) == (1, 0, 0))
        }
    }

    /// The eased camera moves' heights lean with the register within the reach they had, and a
    /// lean of 0 is the drawn height exactly.
    @Test func theCamerasNextMoveLeansWithinItsReach() {
        for step in 0...20 {
            let drawn = Float(step) / 10 - 1
            #expect(CameraCuts.leaned(drawn, to: 0) == drawn)
            #expect(CameraCuts.leaned(drawn, to: 1) >= drawn)
            #expect(CameraCuts.leaned(drawn, to: -1) <= drawn)
            #expect(abs(CameraCuts.leaned(drawn, to: 1)) <= 1)
        }
    }

    /// A line on its middle notes for 60 s, its lowest for 20, its middle and its highest.
    static let bass = CourseScaleTests.course(120) {
        $0 < 60 ? 0.5 : $0 < 80 ? 0.15 : $0 < 100 ? 0.5 : 0.85
    }

    /// The flow is stronger and slower through the drop to the lowest notes and weaker and
    /// quicker at the climb, never by a jump; with no course, or the lever at 0, it is as it was.
    /// Fails if the course isn't read, or the weight takes its target at once.
    @Test func aBassDropWeighsTheFlow() {
        let still = Direction(base: TuningValues())
        func flows(_ course: Course?, lever: Float) -> [SIMD2<Float>] {
            var weight = BassWeight()
            return (0..<(120 * 60)).map { index in
                weight.step(
                    course, at: Double(index) / 60, lever: lever, beat: 0.5, dt: Self.dt)
                var direction = still
                weight.apply(to: &direction, swung: 0, textured: 0)
                return SIMD2(
                    direction.flowStrength / still.flowStrength,
                    direction.flowSpeed / still.flowSpeed)
            }
        }
        let made = flows(Self.bass, lever: 1)
        #expect(abs(made[50 * 60].x - 1) < 0.01)
        let (low, high) = (made[78 * 60], made[118 * 60])
        #expect(low.x > 1.2 && low.y < 0.8 && high.x < 0.8 && high.y > 1.2, "\(low), \(high)")
        let steps = zip(made, made.dropFirst()).map { abs($1.x - $0.x) }
        #expect(steps.max()! < 0.02, "\(steps.max()!)")
        for flow in [flows(nil, lever: 1), flows(Self.bass, lever: 0)] {
            #expect(flow.allSatisfy { $0 == SIMD2(1, 1) })
        }
    }

    /// While a wobble swings the flow's strength the weight leaves it to it, and sizes its swing.
    @Test func aWobbleKeepsTheFlowsStrengthToItself() {
        var weight = BassWeight()
        for _ in 0..<600 {
            weight.step(Self.bass, at: 70, lever: 1, beat: 0.5, dt: Self.dt)
        }
        var direction = Direction(base: TuningValues())
        let strength = direction.flowStrength
        weight.apply(to: &direction, swung: 1, textured: 1)
        #expect(direction.flowStrength == strength)
        #expect(direction.flowSpeed == Direction(base: TuningValues()).flowSpeed)
    }

    /// Where the map says the filter sweeps, a live extent at the top of the track's own range
    /// swings the texture more than live alone, by no more than the hint's trust; outside the
    /// stretch, and with no course, it is the live swing exactly.
    @Test func aStretchThatSweepsSizesTheTexture() {
        let swept = CourseScaleTests.course(120) { $0 < 60 ? 0 : $0 < 110 ? 0.05 : 0.3 }
        var synth = SynthFeatures.zero
        (synth.acidResonance, synth.acidTravel, synth.acidFrequency) = (0.6, 1, 0.8)
        var sweep = SweepReading.none
        sweep.extentOctaves = 0.9
        func texture(_ course: Course?, at: Double) -> Float {
            var acid = AcidRise()
            for _ in 0..<(12 * 60) {
                acid.step(synth, sweep: sweep, swept: course, at: at, lever: 1, dt: Self.dt)
            }
            return acid.texture
        }
        let live = texture(nil, at: 90)
        #expect(texture(swept, at: 20) == live)
        let sized = texture(swept, at: 90)
        let most = 0.8 * (1 - AcidRise.narrowSwing) * SweepReading.trust
        #expect(sized > live + 0.02 && sized < live + most, "\(sized) against \(live)")
    }

    /// A sweep in a part lifts the acid line's strength there by the hint's trust at most, and
    /// leaves every other's as it was.
    @Test func theBudgetSeesTheSweepAsAHint() throws {
        var map = CourseLeadsTests.map
        let before = try #require(CourseLeads.strengths(in: map))
        map.deep?.sweep = CourseScaleTests.course(120) { $0 < 40 ? 0.6 : 0 }
        let after = try #require(CourseLeads.strengths(in: map))
        let acid = AnswerBudget.Answer.acid.rawValue
        let (was, now) = (before[0][acid]!, after[0][acid]!)
        #expect(now > was && now <= was + SweepReading.trust, "\(was), \(now)")
        #expect(Array(after[1...]) == Array(before[1...]))
        #expect(after[0][AnswerBudget.Answer.kick.rawValue] == before[0][0])
    }
}
