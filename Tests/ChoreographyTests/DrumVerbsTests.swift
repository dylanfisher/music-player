import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// Each drum its own verb (`DrumVerbs`, ADR 0487): the pairing per track, each drum's hit on
/// its verb's channel alone, nothing at Drum Verbs 0, and every lasting verb easing.
@Suite(.largeStack) struct DrumVerbsTests {
    static let dt: Float = 1.0 / 60
    static let beat: Float = 0.5

    /// The channels the verbs answer on that differ between `a` and `b`.
    static func moved(_ a: Direction, _ b: Direction) -> Set<String> {
        var moved: Set<String> = []
        if a.flash != b.flash { moved.insert("flash") }
        if a.snareTwist != b.snareTwist { moved.insert("snare") }
        if a.shock != b.shock { moved.insert("shock") }
        if a.orbAttraction != b.orbAttraction { moved.insert("orbs") }
        if a.release != b.release { moved.insert("release") }
        if a.baseHue != b.baseHue { moved.insert("hue") }
        return moved
    }

    /// A direction as the director leaves it on `drum`'s hit: the kick's or the snare's flash
    /// running, a clap's lit throw.
    static func hit(_ drum: DrumVerbs.Drum?) -> Direction {
        var direction = Direction(base: TuningValues())
        direction.flash.level = 0.8
        if drum == .kick || drum == .snare {
            direction.flash.size = 0.6
            direction.flash.fromSnare = drum == .snare
        }
        if drum == .clap { direction.snareTwist = 0.4 }
        return direction
    }

    static func hits(_ drum: DrumVerbs.Drum) -> DrumVerbs.Hits {
        var hits = DrumVerbs.Hits()
        switch drum {
        case .kick: hits.kick = 0.8
        case .snare: hits.snare = 0.8
        case .tom: hits.tom = 0.8
        case .clap: hits.clap = 0.8
        case .crash: break
        }
        return hits
    }

    /// The channels `drum`'s one hit moves over a second on track `seed` at `lever`, and the
    /// crash's light share at its end; a crash rings at 0.8.
    static func answer(
        _ drum: DrumVerbs.Drum, seed: UInt32, lever: Float = 1
    ) -> (moved: Set<String>, crashLight: Float) {
        var verbs = DrumVerbs()
        var moved: Set<String> = []
        for frame in 0..<60 {
            let first = frame == 0
            verbs.hear(
                first ? hits(drum) : DrumVerbs.Hits(), seed: seed, lever: lever, dt: dt)
            verbs.step(
                crash: drum == .crash ? 0.8 : 0, kickShare: 1, snareShare: 1, beat: beat, dt: dt)
            let before = hit(first ? drum : nil)
            var after = before
            verbs.apply(to: &after)
            moved.formUnion(Self.moved(before, after))
        }
        return (moved, verbs.crashLight)
    }

    /// A track keeps its pairing, every pairing gives each drum its own verb, and two tracks
    /// differ.
    @Test func eachTrackDrawsItsOwnPairingAndKeepsIt() {
        let pairings = (UInt32(1)...20).map { DrumVerbs.pairing(seed: $0) }
        for (index, pairing) in pairings.enumerated() {
            #expect(pairing == DrumVerbs.pairing(seed: UInt32(index + 1)))
            #expect(Set(pairing) == Set(DrumVerbs.Verb.allCases))
        }
        #expect(Set(pairings.map { $0.map(\.rawValue) }).count > 10)
        var verbs = DrumVerbs()
        verbs.hear(DrumVerbs.Hits(), seed: 3, lever: 1, dt: Self.dt)
        #expect(verbs.verbs == DrumVerbs.pairing(seed: 3))
    }

    /// Over enough tracks that every drum meets every verb, a drum's hit moves its verb's
    /// channel and none of the others; a drum on another verb than light gives its light up.
    @Test func eachDrumsHitMovesItsVerbsChannelAlone() {
        let verbChannel: [DrumVerbs.Verb: String] = [
            .burst: "shock", .bloom: "orbs", .thrown: "release", .hue: "hue",
        ]
        let ownLight: [DrumVerbs.Drum: String] = [.kick: "flash", .snare: "flash", .clap: "snare"]
        var met: Set<[Int]> = []
        for seed in UInt32(1)...60 {
            let pairing = DrumVerbs.pairing(seed: seed)
            for drum in DrumVerbs.Drum.allCases {
                let verb = pairing[drum.rawValue]
                met.insert([drum.rawValue, verb.rawValue])
                let (moved, crashLight) = Self.answer(drum, seed: seed)
                var expected: Set<String> = []
                if verb == .light {
                    if drum == .tom { expected = ["flash"] }
                } else {
                    expected.insert(verbChannel[verb]!)
                    if let light = ownLight[drum] { expected.insert(light) }
                }
                #expect(moved == expected, "seed \(seed), \(drum) on \(verb)")
                if drum == .crash {
                    #expect((crashLight == 1) == (verb == .light), "seed \(seed) on \(verb)")
                }
            }
        }
        #expect(met.count == DrumVerbs.Drum.allCases.count * DrumVerbs.Verb.allCases.count)
    }

    /// At Drum Verbs 0 every drum's hit leaves the direction as it was, and a crash keeps
    /// its whole wash.
    @Test func atZeroEveryDrumAnswersAsBefore() {
        for seed in UInt32(1)...10 {
            for drum in DrumVerbs.Drum.allCases {
                let (moved, crashLight) = Self.answer(drum, seed: seed, lever: 0)
                #expect(moved.isEmpty && crashLight == 1, "seed \(seed), \(drum)")
            }
        }
    }

    /// A kick on every beat for 10 s, whatever its verb: each lasting verb rises from 0 over
    /// frames, and the hue and the orbs' pull move under the director's fastest step.
    @Test func everyLastingVerbEases() {
        for seed in UInt32(1)...12 {
            var verbs = DrumVerbs()
            var last = Self.hit(nil)
            var levels: (Float, Float, Float) = (0, 0, 0)
            for frame in 0..<600 {
                let kicked = frame % 30 == 0
                verbs.hear(
                    kicked ? Self.hits(.kick) : DrumVerbs.Hits(), seed: seed, lever: 1, dt: Self.dt)
                verbs.step(crash: 0, kickShare: 1, snareShare: 1, beat: Self.beat, dt: Self.dt)
                var direction = Self.hit(nil)
                verbs.apply(to: &direction)
                let now = (verbs.bloom.level, verbs.throwing.level, verbs.hue.level)
                for (a, b) in [(levels.0, now.0), (levels.1, now.1), (levels.2, now.2)] {
                    #expect(abs(b - a) < 0.3, "seed \(seed) frame \(frame)")
                }
                let hueStep = abs(direction.baseHue - last.baseHue)
                #expect(min(hueStep, 1 - hueStep) <= Director.fastestSpans * Self.dt)
                #expect(
                    abs(direction.orbAttraction - last.orbAttraction)
                        <= Director.fastestSpans * 5 * Self.dt)
                (last, levels) = (direction, now)
            }
        }
    }

    /// Through the director on the hard pattern, Drum Verbs 1 changes what the director gives
    /// against 0: the verbs are wired.
    @Test func theLeverReachesTheDirector() {
        func run(_ lever: Double) -> [Direction] {
            var base = TuningValues()
            base[.drumVerbs] = lever
            return DirectorTests.run(
                seconds: 20, base: base, director: Director(seed: 5), source: DirectorTests.hard
            ).map(\.direction)
        }
        let (on, off) = (run(1), run(0))
        #expect(zip(on, off).contains { $0 != $1 })
    }
}
