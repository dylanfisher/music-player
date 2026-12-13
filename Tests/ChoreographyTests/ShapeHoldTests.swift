import Analysis
import TestSupport
import Testing

@testable import Choreography

/// 99u's Time on shape: the director holds a shape long enough for its showing to count.
@Suite(.largeStack) struct ShapeHoldTests {
    static let fps = 60.0

    /// One showing of a shape: how long it held before something broke it, and the beat then.
    struct Showing {
        var formation: Formation
        var held: Float
        var beatSeconds: Float
    }

    /// The showings of the shape library's shapes, or with `every` of every look, over
    /// `seconds` of `source` with the director seeded `seed`: each from its look's start until
    /// a burst, a comet, a camera cut, a macro-event or takeover past half weight, or the next
    /// look. The last, still open, is left out.
    static func showings(
        seconds: Double, seed: UInt32, map: SongMap? = nil, every: Bool = false,
        source: (Double) -> LiveFeatures
    ) -> [Showing] {
        var director = Director(seed: seed)
        let base = TuningValues()
        var shaping = AudioShaping()
        var showings: [Showing] = []
        var open: Showing?
        var lastSinceLook = Float.infinity
        var lastFormation = director.looks.look.formation
        for index in 0..<Int(seconds * fps) {
            if let map, index == 0 { director.useMap(map) }
            let features = shaping.features(
                live: source(Double(index) / fps), mode: .live,
                smoothingSeconds: base[.audioSmoothing], dt: 1 / fps)
            let direction = director.step(
                features: features, occupancy: nil, dt: Float(1 / fps), base: base,
                position: map == nil ? nil : Double(index) / fps)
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
            let shown = every || formation.shapeKind != .none
            // A showing that starts broken holds nothing.
            if started, shown, broke {
                showings.append(
                    Showing(
                        formation: formation, held: 0, beatSeconds: director.clock.beatSeconds))
                continue
            }
            if started, shown {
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

    /// So does every look's showing, an older formation's as well as a shape's: on hard
    /// techno camera cuts had broken them, and on ambient music with a map of sections 3 s
    /// apart, under the 8 beats a showing needs, the next section's look.
    @Test(arguments: [false, true])
    func everyLookShowsLongEnoughToCount(_ calm: Bool) {
        let parts = stride(from: 0.0, to: 200, by: 3).enumerated().map {
            SongPlanTests.Part(
                start: $0.element, kind: $0.offset % 2 == 0 ? .main : .breakdown, intensity: 0.3)
        }
        let map = SongPlanTests.map(duration: 200, parts, calm: 0.9)
        var all: [Showing] = []
        for seed in UInt32(1)...4 {
            all += Self.showings(
                seconds: 200, seed: seed, map: calm ? map : nil, every: true,
                source: calm ? DirectorTests.ambient : DirectorTests.hard)
        }
        #expect(all.contains { $0.formation.shapeKind == .none }, "no older formation was shown")
        for showing in all {
            #expect(
                showing.held >= 8 * showing.beatSeconds,
                "\(showing.formation) held \(showing.held) s, \(showing.beatSeconds) s a beat")
        }
    }

    /// With a map of hard sections, each opening phrase a planned comet's place, the comet
    /// gives way to a gentle event while a shape that started there holds.
    @Test func aSectionsCometWaitsForAShapeToCount() {
        let parts = stride(from: 0.0, to: 300, by: 28).enumerated().map {
            SongPlanTests.Part(
                start: $0.element, kind: $0.offset % 2 == 0 ? .main : .build, intensity: 0.9)
        }
        let map = SongPlanTests.map(duration: 300, parts)
        var all: [Showing] = []
        for seed in UInt32(1)...4 {
            all += Self.showings(seconds: 300, seed: seed, map: map, source: DirectorTests.hard)
        }
        #expect(!all.isEmpty, "no shape was shown")
        for showing in all {
            #expect(
                showing.held >= 8 * showing.beatSeconds,
                "\(showing.formation) held \(showing.held) s, \(showing.beatSeconds) s a beat")
        }
    }

    /// The changes of look over 120 s of hard music, with a map of hard sections and without,
    /// on two seeds, with the panel's formation fixed to `formation`, that came while a
    /// macro-event or a field takeover held the picture (`Director.takenOver`).
    static func changesUnderCover(_ formation: Formation) -> Int {
        let parts = stride(from: 0.0, to: 300, by: 28).enumerated().map {
            SongPlanTests.Part(
                start: $0.element, kind: $0.offset % 2 == 0 ? .main : .build, intensity: 0.9)
        }
        let map = SongPlanTests.map(duration: 300, parts)
        var base = TuningValues()
        base[.formation] = Double(Formation.allCases.firstIndex(of: formation)!)
        var changes = 0
        for mapped in [false, true] {
            for seed in UInt32(1)...2 {
                var director = Director(seed: seed)
                if mapped { director.useMap(map) }
                var shaping = AudioShaping()
                var covered = false
                var lastSinceLook = Float.infinity
                for index in 0..<Int(120 * fps) {
                    let time = Double(index) / fps
                    let features = shaping.features(
                        live: DirectorTests.hard(time), mode: .live,
                        smoothingSeconds: base[.audioSmoothing], dt: 1 / fps)
                    _ = director.step(
                        features: features, occupancy: nil, dt: Float(1 / fps), base: base,
                        position: mapped ? time : nil)
                    if director.sinceLook < lastSinceLook && covered { changes += 1 }
                    (lastSinceLook, covered) = (director.sinceLook, director.takenOver)
                }
            }
        }
        return changes
    }

    /// No look starts while a macro-event or a field takeover holds the picture, which would
    /// break its showing as it starts: a shape's, or an older formation's.
    @Test func noLookStartsUnderATakeover() {
        #expect(Self.changesUnderCover(.torus) == 0)
        #expect(Self.changesUnderCover(.ribbons) == 0)
    }
}
