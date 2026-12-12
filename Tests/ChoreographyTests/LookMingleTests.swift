import Foundation
import Testing
import simd

@testable import Analysis
@testable import Choreography

/// Mingling two looks in one flock (ADR 0281): which changes of look mingle, what a running
/// mingle holds off, N's change, and each side's forces against the blend. On the hand-built
/// maps of `DirectorPhraseTests`, whose sure bars phrase every 8 bars from bar 2.
@Suite struct LookMingleTests {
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

    /// A panel of the defaults with the mingle's length at `bars`.
    static func base(bars: Double = 8) -> TuningValues {
        var base = TuningValues()
        base[.mingleBars] = bars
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
            _ = director.step(
                features: heard(time), occupancy: nil, dt: 0.05, base: base, position: time)
            if director.looks.changes != count {
                changes.append(
                    Change(
                        seconds: time, reason: director.looks.lastReason,
                        mingle: director.mingleState, ease: director.looks.seconds,
                        formation: director.looks.look.formation))
            }
            count = director.looks.changes
        }
        return changes
    }

    /// A phrase's change of look within a long section, its look long past its hold, mingles
    /// over the panel's 8 bars on a neutral track; on a hard one it is a quick cut, and with
    /// the panel's length at 0 a plain change over the section's ease.
    @Test(arguments: [(Float(0.5), 8.0, true), (0.1, 8, false), (0.5, 0, false)])
    func aPhraseChangeMinglesOnNeutralMusic(calm: Float, bars: Double, mingles: Bool) throws {
        let base = Self.base(bars: bars)
        var director = DirectorPhraseTests.director(Self.map(calm: calm), at: 6)
        director.sinceLook = 200
        let changes = Self.play(&director, from: 6, to: Self.downbeat + 0.5, base: base)
        let change = try #require(changes.first, "no change")
        #expect(abs(change.seconds - Self.downbeat) <= 2 / 20, "\(changes)")
        #expect((change.mingle != nil) == mingles, "\(change)")
        if mingles {
            #expect(change.mingle.map { abs($0.length - Float(32 * Self.beat)) < 0.01 } == true)
        } else {
            // Quick, but over a beat at the least: never mingled over no time.
            #expect(change.ease >= Float(Self.beat) - 0.01, "\(change)")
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

    /// A calm track's drift mingles over the panel's crossfade, as `DirectorPhraseTests`' drift
    /// on unsure bars comes at once.
    @Test func aCalmDriftMinglesOverItsCrossfade() throws {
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
        let fade = TuningValues().float(.ambientFade)
        director.sinceLook = fade + Director.driftMargin + 1
        let changes = Self.play(&director, from: from, to: from + 0.2, base: Self.base())
        let drift = try #require(changes.first { $0.reason == .drift }, "\(changes)")
        #expect(drift.mingle.map { abs($0.length - fade) < 1e-3 } == true, "\(drift)")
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

    /// On a neutral track a section's start, a drop's burst and a takeover's end change the
    /// look quickly: none of them mingles.
    @Test func aBoundaryChangesQuicklyOnNeutralMusic() throws {
        var director = DirectorPhraseTests.director(Self.sectioned(), at: 6)
        let section = Self.play(&director, from: 6, to: 14, base: Self.base())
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

    /// N is the one-beat change on a hard track; on a neutral one, where the director would
    /// mingle a phrase's change, it mingles over the panel's 8 bars.
    @Test(arguments: [(Float(0.5), true), (0.1, false)])
    func nIsTheOneBeatChangeUnlessTheDirectorWouldMingle(calm: Float, mingles: Bool) {
        var director = DirectorPhraseTests.director(Self.map(calm: calm), at: 6)
        // The character eases to the map's.
        _ = Self.play(&director, from: 6, to: 10, base: Self.base())
        director.nextLook(base: Self.base())
        let beat = director.clock.beatSeconds
        if mingles {
            #expect(director.mingleState.map { abs($0.length - 32 * beat) < 1e-3 } == true)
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
        let base = Self.base()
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
}
