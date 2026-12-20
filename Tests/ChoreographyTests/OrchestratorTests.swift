import Foundation
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography

/// Every parameter orchestrated in a table (ADR 0267): starts at the panel's value, stays within
/// its slider range without jumping over 10-minute calm and hard tracks, morphs over minutes,
/// diverges between calm and hard music, and flows through `FlockEvents`.
@Suite(.largeStack) struct OrchestratorTests {
    static let fps = 60.0
    /// The panel's values with every orchestrated lever up: a lever whose default is 0 gives
    /// the director nothing to move (ADR 0330).
    static let panel: TuningValues = {
        var base = TuningValues()
        base[.edgeSwing] = 0.8
        base[.coilFamily] = 0.8
        base[.cameraPunch] = 0.04
        base[.formVariety] = 0.5
        base[.densityDrag] = 0.5
        return base
    }()

    @Test func tenMinuteCalmAndHardRunsMoveAllOrchestratedValuesSmoothly() {
        func run(hard: Bool) -> [Direction] {
            var director = Director(seed: hard ? 7 : 3)
            let base = Self.panel
            var shaping = AudioShaping()
            let dt = Float(1 / Self.fps)
            var out: [Direction] = []
            out.reserveCapacity(600)
            // Step 10 minutes (600 s) at 60 fps, recording 1-second samples and checking every step.
            // The specs' tunes and spans, and each frame's values, are read once; the last
            // frame's values are the next one's `previous`.
            let specs = ParameterOrchestrator.specs
            let tunes = specs.map(\.tune)
            let ranges = tunes.map(\.range)
            let spans = ranges.map { Float($0.upperBound - $0.lowerBound) }
            var previous: [Float]?
            for frame in 0..<Int(600 * Self.fps) {
                let time = Double(frame) / Self.fps
                let live = hard ? DirectorTests.hard(time) : DirectorTests.ambient(time)
                let features = shaping.features(
                    live: live, mode: .live, smoothingSeconds: 0, dt: Double(dt))
                let direction = director.step(
                    features: features, occupancy: 0.4, dt: dt, base: base)
                let values = tunes.map { direction.value(of: $0)! }
                if let prev = previous {
                    for index in specs.indices {
                        let a = prev[index]
                        let b = values[index]
                        let span = spans[index]
                        #expect(
                            abs(b - a) <= 0.5 * span * dt,
                            "\(tunes[index].rawValue) jumped \(abs(b - a) / (span * dt)) spans/s")
                        #expect(
                            Double(b) >= ranges[index].lowerBound
                                && Double(b) <= ranges[index].upperBound,
                            "\(tunes[index].rawValue) out of range: \(b)")
                    }
                }
                previous = values
                if frame % 60 == 0 { out.append(direction) }
            }
            return out
        }

        let calm = run(hard: false)
        let hard = run(hard: true)
        let base = Self.panel
        // Both runs start right from the panel's values and move every orchestrated parameter.
        for spec in ParameterOrchestrator.specs {
            let span = Float(spec.tune.range.upperBound - spec.tune.range.lowerBound)
            let start = base.float(spec.tune)
            #expect(abs(calm[0].value(of: spec.tune)! - start) < 0.02 * span)
            #expect(abs(hard[0].value(of: spec.tune)! - start) < 0.02 * span)
            let calmVals = calm.map { $0.value(of: spec.tune)! }
            let hardVals = hard.map { $0.value(of: spec.tune)! }
            #expect(
                calmVals.max()! - calmVals.min()! > 0.02 * span,
                "calm held \(spec.tune.rawValue) still")
            #expect(
                hardVals.max()! - hardVals.min()! > 0.02 * span,
                "hard held \(spec.tune.rawValue) still")
        }
        // Hard music reaches higher peak burst/shock levels than calm music over 10 minutes.
        let calmMaxBurst = calm.map(\.orchestrated.burstKick).max()!
        let hardMaxBurst = hard.map(\.orchestrated.burstKick).max()!
        let calmMaxShock = calm.map(\.orchestrated.shockKick).max()!
        let hardMaxShock = hard.map(\.orchestrated.shockKick).max()!
        #expect(hardMaxBurst > calmMaxBurst, "burst \(hardMaxBurst) vs \(calmMaxBurst)")
        #expect(hardMaxShock > calmMaxShock, "shock \(hardMaxShock) vs \(calmMaxShock)")
    }

    /// The color values the panel adds (ADR 0258) are the director's to move: more heat and
    /// overlap turned to color in hard music, more depth hue and trail cooling in calm.
    /// Steps an orchestrator over `seconds` of music of `calm` and `hardness`, no section and
    /// moderate drive, at Drift Depth `depth`, in steps of `dt`, and gives each value's least and most over its panel
    /// value, from `settled` seconds in.
    static func factors(
        calm: Float, hardness: Float, seconds: Float = 900, settled: Float = 0,
        dt: Float = 1 / 30, depth: Float = 1
    ) -> [Tune: (Float, Float)] {
        var orchestrator = ParameterOrchestrator(seed: 5)
        let base = TuningValues()
        var low: [Tune: Float] = [:]
        var high: [Tune: Float] = [:]
        for index in 0..<Int(seconds / dt) {
            let values = orchestrator.step(
                base: base,
                moment: ParameterOrchestrator.Moment(
                    dt: dt, driftRate: 1, fade: 1, depth: depth, calm: calm, hardness: hardness,
                    drive: 0.5, isBreakdown: false, build: 0, sectionKind: nil))
            guard Float(index) * dt >= settled else { continue }
            for spec in ParameterOrchestrator.specs where base.float(spec.tune) > 0 {
                let factor = values[spec.tune] / base.float(spec.tune)
                low[spec.tune] = min(low[spec.tune] ?? factor, factor)
                high[spec.tune] = max(high[spec.tune] ?? factor, factor)
            }
        }
        return Dictionary(uniqueKeysWithValues: low.map { ($0.key, ($0.value, high[$0.key]!)) })
    }

    /// Music neither calm nor hard still wanders each value past the morph's ±8%, and
    /// calm and hard music together never push a value past either's range.
    @Test func mediumMusicWandersAndCharacterWeightsNeverInflate() {
        let base = TuningValues()
        for (tune, (low, high)) in Self.factors(calm: 0, hardness: 0) {
            let spec = ParameterOrchestrator.specs.first { $0.tune == tune }!
            let room = Float(tune.range.upperBound) / base.float(tune)
            // A spec's span shift adds to the factor; the range's top can cut it short.
            guard spec.spanShift == 0, room > 1.25 else { continue }
            // The morph alone moved it 0.16; the neutral range adds most of its width.
            let neutral = spec.neutralFactor.upperBound - spec.neutralFactor.lowerBound
            #expect(
                high - low > 0.16 + 0.5 * neutral, "\(tune.rawValue) wandered \(low)...\(high)")
        }
        for (tune, (_, high)) in Self.factors(calm: 1, hardness: 1) {
            let spec = ParameterOrchestrator.specs.first { $0.tune == tune }!
            guard spec.spanShift == 0 else { continue }
            let most = max(spec.calmFactor.upperBound, spec.hardFactor.upperBound) + 0.08
            #expect(high <= most + 1e-3, "\(tune.rawValue) reached \(high) against \(most)")
        }
    }

    @Test func theColorValuesAreOrchestrated() throws {
        let moved: [Tune] = [.heatColor, .trailCooling, .depthHue, .densityRamp]
        let direction = Direction(base: TuningValues())
        #expect(moved.allSatisfy { direction.value(of: $0) != nil })
        func spec(_ tune: Tune) throws -> ParameterOrchestrator.Spec {
            try #require(ParameterOrchestrator.specs.first { $0.tune == tune })
        }
        #expect(try spec(.heatColor).hardFactor.upperBound > spec(.heatColor).calmFactor.upperBound)
        #expect(try spec(.depthHue).calmFactor.upperBound > spec(.depthHue).hardFactor.upperBound)
    }

    @Test func zeroedPanelValuesStayZeroAndTrackChangesCrossfadeSmoothly() {
        var base = TuningValues()
        base[.alignment] = 0
        base[.chainLightning] = 0
        base[.minorShocks] = 0
        var director = Director(seed: 1)
        var shaping = AudioShaping()
        let dt = Float(1 / Self.fps)
        var last: Direction?
        for frame in 0..<Int(40 * Self.fps) {
            if frame == Int(20 * Self.fps) {
                director.startTrack(
                    VisualizedTrack(title: "Next", artist: nil, genre: nil), seed: 9)
            }
            let live = DirectorTests.hard(Double(frame) / Self.fps)
            let features = shaping.features(
                live: live, mode: .live, smoothingSeconds: 0, dt: Double(dt))
            let current = director.step(features: features, occupancy: 0.4, dt: dt, base: base)
            #expect(current.value(of: .alignment) == 0)
            #expect(current.value(of: .chainLightning) == 0)
            #expect(current.value(of: .minorShocks) == 0)
            if let prev = last {
                let delta = abs(current.orchestrated.burstKick - prev.orchestrated.burstKick)
                #expect(delta < 0.05, "burstKick snapped across track change: \(delta)")
            }
            last = current
        }
    }

    @Test func flockEventsReadsDirectedEventValues() {
        let base = TuningValues()
        var direction = Direction(base: base)
        direction.orchestrated.burstKick = Float(Tune.burstKick.range.upperBound)
        direction.orchestrated.cometKick = Float(Tune.cometKick.range.lowerBound)
        var events = FlockEvents()
        events.advance(dt: 1 / 60, tuning: DirectedTuning(base: base, direction: direction))
        events.startBurst(size: 1)
        let burstShapes = events.shapes
        #expect(burstShapes.shocks[0].shape.x > 0)

        var plainEvents = FlockEvents()
        plainEvents.advance(dt: 1 / 60, tuning: base)
        plainEvents.startBurst(size: 1)
        #expect(burstShapes.shocks[0].shape.x > plainEvents.shapes.shocks[0].shape.x * 4)
    }

    /// The director lengthens the strands on calm music and shortens them on hard music
    /// (`StrandLength`): every factor calm music gives is over every one hard music gives.
    @Test func strandsRunLongerOnCalmMusic() {
        let calm = Self.factors(calm: 1, hardness: 0, seconds: 300, settled: 60)[.strandLength]!
        let hard = Self.factors(calm: 0, hardness: 1, seconds: 300, settled: 60)[.strandLength]!
        #expect(calm.0 > hard.1, "calm \(calm), hard \(hard)")
    }

    /// The director opens the rings in a build and closes them in a drop (`RingSpread`): on
    /// the same music the build's least is over the drop's most.
    @Test func ringsOpenInABuildAndCloseInADrop() {
        func range(_ kind: SongSection.Kind) -> (Float, Float) {
            var orchestrator = ParameterOrchestrator(seed: 5)
            let base = TuningValues()
            var (low, high) = (Float.infinity, -Float.infinity)
            for index in 0..<Int(120 * 30) {
                let values = orchestrator.step(
                    base: base,
                    moment: ParameterOrchestrator.Moment(
                        dt: 1 / 30, driftRate: 1, fade: 1, depth: 1, calm: 0, hardness: 0,
                        drive: 0.5, isBreakdown: false, build: 0, sectionKind: kind))
                guard index >= 30 * 30 else { continue }
                low = min(low, values[.ringSpread])
                high = max(high, values[.ringSpread])
            }
            return (low, high)
        }
        let (build, drop) = (range(.build), range(.drop))
        #expect(build.0 > drop.1, "build \(build), drop \(drop)")
    }

    /// The director keeps the rings closed on calm music (`RingSpread`): after a minute of calm
    /// the spread is under 1% of its range. Fails if calm music opens the rings, which leaves
    /// fewer lit cells in a frame the ambience holds lit.
    @Test func ringsStayClosedOnCalmMusic() {
        var orchestrator = ParameterOrchestrator(seed: 5)
        var spread = Float.infinity
        for _ in 0..<Int(90 * 30) {
            spread =
                orchestrator.step(
                    base: TuningValues(),
                    moment: ParameterOrchestrator.Moment(
                        dt: 1 / 30, driftRate: 1, fade: 1, depth: 1, calm: 1, hardness: 0,
                        drive: 0.2, isBreakdown: false, build: 0, sectionKind: nil))[.ringSpread]
        }
        #expect(spread < 0.01, "\(spread)")
    }

    /// The kick's levers (ADR 0459) reach toward their range's top in a hard, sparse drop and
    /// stay at or under the panel's value on calm music: the throw and the lone kick to the
    /// top, the hardness and the thump as far as the sphere's clump bound lets the defaults
    /// stand (`SphereGiveTests`; the amended ADR, the owner's to raise). Fails if the director
    /// holds a kick lever under that share on hard music, or lifts it over the panel's value
    /// on calm music.
    @Test func theKicksLeversReachTheirTopsOnHardMusicOnly() {
        let tunes: [Tune] = [.kickThrow, .loneKick, .kickHardness, .thump]
        func most(calm: Float, hardness: Float, kind: SongSection.Kind?) -> [Tune: Float] {
            var orchestrator = ParameterOrchestrator(seed: 5)
            var most: [Tune: Float] = [:]
            for index in 0..<Int(150 * 30) {
                let values = orchestrator.step(
                    base: TuningValues(),
                    moment: ParameterOrchestrator.Moment(
                        dt: 1 / 30, driftRate: 1, fade: 1, depth: 1, calm: calm,
                        hardness: hardness, drive: 0.2, isBreakdown: false, build: 0,
                        sectionKind: kind))
                guard index >= 30 * 30 else { continue }
                for tune in tunes { most[tune] = max(most[tune] ?? 0, values[tune]) }
            }
            return most
        }
        let hard = most(calm: 0, hardness: 1, kind: .drop)
        let calm = most(calm: 1, hardness: 0, kind: nil)
        let reach: [Tune: Float] = [
            .kickThrow: 0.95, .loneKick: 0.95, .kickHardness: 0.85, .thump: 0.65,
        ]
        for tune in tunes {
            let top = Float(tune.range.upperBound)
            #expect(hard[tune]! >= reach[tune]! * top, "\(tune.rawValue) hard \(hard[tune]!)")
            #expect(
                calm[tune]! <= Float(tune.defaultValue), "\(tune.rawValue) calm \(calm[tune]!)")
        }
    }
}
