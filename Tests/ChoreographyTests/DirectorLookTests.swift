import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// The director's looks (ADR 0248): what it picks for the character, when it changes them, and
/// the panel's fixed axes.
extension DirectorTests {
    /// The looks over a run of `source`, in order, each once per change.
    static func looks(
        _ seconds: Double, _ source: (Double) -> LiveFeatures, director: Director = Director()
    ) -> [Look] {
        var director = director
        var shaping = AudioShaping()
        var looks: [Look] = []
        for index in 0..<Int(seconds * fps) {
            let time = Double(index) / fps
            let features = shaping.features(
                live: source(time), mode: .live, smoothingSeconds: 0.3, dt: 1 / fps)
            _ = director.step(
                features: features, occupancy: nil, dt: Float(1 / fps), base: TuningValues())
            if looks.last != director.looks.look { looks.append(director.looks.look) }
        }
        return looks
    }

    /// Ambient music with no tags never gets a hard look on any of twenty seeds, from its
    /// first, picked before the character is measured, on. A takeover it gets gathers
    /// slowly, over the calm's ease, not in two beats on a downbeat.
    @Test(arguments: 0..<20 as Range<UInt32>)
    func ambientPicksNoHardLook(seed: UInt32) {
        var director = Director()
        director.startTrack(nil, seed: seed)
        var shaping = AudioShaping()
        var looks: [Look] = []
        var gathers: [Float] = []
        for index in 0..<Int(900 * Self.fps) {
            let time = Double(index) / Self.fps
            let features = shaping.features(
                live: Self.ambient(time), mode: .live, smoothingSeconds: 0.3, dt: 1 / Self.fps)
            _ = director.step(
                features: features, occupancy: nil, dt: Float(1 / Self.fps), base: TuningValues())
            let look = director.looks.look
            if looks.last != look {
                if looks.last?.formation == .takeover && look.formation != .takeover {
                    gathers.append(director.looks.seconds / director.clock.beatSeconds)
                }
                looks.append(look)
            }
        }
        #expect(looks.count >= 5, "\(looks)")
        for look in looks {
            #expect(!Formation.hard.contains(look.formation), "\(look.description)")
            #expect(!Palette.hard.contains(look.palette), "\(look.description)")
        }
        #expect(gathers.allSatisfy { $0 >= Float(Director.barBeats) }, "\(gathers)")
    }

    /// A takeover on ambient music, forced once the character is measured, ends gathering
    /// over at least a bar, the calm's slow ease.
    @Test func anAmbientTakeoverGathersSlowly() throws {
        var director = Director()
        director.startTrack(nil, seed: 1)
        var shaping = AudioShaping()
        var gather: Float?
        for index in 0..<Int(300 * Self.fps) {
            let time = Double(index) / Self.fps
            let features = shaping.features(
                live: Self.ambient(time), mode: .live, smoothingSeconds: 0.3, dt: 1 / Self.fps)
            _ = director.step(
                features: features, occupancy: nil, dt: Float(1 / Self.fps), base: TuningValues())
            if index == Int(60 * Self.fps) {
                let changed = director.changeLook(
                    .burst, over: 1, base: TuningValues(), takeover: true)
                #expect(changed)
                #expect(director.looks.look.formation == .takeover)
            } else if index > Int(60 * Self.fps), director.looks.look.formation != .takeover {
                gather = director.looks.seconds / director.clock.beatSeconds
                break
            }
        }
        let beats = try #require(gather, "the takeover never ended")
        #expect(beats >= Float(Director.barBeats), "\(beats) beats")
    }

    /// A track tagged techno opens on what its tags say from the first look: on some of
    /// twenty seeds, a hard formation, which an untagged track waits to be measured for.
    @Test func aHardTaggedTrackMayOpenHard() {
        var opened: [Formation] = []
        for seed in 0..<20 as Range<UInt32> {
            var director = Director()
            director.startTrack(
                VisualizedTrack(title: "Kick", artist: nil, genre: "Techno"), seed: seed)
            var shaping = AudioShaping()
            for index in 0..<10 {
                let features = shaping.features(
                    live: Self.hard(Double(index) / Self.fps), mode: .live,
                    smoothingSeconds: 0.3, dt: 1 / Self.fps)
                _ = director.step(
                    features: features, occupancy: nil, dt: Float(1 / Self.fps),
                    base: TuningValues())
            }
            opened.append(director.looks.look.formation)
        }
        #expect(opened.contains { Formation.hard.contains($0) }, "\(opened)")
    }

    /// Hard techno cuts on phrases and leans geometric.
    @Test func hardTechnoCutsOftenAndLeansGeometric() {
        let hard = Self.looks(300, Self.hard)
        let ambient = Self.looks(300, Self.ambient)
        #expect(hard.count > 2 * ambient.count, "\(hard.count) against \(ambient.count)")
        let geometric = hard.filter { LookShape.of($0).isGeometric }.count
        #expect(geometric * 3 >= hard.count, "\(hard.map(\.description))")
    }

    /// Hard music strobes the beat's light pulse harder than ambient, and its kick hits
    /// harder.
    @Test func hardMusicStrobesAndKicksHarder() {
        let hard = Self.run(seconds: 90, source: Self.hard).last!.direction
        let ambient = Self.run(seconds: 90, source: Self.ambient).last!.direction
        #expect(hard.look.strobe > 1 + 0.8 * Float(Tune.strobe.defaultValue), "\(hard.look.strobe)")
        #expect(ambient.look.strobe < 1.2, "\(ambient.look.strobe)")
    }

    /// A seed given with a new track starts the picks over from it: the same seed gives the
    /// same looks, another seed others.
    @Test func aTracksSeedDecidesItsLooks() {
        func looks(_ seed: UInt32) -> [Look] {
            var director = Director()
            director.startTrack(nil, seed: seed)
            return Self.looks(120, Self.hard, director: director)
        }
        #expect(looks(7) == looks(7))
        #expect(looks(7) != looks(8))
        let first = Director.seed(nil, at: Date(timeIntervalSince1970: 1))
        #expect(first != Director.seed(nil, at: Date(timeIntervalSince1970: 2)))
    }

    /// The older formations' measures (ADR 0282) are drawn with the showing's geometry from the
    /// track's seed: the same seed draws the same, another seed others, each in its range.
    @Test func aTracksSeedDrawsItsFormationsMeasures() {
        func measures(_ seed: UInt32) -> FormationMeasures {
            var looks = LookDirector()
            looks.reseed(seed)
            var random = SeededRandom(seed: 1)
            looks.change(
                .track, traits: GenreFamily.hardTechno.prior, fixed: nil, over: 1,
                random: &random)
            return looks.geometry.measures
        }
        #expect(measures(7) == measures(7))
        #expect(measures(7) != measures(8))
        let drawn = measures(7)
        #expect(FormationMeasures.splits.contains(drawn.split))
        #expect(FormationMeasures.unevens.contains(drawn.uneven))
        #expect(FormationMeasures.spins.contains(drawn.spin))
        #expect(drawn.seed > 0)
    }

    /// Every showing's structure (ADR 0291) holds lines, never the old haze, spread over its
    /// range: over 400 showings, all draw 0.6 or more, and from 35% to 65% past 0.8, with
    /// some under 0.65 and some past 0.95, each with a drag in its range.
    @Test func mostShowingsHoldTheirLines() {
        var random = SeededRandom(seed: 0x0291)
        let drawn = (0..<400).map { _ in FormationMeasures.drawn(&random) }
        let past = drawn.filter { $0.structure > 0.8 }.count
        #expect((140...260).contains(past), "\(past) of 400")
        #expect(drawn.contains { $0.structure < 0.65 })
        #expect(drawn.contains { $0.structure > 0.95 })
        #expect(drawn.allSatisfy { (0.6...1).contains($0.structure) })
        #expect(drawn.allSatisfy { FormationMeasures.drags.contains($0.drag) })
    }

    /// Every showing bends its lattice's lines (ADR 0388), spread over the bend's and the
    /// drift's ranges, and drawing them moves none of the structure's draws: the structure and
    /// the drag are the first two numbers of their own stream, as before the bend.
    @Test func everyShowingBendsItsLatticeLines() {
        var random = SeededRandom(seed: 0x0388)
        let drawn = (0..<400).map { _ in FormationMeasures.drawn(&random) }
        #expect(drawn.allSatisfy { FormationMeasures.bends.contains($0.bend) })
        #expect(drawn.allSatisfy { FormationMeasures.drifts.contains($0.drift) })
        #expect(drawn.contains { $0.bend < 0.32 } && drawn.contains { $0.bend > 0.48 })
        #expect(drawn.contains { $0.drift < 0.22 } && drawn.contains { $0.drift > 0.38 })
        for measures in drawn {
            var own = SeededRandom(
                seed: UInt32(measures.seed * 16_777_216) ^ FormationMeasures.structureSeed)
            let structures = FormationMeasures.structures
            let drags = FormationMeasures.drags
            #expect(
                measures.structure
                    == structures.lowerBound
                    + own.next() * (structures.upperBound - structures.lowerBound))
            #expect(
                measures.drag == drags.lowerBound + own.next()
                    * (drags.upperBound - drags.lowerBound))
        }
    }

    /// The bend reaches the shader as the showing's bend under the panel's lever and its
    /// drift (ADR 0388); at the lever's 0, or for the panel's formation, which drew none,
    /// nothing at all.
    @Test func theLatticeBendFollowsItsLever() {
        var random = SeededRandom(seed: 3)
        let drawn = FormationMeasures.drawn(&random)
        let eased = FormationMeasures.Eased()
        #expect(eased.bend(drawn, lever: 1) == SIMD4(drawn.bend, drawn.drift, 0, 0))
        #expect(eased.bend(drawn, lever: 0.5) == SIMD4(0.5 * drawn.bend, drawn.drift, 0, 0))
        #expect(eased.bend(drawn, lever: 0) == .zero)
        #expect(eased.bend(FormationMeasures(), lever: 1) == .zero)
    }

    /// A burst after a takeover's gather never takes over again at once, however much drops
    /// matter.
    @Test func aBurstNeverTakesOverTwiceRunning() {
        let traits = GenreFamily.dubstep.prior
        for seed in UInt32(0)..<50 {
            var looks = LookDirector()
            var random = SeededRandom(seed: seed)
            while looks.look.formation != .takeover {
                looks.change(.burst, traits: traits, fixed: nil, over: 1, random: &random)
            }
            looks.change(.gather, traits: traits, fixed: nil, over: 1, random: &random)
            looks.change(.burst, traits: traits, fixed: nil, over: 1, random: &random)
            #expect(looks.look.formation != .takeover, "seed \(seed)")
        }
    }

    /// A change for the free flock's share never picks a takeover, which belongs to a drop,
    /// however much drops matter.
    @Test func aChangeForTheShareNeverTakesOver() {
        let traits = GenreFamily.dubstep.prior
        var takeovers = 0
        for seed in UInt32(0)..<50 {
            var looks = LookDirector()
            var random = SeededRandom(seed: seed)
            for _ in 0..<20 {
                looks.change(.share, traits: traits, fixed: nil, over: 1, random: &random)
                if looks.look.formation == .takeover { takeovers += 1 }
            }
        }
        #expect(takeovers == 0, "\(takeovers) takeovers in 1,000 changes")
    }

    /// The looks and whether each mingled, over 40 changes of every kind that picks a
    /// formation or mingles, from `seed`, each eased partway so two shapes blend, with the
    /// steer kernels `ready` gives for the change's index compiled (ADR 0284).
    static func readyPicks(seed: UInt32, ready: (Int) -> Set<SteerKernel>?) -> [(Look, Bool)] {
        let reasons: [LookDirector.Reason] = [
            .section, .hand, .cut, .drift, .share, .burst, .gather,
        ]
        var looks = LookDirector()
        var random = SeededRandom(seed: seed)
        return (0..<40).map { index in
            looks.steerReady = ready(index)
            looks.change(
                reasons[index % reasons.count], traits: GenreFamily.techno.prior, fixed: nil,
                over: 1, mingle: index % 2 == 0, random: &random)
            looks.step(dt: 0.4)
            return (looks.look, looks.mingles)
        }
    }

    /// A formation whose steer kernels still compile is never picked, a change whose mingle
    /// twins still compile doesn't mingle, and once the shape of places' kernels are ready
    /// it is picked from the next changes, the field forms and the audio-reactive shapes,
    /// whose kernels still compile, still not. The tunnel is that shape: its places on the
    /// shapes' kernel, its walls under the treatment on the rebuilt forms' (ADR 0352, 0363),
    /// which readies the form that is a field alone too, the mirror's planes (ADR 0351). The
    /// older columns and rings need the plain one alone.
    @Test func theDirectorPicksOnlyWhatsCompiled() {
        let stageOne: Set = [SteerKernel(.plain)]
        let places = stageOne.union([
            SteerKernel(.plain, mingle: true), SteerKernel(.shapes),
            SteerKernel(.shapes, mingle: true),
        ]).union(Self.rebuiltKernels)
        var placed = 0
        for seed in UInt32(0)..<20 {
            let picks = Self.readyPicks(seed: seed) { $0 < 20 ? stageOne : places }
            // With the plain kernel alone the formation still changes, among the free looks.
            let early = Set(picks.prefix(20).map(\.0.formation))
            #expect(early.count > 2, "seed \(seed): \(early)")
            for (index, (look, mingled)) in picks.enumerated() {
                let kind = look.formation.shapeKind
                if index < 20 {
                    #expect(kind.asField == .none && !mingled, "seed \(seed), change \(index)")
                } else {
                    #expect(
                        !kind.hasPlaces
                            || !kind.organicField && kind.rawValue < ShapeKind.cymatics.rawValue,
                        "seed \(seed), change \(index): \(kind)")
                    if kind.asField != .none { placed += 1 }
                }
            }
        }
        #expect(placed > 20, "\(placed) shapes of places in 400 changes")
    }

    /// With the shapes' kernel failed, and its twin, the looks that never need it are still
    /// picked: the free looks and the audio-reactive shapes. The shapes of places and the
    /// field forms need it, the field forms with the organic treatment's prominence at 0, so
    /// they are not.
    @Test func aFailedShapesKernelLeavesTheLooksThatDontNeedIt() {
        let ready = SteerKernel.all.subtracting([
            SteerKernel(.shapes), SteerKernel(.shapes, mingle: true),
        ])
        var (free, music) = (Set<Formation>(), 0)
        for seed in UInt32(0)..<20 {
            for (look, _) in Self.readyPicks(seed: seed, ready: { _ in ready }) {
                let kind = look.formation.shapeKind.asField
                #expect(
                    kind == .none || kind.rawValue >= ShapeKind.cymatics.rawValue,
                    "seed \(seed): \(kind)")
                if kind == .none { free.insert(look.formation) } else { music += 1 }
            }
        }
        #expect(free.count > 4, "\(free)")
        #expect(music > 20, "\(music) audio-reactive shapes in 800 changes")
    }

    /// The kernels a tunnel look may need are those of what it shows: under the treatment its
    /// walls, alone on the rebuilt forms' kernel pinned to them (ADR 0352, 0363), with the
    /// mingle its twin too, as the mirror's planes need theirs (ADR 0351); a change between the
    /// tunnel and the mirror, both up at once, needs the rebuilt forms' kernel with every
    /// guide. Mutations:
    /// `needed` taking the raw kind; `kernel` pinning a mix to the first form. Cymatics, the
    /// nova and the sub-flocks need theirs the same way, and a mix of two of them the kernel of
    /// the field forms alone (ADR 0526); the fountain and the wave terrain, theirs (ADR 0530).
    @Test func aLoneTunnelOrMirrorNeedsItsPinnedKernel() {
        let lone: [(ShapeKind, ShapeKind, SteerKernel.Variant)] = [
            (.tunnel, .walls, .rebuilt), (.mirror, .mirror, .rebuilt),
            (.cymatics, .cymatics, .fieldOnly), (.nova, .nova, .fieldOnly),
            (.subFlocks, .subFlocks, .fieldOnly), (.fountain, .fountain, .music),
            (.waveTerrain, .waveTerrain, .music),
        ]
        for (kind, form, variant) in lone {
            let pinned = SteerKernel(variant, pinned: form)
            let alone = SteerKernel.needed([kind, .none], mingle: false)
            #expect(alone.contains(pinned) && !alone.contains(SteerKernel(variant)), "\(alone)")
            let twins = SteerKernel.needed([kind, .none], mingle: true)
            #expect(
                twins.isSuperset(of: [pinned, SteerKernel(variant, mingle: true, pinned: form)]))
        }
        #expect(SteerKernel.needed([.cymatics, .nova], mingle: false).contains(.init(.fieldOnly)))
        let mix = SteerKernel.needed([.tunnel, .mirror], mingle: true)
        #expect(
            mix.isSuperset(of: [SteerKernel(.rebuilt), SteerKernel(.rebuilt, mingle: true)]),
            "\(mix)")
    }

    /// Every rebuilt forms' kernel, with every guide or pinned to one, and their twins.
    static let rebuiltKernels = SteerKernel.all.filter { $0.variant == .rebuilt }

    /// With the rebuilt forms' kernels still compiling or failed, and their twins, no tunnel
    /// or mirror look is picked, whose treatment would draw its walls or planes on them; with
    /// every kernel ready both are.
    @Test func noTunnelOrMirrorWithoutTheRebuiltKernel() {
        let rebuilt = Self.rebuiltKernels
        var picked = 0
        for seed in UInt32(0)..<40 {
            let picks = Self.readyPicks(seed: seed) { _ in SteerKernel.all.subtracting(rebuilt) }
            for (look, _) in picks {
                #expect(![.tunnel, .mirror].contains(look.formation), "seed \(seed)")
            }
            picked +=
                Self.readyPicks(seed: seed) { _ in SteerKernel.all }
                .filter { [.tunnel, .mirror].contains($0.0.formation) }.count
        }
        #expect(picked > 0, "no tunnel or mirror with every kernel ready")
    }

    /// With every steer kernel ready the picks and the mingles are those of a director told
    /// nothing, as with no renderer.
    @Test func withEveryKernelReadyThePicksAreUnchanged() {
        for seed in UInt32(0)..<20 {
            let told = Self.readyPicks(seed: seed) { _ in SteerKernel.all }
            let untold = Self.readyPicks(seed: seed) { _ in nil }
            #expect(told.map(\.0) == untold.map(\.0), "seed \(seed)")
            #expect(told.map(\.1) == untold.map(\.1), "seed \(seed)")
        }
    }

    /// The palettes and share a look's frame shows.
    static func shownPalette(_ looks: LookDirector) -> (Palette, Palette, Float) {
        (looks.fromPalette, looks.look.palette, looks.paletteShare)
    }

    /// A change of look while the palette eases, by N twice or a panel's fixed palette, starts
    /// from the mix shown: the palette never snaps back.
    @Test(arguments: ["hand", "held"])
    func aChangeMidFadeKeepsThePaletteShown(_ how: String) {
        var looks = LookDirector()
        var random = SeededRandom(seed: 3)
        let traits = GenreFamily.techno.prior
        // N until the palette changes, then halfway through its ease.
        while looks.look.palette == .hues {
            looks.change(.hand, traits: traits, fixed: nil, over: 2, random: &random)
        }
        looks.step(dt: 1)
        let before = Self.shownPalette(looks)
        #expect(before.2 > 0.2 && before.2 < 0.8)
        let fixed = Look(
            formation: .director,
            palette: Palette.picks.first { $0 != before.0 && $0 != before.1 }!,
            law: .director, camera: .director, arrangement: .director, orbs: 0)
        if how == "hand" {
            looks.change(.hand, traits: traits, fixed: nil, over: 2, random: &random)
        } else {
            let changed = looks.hold(fixed, over: 2, random: &random)
            #expect(changed)
        }
        let after = Self.shownPalette(looks)
        #expect(after.0 == before.0 && after.1 == before.1 && after.2 == before.2)
        // The fade goes on to its end, and a held palette follows it.
        for _ in 0..<240 { looks.step(dt: 1.0 / 60) }
        if how == "held" {
            #expect(looks.look.palette == fixed.palette && looks.paletteShare == 1)
        } else {
            #expect(looks.paletteShare == 1)
        }
    }

    /// Calm music picks mono, black and white with saturated specks, more often than every
    /// tinted palette together, and still picks them now and then (99l).
    @Test func calmMusicLeansBlackAndWhite() {
        let calm = TrackCharacter.Traits(hardness: 0, pace: 0.2, drops: 0, calm: 1)
        let tinted: [Palette] = [.hues, .duotone, .ember, .heading]
        let weights = tinted.map { LookDirector.weight($0, calm) }
        #expect(LookDirector.weight(.mono, calm) > weights.reduce(0, +), "\(weights)")
        #expect(weights.allSatisfy { $0 > 0 }, "\(weights)")
    }
}
