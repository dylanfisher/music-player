import Analysis
import Testing

@testable import Choreography

/// 99u's Time on shape: the director holds a shape long enough for its showing to count.
@Suite struct ShapeHoldTests {
    static let fps = 60.0

    /// One showing of a shape: how long it held before something broke it, and the beat then.
    struct Showing {
        var formation: Formation
        var held: Float
        var beatSeconds: Float
    }

    /// The showings of the shape library's shapes over `seconds` of `source` with the director seeded `seed`: each
    /// from its look's start until a burst, a comet, a camera cut, a macro-event or takeover
    /// past half weight, or the next look. The last, still open, is left out.
    static func showings(
        seconds: Double, seed: UInt32, source: (Double) -> LiveFeatures
    ) -> [Showing] {
        var director = Director(seed: seed)
        let base = TuningValues()
        var shaping = AudioShaping()
        var showings: [Showing] = []
        var open: Showing?
        var lastSinceLook = Float.infinity
        var lastFormation = director.looks.look.formation
        for index in 0..<Int(seconds * fps) {
            let features = shaping.features(
                live: source(Double(index) / fps), mode: .live,
                smoothingSeconds: base[.audioSmoothing], dt: 1 / fps)
            let direction = director.step(
                features: features, occupancy: nil, dt: Float(1 / fps), base: base)
            let formation = director.looks.look.formation
            let started = director.sinceLook < lastSinceLook || formation != lastFormation
            (lastSinceLook, lastFormation) = (director.sinceLook, formation)
            let broke =
                direction.burst > 0 || direction.comet > 0 || direction.camera.cut
                || direction.macro.weight > 0.5 || direction.field.weight > 0.5
            if var showing = open, started || broke {
                showing.beatSeconds = director.clock.beatSeconds
                showings.append(showing)
                open = nil
            }
            // A showing that starts broken holds nothing.
            if started, formation.shapeKind != .none, broke {
                showings.append(
                    Showing(
                        formation: formation, held: 0, beatSeconds: director.clock.beatSeconds))
                continue
            }
            if started, formation.shapeKind != .none {
                open = Showing(formation: formation, held: 0, beatSeconds: 0)
            }
            open?.held += Float(1 / fps)
        }
        return showings
    }

    /// On hard techno and on ambient music, over four seeds, every showing of a shape holds
    /// the 8 beats it needs to count before anything breaks it.
    @Test(arguments: [false, true])
    func eachShapeShowsLongEnoughToCount(_ calm: Bool) {
        var all: [Showing] = []
        for seed in UInt32(1)...4 {
            all += Self.showings(
                seconds: 200, seed: seed,
                source: calm ? DirectorTests.ambient : DirectorTests.hard)
        }
        #expect(!all.isEmpty, "no shape was shown")
        for showing in all {
            #expect(
                showing.held >= 8 * showing.beatSeconds,
                "\(showing.formation) held \(showing.held) s, \(showing.beatSeconds) s a beat")
        }
    }
}
