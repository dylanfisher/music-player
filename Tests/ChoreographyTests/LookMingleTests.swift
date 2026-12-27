import Foundation
import TestSupport
import Testing
import simd

@testable import Analysis
@testable import Choreography

/// Mingling two looks in one flock (ADR 0281): which changes of look mingle, what a running
/// mingle holds off, N's change, and each side's forces against the blend. On the hand-built
/// maps of `DirectorPhraseTests`, whose sure bars phrase every 8 bars from bar 2.
@Suite(.largeStack) struct LookMingleTests {
    static let beat = SongPlanTests.beat
    /// The second phrase's downbeat, bar 11.
    static let downbeat = 40 * beat

    /// A change of look as a director played it: when, why, and the mingle it started, if
    /// any, with the seconds it eases over.
    struct Change {
        var seconds: Double
        var reason: LookDirector.Reason
        var mingle: LookMingle.State?
        var ease: Float
        var formation: Formation
        /// The mingle's values as the step that made the change began.
        var values: LookMingle.Values? = nil
    }

    /// A map of `duration` seconds of `parts` on sure bars, with the character `calm` and a
    /// hardness of the rest.
    static func map(
        duration: Double = 40,
        _ parts: [SongPlanTests.Part] = [SongPlanTests.Part(start: 0, kind: .main, intensity: 0.9)],
        calm: Float
    ) -> SongMap {
        DirectorPhraseTests.map(duration: duration, parts, calm: calm) {
            DirectorPhraseTests.deep(
                grid: $0.beats!, phraseFirstBar: 2, downbeat: 0.9, sections: $0.sections)
        }
    }

    /// A panel of the defaults with the mingle's length at `bars`, and the scene director's
    /// own changes, without the evolving style's relay (ADR 0454), which mingles a boundary,
    /// nor the longer or held mingles (ADR 0495) or those the music leads (ADR 0639), so a
    /// mingle runs Mingle Length's bars; and with a new form at every section (ADR 0645).
    static func base(bars: Double = 8) -> TuningValues {
        var base = TuningValues()
        base[.mingleBars] = bars
        base[.evolvingStyle] = 0
        base[.mingleLength] = 0
        base[.mingleHold] = 0
        base[.formSpread] = 0
        base[.scenePressures] = 0
        // No collision or snap answers the drop (ADR 0566).
        (base[.collision], base[.snap], base[.flyby]) = (0, 0, 0)
        return base
    }

    /// The changes `director` makes playing on from `from` to `to` with `base` and the
    /// features `heard`, `each` run before every step.
    static func play(
        _ director: inout Director, from: Double, to: Double, base: TuningValues,
        each: (inout Director) -> Void = { _ in },
        heard: (Double) -> LiveFeatures = DirectorTests.hard
    ) -> [Change] {
        var changes: [Change] = []
        var count = director.looks.changes
        for index in 1...Int((to - from) * 20) {
            let time = from + Double(index) / 20
            each(&director)
            let values = director.mingleValues(base)
            _ = director.step(
                features: heard(time), occupancy: nil, dt: 0.05, base: base, position: time)
            if director.looks.changes != count {
                changes.append(
                    Change(
                        seconds: time, reason: director.looks.lastReason,
                        mingle: director.mingleState, ease: director.looks.seconds,
                        formation: director.looks.look.formation, values: values))
            }
            count = director.looks.changes
        }
        return changes
    }

    /// A phrase's change of look within a long section, its look long past its hold, mingles
    /// over the director's length on a neutral track, and on a hard one, whose every other
    /// phrase mingles, this one; with the panel's length at 0 it is a plain change over the
    /// section's ease.
    @Test(arguments: [(Float(0.5), 8.0, true), (0.1, 8, true), (0.5, 0, false)])
    func aPhraseChangeMinglesOnNeutralMusic(calm: Float, bars: Double, mingles: Bool) throws {
        let base = Self.base(bars: bars)
        var director = DirectorPhraseTests.director(Self.map(calm: calm), at: 6)
        director.sinceLook = 200
        let changes = Self.play(&director, from: 6, to: Self.downbeat + 0.5, base: base)
        let change = try #require(changes.first, "no change")
        #expect(abs(change.seconds - Self.downbeat) <= 2 / 20, "\(changes)")
        #expect((change.mingle != nil) == mingles, "\(change)")
        if mingles {
            let bars = try #require(change.values?.bars)
            #expect(
                change.mingle.map { abs($0.length - bars * Float(4 * Self.beat)) < 0.01 } == true,
                "\(change)")
        } else {
            // Quick, but over a beat at the least: never mingled over no time.
            #expect(change.ease >= Float(Self.beat) - 0.01, "\(change)")
        }
    }

    /// The older columns and rings hold a slot of the mix and draw nothing: in a mingle with a
    /// shape, the shape's pull keeps its ratio of 1, where with a formation of no kind (the
    /// lattice) it rises as the other side's share grows, and a renderer's mix has the shape
    /// alone. Fails with their kind `.none`.
    @Test(arguments: [Formation.columns, .rings])
    func theOlderColumnsAndRingsHoldASlot(_ formation: Formation) {
        func shape(_ formation: Formation) -> LookShape {
            LookShape.of(DirectorTests.look(formation))
        }
        func ratio(to other: Formation) -> Float {
            LookMingle.between(
                shape(.torusKnot), shape(other), share: 0.5, loud: 0, turns: 0,
                values: .panel(Self.base())
            ).from.shapes
        }
        #expect(ratio(to: formation) == 1 && ratio(to: .lattice) > 1.5)
        let mixed = shape(.torusKnot).mixed(with: shape(formation), 0.5).shapes
        for fields in [true, false] {
            let shown = mixed.shown(fields: fields)
            #expect(shown.first.kind == .torusKnot && shown.second.weight == 0)
            #expect(shape(formation).shapes.shown(fields: fields) == ShapeMix())
        }
    }

    /// Between two shapes, the new look's shape code is the one its slot is drawn with, with
    /// the variant the director drew, so the shader finds the slot and gives each particle its
    /// side's shape instead of the wipe.
    @Test func aMinglesNewShapeIsTheDrawnOne() throws {
        let base = Self.base()
        var matched = 0
        for seed: UInt32 in 1...6 {
            var director = DirectorPhraseTests.director(Self.map(calm: 0.5), seed: seed, at: 6)
            director.changeLook(.hand, over: 0.5, base: base, among: [.torusKnot, .helix, .mobius])
            _ = Self.play(&director, from: 6, to: 8, base: base)
            director.changeLook(
                .hand, over: 10, base: base, among: [.sphere, .galaxy, .torus], mingle: true)
            let kind = director.looks.look.formation.shapeKind
            var direction = Direction(base: base)
            for index in 1...40 {
                let time = 8 + Double(index) / 20
                direction = director.step(
                    features: DirectorTests.hard(time), occupancy: nil, dt: 0.05, base: base,
                    position: time)
            }
            let shapes = direction.look.shape.shapes
            let entries: [ShapeMix.Entry] = [shapes.first, shapes.second]
            let drawn = entries.first { $0.kind == kind && $0.weight > 0 }
            let shape = try #require(drawn, "\(shapes)")
            #expect(direction.mingle.toShape == shape.code, "\(shapes), \(direction.mingle)")
            if shape.variant != 0 { matched += 1 }
        }
        // The default variant alone would pass by luck.
        #expect(matched > 0)
    }

    /// A calm track's drift mingles over the director's length, in place of the panel's
    /// crossfade, as `DirectorPhraseTests`' drift on unsure bars comes at once. Fails with the
    /// drift over the crossfade (`Director.drift` giving
    /// `base.float(.ambientFade)`).
    @Test func aCalmDriftMinglesOverTheDirectorsLength() throws {
        let map = DirectorPhraseTests.map(
            duration: 20, [SongPlanTests.Part(start: 0, kind: .main, intensity: 0.3)], calm: 0.95
        ) {
            DirectorPhraseTests.deep(
                grid: $0.beats!, phraseFirstBar: 2, downbeat: 0.1, sections: $0.sections)
        }
        let from = 30 * Self.beat
        var director = DirectorPhraseTests.director(map, at: from - 3)
        _ = Self.play(&director, from: from - 3, to: from, base: Self.base())
        director.looks.step(dt: 60)
        let beat = director.clock.beatSeconds
        let length = director.mingleValues(Self.base()).bars * 4 * beat
        director.sinceLook = length + Director.driftMargin + 1
        let changes = Self.play(&director, from: from, to: from + 0.2, base: Self.base())
        let drift = try #require(changes.first { $0.reason == .drift }, "\(changes)")
        let bars = try #require(drift.values?.bars)
        #expect(drift.mingle.map { abs($0.length - 4 * bars * beat) < 1e-3 } == true, "\(drift)")
        #expect(abs(length - TuningValues().float(.ambientFade)) > 1, "\(length)")
    }

    /// A running mingle holds off the next phrase's change of look, though the look is long
    /// past its hold: a 16-bar mingle runs through the phrase 8 bars on.
    @Test func aMingleHoldsOffTheNextPhrasesChange() throws {
        var director = DirectorPhraseTests.director(Self.map(calm: 0.5), at: 6)
        let changes = Self.play(
            &director, from: 6, to: Self.downbeat + 32 * Self.beat + 1, base: Self.base(bars: 16)
        ) { $0.sinceLook = 200 }
        #expect(changes.count == 1, "\(changes)")
        #expect(changes.first?.mingle != nil, "\(changes)")
    }

    /// On a neutral track a section's start with Long Blend at 0 (ADR 0553), a drop's burst and
    /// a takeover's end change the look quickly: none of them mingles.
    @Test func aBoundaryChangesQuicklyOnNeutralMusic() throws {
        var director = DirectorPhraseTests.director(Self.sectioned(), at: 6)
        var quick = Self.base()
        quick[.lookBlend] = 0
        let section = Self.play(&director, from: 6, to: 14, base: quick)
        #expect(section.contains { $0.reason == .section }, "\(section)")
        #expect(section.allSatisfy { $0.mingle == nil }, "\(section)")

        director = DirectorPhraseTests.director(Self.dropped(), at: 8)
        let drop = Self.play(&director, from: 8, to: 12, base: Self.base())
        #expect(drop.contains { $0.reason == .burst }, "\(drop)")
        #expect(drop.allSatisfy { $0.mingle == nil }, "\(drop)")

        // A takeover a burst started ends on the phrase's downbeat 16 beats or more on.
        director = DirectorPhraseTests.director(Self.map(calm: 0.5), at: 8)
        director.changeLook(.burst, over: 1, base: Self.base(), takeover: true)
        #expect(director.looks.look.formation == .takeover)
        let takeover = Self.play(&director, from: 8, to: Self.downbeat + 0.5, base: Self.base())
        #expect(takeover.contains { $0.reason == .gather }, "\(takeover)")
        #expect(takeover.allSatisfy { $0.mingle == nil }, "\(takeover)")
    }

    /// N is the one-beat change on a hard track; on a neutral one, where the director mingles
    /// every phrase's change, it mingles over the director's length.
    @Test(arguments: [(Float(0.5), true), (0.1, false)])
    func nIsTheOneBeatChangeUnlessTheDirectorWouldMingle(calm: Float, mingles: Bool) {
        var director = DirectorPhraseTests.director(Self.map(calm: calm), at: 6)
        // The character eases to the map's.
        _ = Self.play(&director, from: 6, to: 10, base: Self.base())
        director.nextLook(base: Self.base())
        let beat = director.clock.beatSeconds
        if mingles {
            let bars = director.mingleValues(Self.base()).bars
            #expect(director.mingleState.map { abs($0.length - 4 * bars * beat) < 1e-3 } == true)
        } else {
            #expect(director.mingleState == nil)
            #expect(abs(director.looks.seconds - beat) < 1e-4, "\(director.looks.seconds)")
        }
        #expect(director.looks.lastReason == .hand)
    }

    /// A mingle's length is the panel's when it starts: the panel's length cut to 2 bars
    /// partway through neither ends nor shortens it.
    @Test func theLengthIsReadOnceAsTheMingleStarts() throws {
        var director = DirectorPhraseTests.director(Self.map(calm: 0.5), at: 6)
        director.nextLook(base: Self.base(bars: 8))
        let length = try #require(director.mingleState?.length)
        // 4 bars on, twice the new length.
        let changes = Self.play(
            &director, from: 6, to: 6 + 16 * Self.beat, base: Self.base(bars: 2))
        #expect(changes.isEmpty, "\(changes)")
        let state = try #require(director.mingleState, "the mingle ended early")
        #expect(state.length == length)
        #expect(abs(state.elapsed - Float(16 * Self.beat)) < 0.06, "\(state)")
    }

    /// What arrives partway through a mingle.
    enum Arrival: CaseIterable {
        case section, burst, takeover, track, noLength
    }

    /// A section's start, a drop's burst, a takeover, a new track and the panel's length cut
    /// to 0, each arriving partway through a mingle, end it at once with their own quick
    /// change.
    @Test(arguments: Arrival.allCases)
    func aBoundaryEndsAMingleAtOnce(_ arrival: Arrival) throws {
        var base = Self.base()
        // With Long Blend up, a section's own change mingles in over the one that runs (ADR 0553).
        if arrival == .section { base[.lookBlend] = 0 }
        let (map, at): (SongMap, Double) =
            switch arrival {
            case .section: (Self.sectioned(), 6)
            case .burst: (Self.dropped(), 8)
            default: (Self.map(calm: 0.5), 6)
            }
        var director = DirectorPhraseTests.director(map, at: at)
        director.nextLook(base: base)
        let length = try #require(director.mingleState?.length)
        var changes: [Change] = []
        switch arrival {
        case .section:
            changes = Self.play(&director, from: at, to: 14, base: base)
        case .burst:
            changes = Self.play(&director, from: at, to: 12, base: base)
        case .takeover:
            _ = Self.play(&director, from: at, to: at + 1, base: base)
            director.changeLook(.burst, over: 1, base: base, takeover: true)
            #expect(director.mingleState == nil)
            changes = [
                Change(seconds: at + 1, reason: .burst, mingle: nil, ease: 1, formation: .takeover)
            ]
        case .track:
            _ = Self.play(&director, from: at, to: at + 1, base: base)
            director.startTrack(nil, seed: 2)
            changes = Self.play(&director, from: at + 1, to: at + 1.1, base: base)
        case .noLength:
            _ = Self.play(&director, from: at, to: at + 1, base: base)
            _ = Self.play(&director, from: at + 1, to: at + 1.1, base: Self.base(bars: 0))
            #expect(director.mingleState == nil, "the mingle runs on")
            let beat = director.clock.beatSeconds
            _ = Self.play(
                &director, from: at + 1.1, to: at + 1.2 + Double(beat), base: Self.base(bars: 0))
            #expect(director.looks.progress == 1, "\(director.looks.progress)")
            return
        }
        let reason: LookDirector.Reason =
            switch arrival {
            case .section: .section
            case .track: .track
            default: .burst
            }
        let change = try #require(changes.first { $0.reason == reason }, "\(changes)")
        #expect(change.mingle == nil, "\(change)")
        #expect(change.ease < length / 2, "\(change)")
    }

    /// The hand-built map with a section starting at bar 7, on a neutral track.
    static func sectioned() -> SongMap {
        let letter = 24 * Self.beat
        var map = Self.map(
            duration: 20,
            [
                SongPlanTests.Part(start: 0, kind: .main, intensity: 0.9),
                SongPlanTests.Part(start: 12, kind: .main, intensity: 0.8),
            ], calm: 0.5)
        map.sections[0].endSeconds = letter
        map.sections[1].startSeconds = letter
        map.deep?.sections = map.sections
        return map
    }

    /// `DirectorDropTests`' drop out of a breakdown, on a neutral track.
    static func dropped() -> SongMap {
        var map = DirectorDropTests.map(before: .breakdown)
        map.character.calm = 0.5
        map.character.hardness = 0.5
        return map
    }

    /// A mingle's length in seconds holds when the clock unlocks partway through and its beat
    /// changes: it ends when it was due, not by the new beat.
    @Test func aMinglesSecondsHoldThroughAChangeOfBeat() throws {
        // No map: the clock locks on what it hears, and unlocks when the music stops.
        var director = Director()
        director.startTrack(nil, seed: 1)
        _ = Self.play(&director, from: 0, to: 6, base: Self.base())
        #expect(director.clock.isLocked)
        let beat = director.clock.beatSeconds
        director.nextLook(base: Self.base())
        let length = try #require(director.mingleState?.length)
        _ = Self.play(&director, from: 6, to: 8, base: Self.base(), heard: { _ in .untapped })
        #expect(abs(director.clock.beatSeconds - beat) > 0.02, "the beat held")
        let state = try #require(director.mingleState, "the mingle ended early")
        #expect(state.length == length && abs(state.elapsed - 2) < 0.06, "\(state)")
        let end = 6 + Double(length)
        _ = Self.play(
            &director, from: 8, to: end - 0.1, base: Self.base(), heard: { _ in .untapped })
        #expect(director.mingleState != nil, "the mingle ended early")
        _ = Self.play(
            &director, from: end - 0.1, to: end + 0.1, base: Self.base(), heard: { _ in .untapped })
        #expect(director.mingleState == nil, "the mingle ran late")
    }

    /// A mingle holds phrases' changes off for its length only: a 4-bar mingle from one
    /// phrase's downbeat is over by the next, which changes the look again.
    @Test func phrasesChangeAgainOnceAMingleEnds() throws {
        var director = DirectorPhraseTests.director(Self.map(duration: 60, calm: 0.5), at: 6)
        let next = Self.downbeat + 32 * Self.beat
        let changes = Self.play(&director, from: 6, to: next + 0.5, base: Self.base(bars: 4)) {
            $0.sinceLook = 200
        }
        #expect(changes.count == 2, "\(changes)")
        #expect(changes.allSatisfy { $0.mingle != nil }, "\(changes)")
        #expect(changes.last.map { abs($0.seconds - next) <= 2 / 20 } == true, "\(changes)")
    }

    /// The new look's shape is the slot whose kind and variant are the ones drawn for it, not
    /// the old look's variant of the same kind still showing beside it; with neither showing
    /// it has none.
    @Test func aMinglesShapeMatchesItsVariant() {
        var mix = ShapeMix()
        mix.first = ShapeMix.Entry(kind: .sphere, variant: 2, weight: 0.6)
        mix.second = ShapeMix.Entry(kind: .sphere, variant: 4, weight: 0.4)
        var mingle = LookMingle.none
        mingle.toShape = ShapeMix.Entry(kind: .sphere, variant: 0, weight: 1).code
        var drawn = mingle
        drawn.drawn(mix, variant: 4)
        #expect(drawn.toShape == mix.second.code)
        drawn = mingle
        drawn.drawn(mix, variant: 3)
        #expect(drawn.toShape == -1)
    }

    /// The share of the flock on the new side is the mean of the shader's `mingleSide` over
    /// even phases, and with each side's forces as ratios, the flock's mean force is the
    /// blend's: pace, spin, flow and attraction, a loud part's too, the formations' pulls and
    /// the shapes' weight. The shares are where no ratio reaches `LookMingle.mostRatio`, which
    /// near a mingle's ends caps the pull of a look that has few particles left.
    @Test func theSidesForcesAverageToTheBlend() {
        let edge: Float = 0.12
        func look(_ formation: Formation) -> LookShape {
            var look = Look.start
            look.formation = formation
            return .of(look)
        }
        let cases: [(Formation, Formation, [Float])] = [
            (.vortex, .shells, [0.25, 0.5, 0.75]), (.torus, .sphere, [0.25, 0.5, 0.75]),
            (.torus, .field, [0.5]), (.rings, .columns, [0.5]), (.lattice, .vortex, [0.5]),
        ]
        for (from, to, shares) in cases {
            for share in shares {
                // The shader's side, a triangle wave of an even phase under the share, eased.
                let count = 20_000
                var sum: Float = 0
                for index in 0..<count {
                    let phase = (Float(index) + 0.5) / Float(count)
                    let wave = 1 - abs(2 * phase - 1)
                    let x = min(max((share * (1 + 2 * edge) - wave) / (2 * edge), 0), 1)
                    sum += x * x * (3 - 2 * x)
                }
                let side = LookMingle.newSide(share, edge: edge)
                #expect(abs(side - sum / Float(count)) < 1e-3, "share \(share): \(side)")
                for loud: Float in [0, 0.3] {
                    let mingle = LookMingle.between(
                        look(from), look(to), share: share, loud: loud, turns: 0,
                        values: LookMingle.Values(bars: 8, sideBars: 2, loosest: 0, edge: edge))
                    let forces = mingle.from.forces * (1 - side) + mingle.to.forces * side
                    let form = mingle.from.form * (1 - side) + mingle.to.form * side
                    let shapes = mingle.from.shapes * (1 - side) + mingle.to.shapes * side
                    let near = { (x: Float) in abs(x - 1) < 1e-3 }
                    #expect(
                        (0..<4).allSatisfy { near(forces[$0]) && near(form[$0]) } && near(shapes),
                        "\(from) to \(to) at \(share), loud \(loud): \(mingle)")
                }
            }
        }
    }

    // MARK: The director sets the values

    /// The mingle's four values each sit in their character's range, as factors of the
    /// panel's value, whatever the Drift Depth: calm music's length 16 to 32 bars at the
    /// panel's 8 and its side change 4 to 8 bars, neutral music's about the panel's, hard
    /// music's length 1 to 4 bars and its side change half a bar to 2 (a particle changes side
    /// twice in it: on the beat to on the bar), with little loosening and quick switches. The
    /// depth scales only the wander about the character's centre, the morph's 0.08 included:
    /// at 0 each sits at its centre, at 1 it wanders over most of its range. Another row at
    /// depth 0 stays at the panel's value, as before. Fails with any of the four rows out of
    /// `ParameterOrchestrator.specs`, a row's calm and hard ranges swapped, or the depth
    /// scaling the character's offset again (`centre + moved * depth` to `1 + (centre - 1 +
    /// moved) * depth`).
    @Test(arguments: [Float(0), 0.6, 1])
    func theValuesRangesFollowTheCharacter(depth: Float) {
        func factors(calm: Float, hardness: Float) -> [Tune: (Float, Float)] {
            OrchestratorTests.factors(
                calm: calm, hardness: hardness, seconds: depth == 0 ? 80 : 400, settled: 60,
                dt: 0.25, depth: depth)
        }
        let (calm, neutral, hard) = (
            factors(calm: 1, hardness: 0), factors(calm: 0, hardness: 0),
            factors(calm: 0, hardness: 1)
        )
        // Each character's centre and the half of its range, the morph's 0.08 included, and
        // the row's floor.
        let neutralRange: (Float, Float) = (1.025, 0.255)
        let expected: [(Tune, (Float, Float), (Float, Float), Float)] = [
            (.mingleBars, (3, 1.08), (0.3125, 0.2675), 0.1),
            (.mingleChurn, (3, 1.08), (0.625, 0.455), 0.25),
            (.mingleLoose, (0.85, 0.43), (0.125, 0.205), 0),
            (.mingleEdge, (2, 0.58), (0.5, 0.28), 0.2),
        ]
        for (tune, calmRange, hardRange, floor) in expected {
            for (name, factors, (centre, half)) in [
                ("calm", calm, calmRange), ("neutral", neutral, neutralRange),
                ("hard", hard, hardRange),
            ] {
                guard let (low, high) = factors[tune] else {
                    Issue.record("\(tune.rawValue) isn't orchestrated")
                    continue
                }
                // Within the depth's share of the range, the floor and the slider's top
                // cutting it short, and over most of it.
                let top = Float(tune.range.upperBound) / Self.base().float(tune)
                let least = max(centre - depth * half, floor)
                let most = min(centre + depth * half, top)
                #expect(
                    low >= least - 1e-2 && high <= most + 1e-2
                        && high - low >= 0.4 * (most - least - 0.16 * depth),
                    "\(tune.rawValue), \(name), depth \(depth): \(low)...\(high) in \(least)...\(most)"
                )
            }
        }
        if depth == 0, let (low, high) = neutral[.cohesion] {
            #expect(abs(low - 1) < 1e-3 && abs(high - 1) < 1e-3, "\(low)...\(high)")
        }
    }

    /// The side change quickens through a build and the length stretches in a breakdown: the
    /// same orchestrator stepped with each and with neither has every sample's side change
    /// shorter in a build and its length longer in a breakdown. Fails with the side change's
    /// `buildLift` or the length's `breakLift` at 0.
    @Test func aBuildQuickensTheSidesAndABreakdownStretchesTheLength() {
        func run(build: Float, breakdown: Bool) -> [ParameterOrchestrator.Values] {
            var orchestrator = ParameterOrchestrator(seed: 5)
            var samples: [ParameterOrchestrator.Values] = []
            for index in 0..<Int(120 * 4) {
                let values = orchestrator.step(
                    base: Self.base(),
                    moment: ParameterOrchestrator.Moment(
                        dt: 0.25, driftRate: 1, fade: 1, depth: 1, calm: 0, hardness: 0,
                        drive: 0.5, isBreakdown: breakdown, build: build, sectionKind: nil))
                if index >= 30 * 4, index % 4 == 0 { samples.append(values) }
            }
            return samples
        }
        let plain = run(build: 0, breakdown: false)
        let built = run(build: 1, breakdown: false)
        let broken = run(build: 0, breakdown: true)
        for (index, values) in plain.enumerated() {
            #expect(
                built[index].mingleChurn < 0.8 * values.mingleChurn,
                "a build's side change \(built[index].mingleChurn) against \(values.mingleChurn)")
            #expect(
                broken[index].mingleBars > 1.3 * values.mingleBars,
                "a breakdown's length \(broken[index].mingleBars) against \(values.mingleBars)")
        }
    }

    /// Which changes mingle by the track's character: every phrase's change on a calm and a
    /// neutral track, every other one on a hard track, and none with the panel's length at 0.
    /// Fails with calm tracks left out (`character.traits.calm <= LookDirector.calmLooks`
    /// added to `mingleSeconds`' guard), or hard ones mingling none (`hardPhrase.index % 2
    /// == 1` to `false`) or all (to `true`).
    @Test(arguments: [(Float(0.95), true, true), (0.5, true, true), (0.1, false, true)])
    func whichChangesMingleFollowsTheCharacter(calm: Float, even: Bool, odd: Bool) {
        var director = DirectorPhraseTests.director(Self.map(calm: calm), at: 6)
        // The character eases to the map's.
        _ = Self.play(&director, from: 6, to: 10, base: Self.base())
        let traits = director.character.traits
        let hardCut = TrackCharacter.smooth(traits.hardness, LookDirector.hardCuts)
        let beat = director.clock.beatSeconds
        for (phrases, mingles) in [(2, even), (3, odd)] {
            let seconds = director.mingleSeconds(
                hardCut: hardCut, beat: beat, base: Self.base(), hardPhrase: (phrases, 100))
            #expect((seconds != nil) == mingles, "calm \(calm), phrase \(phrases), \(traits)")
            #expect(
                director.mingleSeconds(hardCut: hardCut, beat: beat, base: Self.base(bars: 0))
                    == nil)
        }
    }

    /// A hard track's mingles take the place of some of its phrase cuts and add none: with
    /// the same seed and map it changes look no more often with the mingle than without, and
    /// of its phrases' changes some mingle and some stay quick. Fails with every hard change
    /// mingling (`hardPhrase.index % 2 == 1` to `true`), which leaves no quick cut.
    @Test func aHardTracksMinglesAddNoChanges() {
        func changes(bars: Double) -> [Change] {
            // Each phrase's downbeat finds its look long past its hold, so each may change it.
            var director = DirectorPhraseTests.director(Self.map(duration: 80, calm: 0.1), at: 6)
            return Self.play(&director, from: 6, to: 76, base: Self.base(bars: bars)) {
                $0.sinceLook = 200
            }
        }
        let plain = changes(bars: 0)
        let mingled = changes(bars: 8)
        #expect(mingled.count <= plain.count, "\(mingled.count) against \(plain.count)")
        let phrases = mingled.filter { $0.reason == .cut || $0.reason == .share }
        #expect(phrases.contains { $0.mingle != nil }, "\(mingled)")
        #expect(phrases.contains { $0.mingle == nil }, "\(mingled)")
    }

    /// A mingle's length is read once, as it starts, while its side change, loosening and
    /// switch time are the orchestrator's at each frame: with the panel moved partway
    /// through, the orchestrated values ease to the new centres, the frame's mingle carries
    /// them in the same step, and the length holds. Fails with the panel's values in place of
    /// the orchestrator's (`mingleValues` giving `.panel(base)`).
    @Test func theLengthIsReadOnceAndTheOthersMoveLive() throws {
        var director = DirectorPhraseTests.director(Self.map(duration: 60, calm: 0.5), at: 6)
        // Long enough for the orchestrated values to wander off the panel's.
        _ = Self.play(&director, from: 6, to: 36, base: Self.base())
        director.nextLook(base: Self.base())
        let length = try #require(director.mingleState?.length)
        let before = director.mingleValues(Self.base())
        var base = Self.base(bars: 2)
        (base[.mingleChurn], base[.mingleLoose], base[.mingleEdge]) = (8, 0.9, 0.4)
        var first: ParameterOrchestrator.Values?
        var direction = Direction(base: base)
        for index in 1...80 {
            let time = 36 + Double(index) / 20
            let turns = director.looks.mingleTurns
            direction = director.step(
                features: DirectorTests.hard(time), occupancy: nil, dt: 0.05, base: base,
                position: time)
            let now = direction.orchestrated
            first = first ?? now
            let state = try #require(director.mingleState, "the mingle ended early")
            #expect(state.length == length)
            let mingle = direction.mingle
            let share = mingle.share
            #expect(mingle.edge == now.mingleEdge, "\(mingle.edge) against \(now.mingleEdge)")
            #expect(abs(mingle.looseness - now.mingleLoose * 4 * share * (1 - share)) < 1e-5)
            let turned = 0.05 / (now.mingleChurn * 4 * director.clock.beatSeconds)
            let step = (director.looks.mingleTurns - turns + 1).truncatingRemainder(dividingBy: 1)
            #expect(abs(step - turned) < 1e-5, "\(step) against \(turned)")
        }
        // The panel's new centres moved the orchestrated values at once, the length too,
        // which the running mingle doesn't read; the values aren't the panel's own.
        let start = try #require(first)
        #expect(
            abs(start.mingleBars - (before.bars - 6)) < 0.5
                && abs(start.mingleChurn - (before.sideBars + 6)) < 0.5,
            "\(before) to \(start)")
        #expect(abs(direction.orchestrated.mingleEdge - 0.4) > 1e-3, "\(direction.orchestrated)")
    }

    // MARK: Fixes after review

    /// Whether a hard track's phrase mingles is a matter of its place on the map's grid: the
    /// same phrase's change mingles or cuts alike played through from the start and after a
    /// seek to just before it. Fails with the phrases counted as played (`phraseIndex`
    /// giving `idlePhrases`, which counts from each director's start). The camera's stay
    /// after a run of cuts (ADR 0428), which holds the look on what was played, is kept out.
    @Test func aHardPhraseMinglesAlikeAfterASeek() throws {
        let map = Self.map(duration: 80, calm: 0.1)
        func change(from: Double) throws -> Change {
            var director = DirectorPhraseTests.director(map, at: from)
            let changes = Self.play(&director, from: from, to: 62, base: Self.base()) {
                $0.sinceLook = 200
                $0.cuts.stay = CameraStay()
            }
            return try #require(changes.last { $0.seconds > 54 }, "\(changes)")
        }
        // The fourth phrase's downbeat, bar 27, at 58.4 s; the second starts at bar 11.
        let through = try change(from: 6)
        let sought = try change(from: 56)
        #expect(abs(through.seconds - sought.seconds) < 0.1, "\(through), \(sought)")
        #expect((through.mingle != nil) == (sought.mingle != nil), "\(through), \(sought)")
    }

    /// A hard mingle never outlasts its phrase: with the panel's length at 32 bars, a hard
    /// track's length reaches past its 8-bar phrase, and each phrase's downbeat still changes
    /// the look, as many times as with no mingle. Fails without the phrase's cap
    /// (`min(seconds, hardPhrase.seconds - beat)` to `seconds`).
    @Test func aHardMingleLeavesTheNextCut() {
        func changes(bars: Double) -> [Change] {
            var director = DirectorPhraseTests.director(Self.map(duration: 80, calm: 0.1), at: 6)
            return Self.play(&director, from: 6, to: 76, base: Self.base(bars: bars)) {
                $0.sinceLook = 200
            }
        }
        let plain = changes(bars: 0)
        let long = changes(bars: 32)
        #expect(long.contains { $0.mingle != nil }, "\(long)")
        #expect(long.count == plain.count, "\(long.count) against \(plain.count)")
    }

    /// A mingle into the cells look or a free look ends with a phrase to spare before the
    /// band's cap on its stretch, 45 and 60 s, while one into a shape keeps its length: a
    /// calm 70 BPM track's 32-bar mingle, 110 s, into the cells look leaves the cells within
    /// 45 s. Fails without the cap on its length (`shortenMingle` not called).
    @Test(arguments: [
        ([Formation.cells], Float(45)), ([Formation.field, .ribbons, .vortex], Float(60)),
        ([Formation.sphere, .torus, .galaxy], Float(0)),
    ])
    func aMingleIntoACappedLookEndsByTheCap(arrivals: [Formation], cap: Float) throws {
        var director = DirectorPhraseTests.director(Self.map(duration: 200, calm: 0.95), at: 6)
        _ = Self.play(&director, from: 6, to: 8, base: Self.base())
        director.changeLook(.hand, over: 110, base: Self.base(), among: arrivals, mingle: true)
        let arrival = director.looks.look.formation
        #expect(arrivals.contains(arrival))
        let length = try #require(director.mingleState?.length)
        if cap == 0 {
            #expect(length == 110)
            return
        }
        #expect(length < cap, "\(length)")
        var held: Float = 0
        for index in 1...Int(80 * 20) {
            let time = 8 + Double(index) / 20
            _ = director.step(
                features: DirectorTests.hard(time), occupancy: nil, dt: 0.05, base: Self.base(),
                position: time)
            guard director.looks.look.formation == arrival else { break }
            held += 0.05
        }
        #expect(held <= cap + 0.1, "\(arrival) held \(held) s")
    }

    /// The backstop: a mingle into the cells look that would outlast its cap, as one started
    /// before the cap on its length, ends when the cap falls due, and the band's change
    /// follows, on these sure bars at the next phrase's downbeat (8 bars, 13.9 s), as the
    /// band waits for one. Fails without it (`looks.unmingle` at the cap dropped from
    /// `onBeat`).
    @Test func aCapEndsARunningMingle() {
        var director = DirectorPhraseTests.director(Self.map(duration: 200, calm: 0.5), at: 6)
        _ = Self.play(&director, from: 6, to: 8, base: Self.base())
        var random = SeededRandom(seed: 1)
        director.looks.change(
            .hand, traits: director.character.traits, fixed: nil, over: 110, among: [.cells],
            mingle: true, random: &random)
        var held: Float = 0
        for index in 1...Int(80 * 20) {
            let time = 8 + Double(index) / 20
            _ = director.step(
                features: DirectorTests.hard(time), occupancy: nil, dt: 0.05, base: Self.base(),
                position: time)
            guard director.looks.look.formation == .cells else { break }
            held += 0.05
        }
        #expect(held <= FreeTime.cellsLongest + Float(32 * Self.beat), "cells held \(held) s")
    }

    /// A mingle out of a look past its cap runs on, whatever step it starts on (ADR 0553): on a
    /// beat the band still counts the look it leaves, and the new look came in at once.
    @Test func aCapsOwnMingleOutRunsOn() {
        var director = DirectorPhraseTests.director(Self.map(duration: 200, calm: 0.5), at: 6)
        _ = Self.play(&director, from: 6, to: 8, base: Self.base())
        var random = SeededRandom(seed: 1)
        func change(_ director: inout Director, to formation: Formation, over seconds: Float) {
            director.looks.change(
                .hand, traits: director.character.traits, fixed: nil, over: seconds,
                among: [formation], mingle: true, random: &random)
        }
        change(&director, to: .cells, over: 20)
        var tried = 0
        for index in 1...Int(70 * 20) {
            let time = 8 + Double(index) / 20
            func step(_ director: inout Director) {
                _ = director.step(
                    features: DirectorTests.hard(time), occupancy: nil, dt: 0.05,
                    base: Self.base(), position: time)
            }
            if director.looks.band.atCap(within: 0), director.looks.look.formation == .cells {
                var leaving = director
                change(&leaving, to: .rings, over: 20)
                step(&leaving)
                #expect(leaving.looks.mingle != nil, "at \(time)")
                tried += 1
            }
            // Held as a new look is, so no phrase changes it before its cap.
            director.sinceLook = 0
            step(&director)
        }
        #expect(tried > 20, "\(tried)")
    }

    /// A running mingle carries its patches (ADR 0495): Mingle in Patches' weight, a scale
    /// drawn for the change, and a drift that moves slowly; at the lever's 0 none, which
    /// prints as a mingle did before them.
    @Test func aMingleCarriesItsPatches() throws {
        for lever in [1.0, 0] {
            var base = Self.base()
            base[.minglePatches] = lever
            var director = DirectorPhraseTests.director(Self.map(calm: 0.5), at: 6)
            director.nextLook(base: base)
            var patches: [LookMingle.Patch] = []
            for index in 1...40 {
                let time = 6 + Double(index) / 20
                let direction = director.step(
                    features: DirectorTests.hard(time), occupancy: nil, dt: 0.05, base: base,
                    position: time)
                if direction.mingle.isActive { patches.append(direction.mingle.patch) }
            }
            let (first, last) = (try #require(patches.first), try #require(patches.last))
            if lever == 0 {
                #expect(patches.allSatisfy { $0 == LookMingle.Patch() })
                #expect(first.description == "no patches")
                continue
            }
            #expect(patches.allSatisfy { $0.weight == 1 && $0.scale == first.scale })
            #expect(LookMingle.Patch.scales.contains(first.scale), "\(first)")
            let moved = simd_length(last.drift - first.drift)
            #expect(moved > 0 && moved <= LookMingle.Patch.driftSpeed * 2.01, "\(moved)")
        }
    }
}
