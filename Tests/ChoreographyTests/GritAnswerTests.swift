import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// The distortion of each part in the body's roughness (`GritAnswer`, ADR 0512), on written
/// courses.
@Suite(.largeStack) struct GritAnswerTests {
    /// A 40 s track of two sections, the second from 20 s, whose distortion is `clean` a second
    /// in the first and `distorted` in the second; without, no course.
    static func map(_ clean: Float, _ distorted: Float, course: Bool = true) -> SongMap {
        var map = SongFollowerTests.deepened(
            SongPlanTests.map(
                duration: 40,
                [
                    SongPlanTests.Part(start: 0, kind: .main, intensity: 0.8),
                    SongPlanTests.Part(start: 20, kind: .main, intensity: 0.8),
                ]))
        if course {
            map.deep?.distortion = CourseScaleTests.course(40) { $0 < 20 ? clean : distorted }
        }
        return map
    }

    static func frames(_ map: SongMap?, lever: Double) -> [Direction] {
        var base = TuningValues()
        base[.gritAnswer] = lever
        return DirectorTests.run(
            seconds: 36, base: base, director: Director(seed: 5), map: map,
            source: DirectorTests.hard
        ).map(\.direction)
    }

    /// The distorted part has more noise and a harder edge than with the lever off and the
    /// clean one less and a softer, turning over about a bar, with the light the same to the
    /// bit. Fails if the course isn't read, jumps, or lights the flock.
    @Test func aDistortedPartIsRougherAndHarder() {
        let map = Self.map(0.05, 0.7)
        let (on, off) = (Self.frames(map, lever: 1), Self.frames(map, lever: 0))
        let (clean, rough) = (18 * 60, 34 * 60)
        #expect(on[clean].grit < -0.9 && on[rough].grit > 0.9)
        #expect(on[clean].swarm.noise < 0.85 * off[clean].swarm.noise)
        #expect(on[rough].swarm.noise > 1.2 * off[rough].swarm.noise)
        #expect(on[clean].body.softness >= off[clean].body.softness)
        #expect(on[rough].body.softness <= off[rough].body.softness)
        #expect(zip(on, off).allSatisfy { $0.light == $1.light })
        let steps = zip(on, on.dropFirst()).map { abs($1.grit - $0.grit) }
        #expect(steps.max()! < 0.03, "\(steps.max()!)")
    }

    /// A track distorted throughout, one with no course and one with no map aren't moved.
    @Test func anEvenTrackAndNoMapAreAsBefore() {
        for map in [Self.map(0.7, 0.72), Self.map(0, 0, course: false), nil] {
            #expect(Self.frames(map, lever: 1).allSatisfy { $0.grit == 0 })
        }
    }

    /// The edge follows the grit whatever softness the showing drew, and gives way to a synth
    /// swell; the harmony's roughness leaves the noise to the grit as far as that leads it.
    @Test func theGritLeadsTheNoiseAndGivesWayToASwell() {
        var answer = GritAnswer()
        let map = Self.map(0.05, 0.7)
        func stepped(at seconds: Double) -> GritAnswer {
            for _ in 0..<600 {
                answer.step(
                    map.deep?.distortion, in: map.sections[map.section(at: seconds)], lever: 1,
                    barSeconds: 2, dt: 1.0 / 60)
            }
            return answer
        }
        var still = Direction(base: TuningValues())
        still.body.softness = 0.5
        func softness(_ answer: GritAnswer, swell: Float = 0) -> Float {
            var direction = still
            direction.swell = swell
            answer.apply(to: &direction)
            return direction.body.softness
        }
        let clean = stepped(at: 10)
        let rough = stepped(at: 30)
        #expect(softness(clean) > 0.6 && softness(rough) < 0.25)
        #expect(softness(rough, swell: 1) == 0.5 && rough.lead > 0.99)
    }
}
