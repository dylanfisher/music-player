import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// Toms and claps answered through the snare's throw (`TomClapAnswer`, ADR 0475), on scripted
/// drum readings through the director's drum step at 60 fps.
@Suite(.largeStack) struct TomClapAnswerTests {
    static let dt: Float = 1.0 / 60

    /// A tom of strength 0.8, `step` semitones from the last.
    static func tom(_ hz: Float, step: Float) -> DrumReading {
        var drums = DrumReading.none
        (drums.tom, drums.tomPitchHz, drums.tomStep) = (0.8, hz, step)
        return drums
    }

    /// A clap the tracker reports with the snare it also hears in it.
    static let clapAndSnare: DrumReading = {
        var drums = HeardKickTests.snare
        drums.clap = 0.8
        return drums
    }()

    /// Each frame's snare throw, way and part over `script`, one reading a frame (`.none`
    /// where it has none), at Tom and Clap Answer `lever`.
    static func run(_ script: [Int: DrumReading], frames: Int, lever: Float) -> [Direction] {
        var director = Director()
        var base = TuningValues()
        base[.tomClapAnswer] = Double(lever)
        var made: [Direction] = []
        for frame in 0..<frames {
            var direction = Direction(base: base)
            direction.kick = 0.8
            director.stepDrumWaves(
                &direction, kickFires: false,
                features: HeardKickTests.features(script[frame] ?? .none), beat: 0.5,
                dt: Self.dt, base: base)
            made.append(direction)
        }
        return made
    }

    /// Three toms falling 200, 150, 110 Hz, 9 frames apart, then a clap with its snare at
    /// frame 60 and a snare alone at frame 90.
    static let script: [Int: DrumReading] = [
        0: tom(200, step: 0), 9: tom(150, step: -5), 18: tom(110, step: -5.3),
        60: clapAndSnare, 90: HeardKickTests.snare,
    ]

    /// At 0 nothing changes: the frames are those of the same snares with no toms nor claps.
    @Test func atZeroNothingChanges() {
        let plain: [Int: DrumReading] = [60: HeardKickTests.snare, 90: HeardKickTests.snare]
        let off = Self.run(Self.script, frames: 100, lever: 0)
        #expect(off == Self.run(plain, frames: 100, lever: 0))
        #expect(off.allSatisfy { $0.value(of: .tomClapAnswer) == 0 })
    }

    /// Raised, each tom throws pieces of the body on its own frame, never the whole, the way
    /// turning clockwise from up as the pitch falls; the clap lights the edges a little every
    /// way in place of the snare's throw; a snare alone throws as it did at 0.
    @Test func raisedEachAnswerFiresAtItsHit() {
        let on = Self.run(Self.script, frames: 100, lever: 1)
        let off = Self.run(Self.script, frames: 100, lever: 0)
        let thrown = on.indices.filter { on[$0].snareTwist != 0 }
        #expect(thrown == [0, 9, 18, 60, 90])
        let toms = [0, 9, 18].map { on[$0] }
        #expect(toms.allSatisfy { $0.snareTwist > 0 && $0.snarePart.kind != .whole })
        let angles = toms.map { atan2($0.snareWay.y, $0.snareWay.x) }
        #expect(abs(angles[0] - .pi / 2) < 1e-4)
        #expect(angles[0] > angles[1] && angles[1] > angles[2], "\(angles)")
        #expect(on[60].snarePart.edges && on[60].snareSpray.spread == 1)
        #expect(on[60].snareTwist > 0 && on[60].snareTwist < abs(off[60].snareTwist))
        #expect(!off[60].snarePart.edges || off[60].snareSpray.spread < 1)
        #expect(on[90].snareTwist == off[90].snareTwist && on[90].snarePart == off[90].snarePart)
        #expect(on[60].value(of: .tomClapAnswer)! > 0.5)
    }

    /// Toms running hold a fill's beats back for a run's length, and a frame that reads the
    /// same tom again throws once.
    @Test func tomsRunAndAreReadOnce() {
        var answer = TomClapAnswer()
        answer.step(Self.tom(150, step: 0), lever: 1, dt: Self.dt)
        #expect(answer.tom > 0 && answer.rolling)
        answer.step(Self.tom(150, step: 0), lever: 1, dt: Self.dt)
        #expect(answer.tom == 0)
        for _ in 0..<70 { answer.step(.none, lever: 1, dt: Self.dt) }
        #expect(!answer.rolling)
        answer.step(Self.tom(150, step: 0), lever: 0, dt: Self.dt)
        #expect(answer.tom == 0 && !answer.rolling && answer.marker == 0)
    }
}
