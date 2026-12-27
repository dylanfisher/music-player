import Foundation
import Testing

@testable import Analysis
@testable import Choreography

extension TuningValues {
    /// The defaults at Part Share 0: the director reads the whole track's traits alone, as
    /// before ADR 0461. Tests that pin what it did then run at this.
    static var trackOnly: TuningValues {
        var values = TuningValues()
        values[.partShare] = 0
        return values
    }

    /// The defaults with a new form at every section (ADR 0645), for the tests of what a new one is.
    static var everySection: TuningValues {
        var values = TuningValues()
        values[.scenePressures] = 0
        return values
    }

    /// The seventeen levers that landed at 0 and default to 1 since 2026-12-20 (ADR 0483).
    static let newLevers: [Tune] = [
        .flashTravel, .boundOutline, .swimmersJoin, .formVariety, .flockOrder, .densityDrag,
        .pulseAnswer, .acidRise, .swellAnswer, .spaceAnswer, .crashAnswer, .momentAnswer,
        .rhythmAnswer, .turnAnswer, .tomClapAnswer, .arcAnswer, .entranceAnswer,
    ]

    /// These values with every new lever at 0, the picture before them.
    var beforeNewLevers: TuningValues {
        var values = self
        for lever in Self.newLevers { values[lever] = 0 }
        return values
    }

    /// These values with the slow mingles' levers at 0 (ADRs 0495 and 0639): a mingle of Mingle Length's
    /// bars that never holds, for the tests of a cadence of changes they stretch; and with a new form at
    /// every section (ADR 0645).
    var beforeSlowMingles: TuningValues {
        var values = self
        values[.mingleLength] = 0
        values[.mingleHold] = 0
        values[.formSpread] = 0
        values[.scenePressures] = 0
        return values
    }
}

/// The director's behaviour read from the part playing, mixed with the whole track's
/// (`PartTraits`, ADR 0461), on generated maps.
@Suite(.largeStack) struct PartTraitsTests {
    /// A hard track of 120 s: a quiet intro to 60 s, then a main part.
    static let hard = SongPlan(
        map: SongPlanTests.map(
            duration: 120,
            [
                SongPlanTests.Part(start: 0, kind: .intro, intensity: 0.05),
                SongPlanTests.Part(start: 60, kind: .main, intensity: 0.95),
            ], calm: 0.1), families: [], phraseBeats: 16)
    /// A calm track of 120 s: soft to 90 s, then a loud peak.
    static let calm = SongPlan(
        map: SongPlanTests.map(
            duration: 120,
            [
                SongPlanTests.Part(start: 0, kind: .main, intensity: 0.15),
                SongPlanTests.Part(start: 90, kind: .main, intensity: 0.95),
            ], calm: 0.8), families: [], phraseBeats: 16)

    /// The mix `plan`'s part at `seconds` gives after 8 s there at Part Share `share`.
    static func mixed(_ plan: SongPlan, at seconds: Double, share: Float = 0.7)
        -> TrackCharacter.Traits
    {
        var part = PartTraits()
        let shift = plan.partShifts[plan.map.section(at: seconds)]
        for _ in 0..<480 {
            part.advance(
                track: plan.traits, shift: shift, sound: .neutral, share: share, isIdle: false,
                beat: 0.5, dt: 1.0 / 60)
        }
        return part.mixed(plan.traits)
    }

    /// The hard track's quiet intro reads calm and softer, its main part hard; the drops stay
    /// the track's.
    @Test func aHardTracksQuietIntroLeansCalm() {
        let track = Self.hard.traits
        let intro = Self.mixed(Self.hard, at: 30)
        let main = Self.mixed(Self.hard, at: 90)
        #expect(intro.calm > LookDirector.calmLooks && intro.calm > track.calm + 0.4)
        #expect(intro.hardness < track.hardness - 0.3)
        #expect(main.hardness >= track.hardness && main.calm <= track.calm)
        #expect(intro.drops == track.drops && main.drops == track.drops)
    }

    /// The calm track's loud peak is livelier than the track, its soft part calm.
    @Test func aCalmTracksLoudPeakGetsLivelier() {
        let track = Self.calm.traits
        let soft = Self.mixed(Self.calm, at: 30)
        let peak = Self.mixed(Self.calm, at: 100)
        #expect(peak.calm < track.calm - 0.2 && peak.hardness > track.hardness + 0.4)
        #expect(peak.pace > track.pace)
        #expect(soft.calm >= track.calm - 0.05)
    }

    /// With no map the part is what the sound has said lately, over about 8 bars.
    @Test func withNoMapThePartFollowsTheSound() {
        var part = PartTraits()
        let track = TrackCharacter.Traits(hardness: 0.8, pace: 0.7, drops: 0.5, calm: 0.1)
        let quiet = TrackCharacter.Traits(hardness: 0.1, pace: 0.2, drops: 0, calm: 0.9)
        for _ in 0..<(60 * 60) {
            part.advance(
                track: track, shift: nil, sound: quiet, share: 0.7, isIdle: false, beat: 0.5,
                dt: 1.0 / 60)
        }
        let mixed = part.mixed(track)
        #expect(mixed.calm > 0.6 && mixed.hardness < 0.4 && mixed.drops == track.drops)
    }

    /// In the director, the hard track's intro is shown calmer than at Part Share 0.
    @Test func theDirectorShowsThePart() {
        func shown(_ share: Double) -> TrackCharacter.Traits {
            var base = TuningValues()
            base[.partShare] = share
            var director = Director(seed: 3)
            director.useMap(Self.hard.map)
            for index in 0..<(30 * 60) {
                _ = director.step(
                    features: DirectorTests.hard(Double(index) / 60), occupancy: nil,
                    dt: 1.0 / 60, base: base, position: Double(index) / 60)
            }
            return director.shown
        }
        let (part, track) = (shown(0.7), shown(0))
        #expect(part.calm > track.calm + 0.3 && part.hardness < track.hardness - 0.2)
    }

    /// `direction` as text, each set's members sorted, as a set's order changes from run to run,
    /// and the analysis answers' markers (ADRs 0465, 0468, 0471 to 0476 and 0479), Form Variety
    /// (ADR 0467), Density Drag (ADR 0477), the answers' budget (ADR 0482), the edge's hold
    /// (ADR 0484) and the drums' verbs (ADR 0487), the swimmer showing and its wider floor
    /// (ADR 0488), the break's density (ADR 0489), the escaping strands (ADR 0490), the
    /// edge's patches (ADR 0491), the mingle's patches (ADR 0495), the swimmers in music
    /// (ADR 0497), the rift punches (ADR 0499), the tracer showing (ADR 0500), a note's chain
    /// (ADR 0460), the echoes (ADR 0506), the grit (ADR 0512), the bound along the tunnel's
    /// walls (ADR 0513), the hard view of the tunnel and its framing (ADR 0531), the composition
    /// (ADR 0523), the cannon with its framing (ADR 0511), the track's own colors (ADR 0567), the
    /// camera's rare moves (ADR 0583), a freeze and the streaks of a change of speed (ADR 0589)
    /// and the colors the particles hand on (ADR 0588), and a free body's growth (ADR 0614)
    /// left out while they are 0, so a run with them off spells what it did before they were
    /// added. The columns' pillars
    /// and the rings' hoops, deleted (ADR 0353, 0354), are spelled as before too: the names
    /// their slots in the mix had, and the set that held them back while the treatment is in.
    static func text(of direction: Direction) -> String {
        let waiting = ["hoops", "pillars"].map { "Choreography.ShapeKind.\($0)" }
        let held = direction.shapeOrganic == .legacy ? "" : waiting.joined(separator: ", ")
        return String(describing: direction).replacing(/Set\(\[([^\]]*)\]\)/) { match in
            "Set([" + match.1.split(separator: ", ").sorted().joined(separator: ", ") + "])"
        }.replacing("ShapeKind.columns", with: "ShapeKind.pillars")
            .replacing("ShapeKind.rings", with: "ShapeKind.hoops")
            .replacing(", freeze: no freeze, speedTrails: no trails", with: "")
            .replacing(/, hardHold: [-0-9.e]+/) { "\($0.0), held: Set([\(held)])" }
            .replacing(", pulseLumps: SIMD2<Float>(0.0, 0.0)", with: "")
            .replacing(", answers: SIMD2<Float>(0.0, 0.0)", with: "")
            .replacing(", formVariety: 0.0", with: "")
            .replacing(", swell: 0.0", with: "")
            .replacing(", space: 0.0", with: "")
            .replacing(", wiring: 0.0", with: "")
            .replacing(", crash: 0.0", with: "")
            .replacing(", moment: 0.0", with: "")
            .replacing(", rhythm: 0.0", with: "")
            .replacing(", tomClap: 0.0", with: "")
            .replacing(", densityDrag: 0.0", with: "")
            .replacing(", sectionTurn: 0.0,", with: ",")
            .replacing(", pressed: 0.0,", with: ",")
            .replacing(", arcShare: 0.0,", with: ",")
            .replacing(", instrumentEntrance: 0.0,", with: ",")
            .replacing(", budget: 0.0,", with: ",")
            .replacing(", edgeHold: 0.0,", with: ",")
            .replacing(", acidPath: false", with: "")
            .replacing(", lead: 0.0)", with: ")")
            .replacing(", drumVerbs: 0.0,", with: ",")
            .replacing(", swimmerShowing: 0.0,", with: ",")
            .replacing(", wider: 0.0,", with: ",")
            .replacing(", walls: 0.0)", with: ")")
            .replacing(", cellSplit: no split,", with: ",")
            .replacing(", cannon: no cannon,", with: ",")
            .replacing(", detonation: no detonation,", with: ",")
            .replacing(", dropAct: no act,", with: ",")
            .replacing(", rare: level", with: "")
            .replacing(", laid: not turned", with: "")
            .replacing(", free: not grown", with: "")
            .replacing(", shoal: no predator", with: "")
            .replacing(", listening: no listening", with: "")
            .replacing(", circling: no circling", with: "")
            .replacing(", carriedLight: 0.0", with: "")
            .replacing(", voiceManner: no manner", with: "")
            .replacing(", turnGlint: 0.0", with: "")
            .replacing(
                ", momentum: no spin, swellSound: no swell's sound, shapeMemory: no marks, slam: no slam, staged: nothing staged, cometAside: to no side, turnWait: 0.0,",
                with: ","
            )
            .replacing(", loudLead: 0.0, dropRunUp: 0.0,", with: ",")
            .replacing(
                ", coolHue: \(Colorist.coolHue), warmHue: \(Colorist.warmHue),", with: ","
            )
            .replacing(", scheme: nil, schemeShare: 0.0,", with: ",")
            .replacing(", pigments: no pigments, tempers: no tempers,", with: ",")
            .replacing(", bassNotes: no bass notes,", with: ",")
            .replacing(", catching: no catch, resting: no rest,", with: ",")
            .replacing(", lineStrands: no line, leadPart: no lead,", with: ",")
            .replacing(", hard: no hard view,", with: ",")
            .replacing(", hardForms: no hard forms,", with: ",")
            .replacing(", end: 0.0, offEnd: 0.9)", with: ")")
            .replacing(", ikebana: 0.0,", with: ",")
            .replacing(", place: no place)", with: ")")
            .replacing(", breakIntensity: 0.0,", with: ",")
            .replacing(", escapeStrands: no strands,", with: ",")
            .replacing(", edgePatches: 0.0, edgePatchSeed: 0,", with: ",")
            .replacing(", riftPunches: no rifts,", with: ",")
            .replacing(", patch: no patches)", with: ")")
            .replacing(", tracerShowing: no tracer showing,", with: ",")
            .replacing(", snareBarrage: no barrage,", with: ",")
            .replacing(", fillSlope: 0.0,", with: ",")
            .replacing(", echo: 0.0,", with: ",")
            .replacing(", releaseReach: 1.0,", with: ",")
            .replacing(", grit: 0.0,", with: ",")
            .replacing(", largerWorld: no larger world", with: "")
            .replacing(", filamentTurn: 0.0,", with: ",")
            .replacing(", accentPace: SIMD2<Float>(0.0, 0.0),", with: ",")
            // Local Order as the mood sets it reaches nothing under Flock Order at 0 (ADR 0469).
            .replacing(/, localOrder: [-0-9.e]+/, with: "")
            // The swimmers' shapes' seed reaches nothing under Swimmers Join at 0 (ADR 0478).
            .replacing(/, shapeSeed: [-0-9.e]+/, with: "")
            .replacing(", music: 0.0, musicDrums: 0.0)", with: ")")
            .replacing(", note: false)", with: ")")
            // Values added since: a voice's lead (ADR 0599) and its puffs (0609), a talk (0598), a
            // far view (0596), and a kick's dark and a strobe's (0607).
            .replacing(", lightDrain: 0.0", with: "")
            .replacing(", strobeDrain: SIMD4<Float>(0.0, 0.0, 0.0, 0.0)", with: "")
            .replacing(", voiceLead: 0.0", with: "")
            .replacing(/, voicePuffs: [A-Za-z.]*VoicePuffs\(.*?\)/, with: "")
            .replacing(", spoken: no talk", with: "")
            .replacing(/, farView: [A-Za-z.]*Frame\(.*?\)/, with: "")
            // What the camera would look at reaches nothing under Camera Explore at 0 (ADR 0561).
            .replacing(
                /, subject: [A-Za-z.]*Frame\(kind: [A-Za-z.]+, share: 0\.0, .*?count: [0-9]+\), close: 0\.0/,
                with: "")
    }

    /// At Part Share 0 the director's output over a seeded run, with the map and without, is
    /// what it was before the part was read (at c419f5be, before ADR 0461, both
    /// gave 5e74e334eabe735b; pinned again with Kick Hardness back at 1.5 and its drop lift 0.7, and
    /// with the speed spread's reach, ADR 0464: a change to what the director does by default
    /// moves it, and is its only cause).
    @Test func atPartShareZeroTheDirectorIsAsBefore() {
        // FNV-1a over every tenth frame's direction as text, which spells each value exactly.
        var print: UInt64 = 0xcbf2_9ce4_8422_2325
        // The new levers at 0 too (ADR 0483): what the director did before them.
        var base = TuningValues.trackOnly.beforeNewLevers
        // The budget of answers (ADR 0482) at 0 is as before too.
        base[.answerBudget] = 0
        base[.edgeHold] = 0
        base[.drumVerbs] = 0
        base[.swimmerShowings] = 0
        base[.cellSplit] = 0
        base[.cannon] = 0
        base[.chainDetonation] = 0
        (base[.slam], base[.collision], base[.snap], base[.flyby]) = (0, 0, 0, 0)
        base[.missedDrops] = 0
        base[.dropActs] = 0
        base[.turnHold] = 0
        base[.fierceParts] = 0
        (base[.loudLead], base[.dropRunUp]) = (0, 0)
        base[.dropVerbs] = 0
        base[.momentum] = 0
        base[.swellStir] = 0
        base[.wobbleRock] = 0
        base[.shapeMemory] = 0
        base[.bassNotes] = 0
        (base[.catchRelease], base[.quietRest]) = (0, 0)
        // Nor strands that follow a line and looks that assemble (ADR 0553, 0554).
        (base[.lineStrands], base[.lookBlend]) = (0, 0)
        // Nor the track's own colors (ADR 0567).
        base[.colorSchemes] = 0
        // Nor where the camera looks and goes (ADR 0561).
        base[.cameraExplore] = 0
        // Nor what may live past the old edge (ADR 0573).
        base[.largerWorld] = 0
        // Nor a hard kick's dark (ADR 0607).
        base[.lightDrain] = 0
        // Nor values that drift together (ADR 0585).
        base[.sharedDrift] = 0
        // Nor what the readings move drawn per track (ADR 0587).
        base[.drawnWiring] = 0
        // Nor colors the particles hand on (ADR 0588).
        base[.inheritedColor] = 0
        // Nor flocks that part from the body (ADR 0629).
        base[.manyFlocks] = 0
        // Nor parts of the body that hear parts of the music (ADR 0640).
        base[.listeningAreas] = 0
        // Nor sections that keep the form (ADR 0645).
        base[.scenePressures] = 0
        base[.hardForms] = 0
        base[.formClarity] = 0
        base[.hardViews] = 0
        base[.breakIntensity] = 0
        base[.escapeStrands] = 0
        base[.edgePatches] = 0
        base[.riftPunch] = 0
        base[.mingleLength] = 0
        base[.minglePatches] = 0
        base[.mingleHold] = 0
        base[.formSpread] = 0
        base[.swimmerMusic] = 0
        base[.tracerShowings] = 0
        base[.snareBarrage] = 0
        base[.praisedLeanings] = 0
        base[.echoAnswer] = 0
        base[.gritAnswer] = 0
        base[.nearBreath] = 0
        base[.ikebana] = 0
        base[.filamentTear] = 0
        base[.hdrHighlights] = 0
        for map in [Self.hard.map, nil] {
            let frames = DirectorTests.run(
                seconds: 90, base: base, director: Director(seed: 5), map: map,
                source: DirectorTests.hard)
            for frame in frames.enumerated().filter({ $0.offset % 10 == 0 }).map(\.element) {
                for byte in Self.text(of: frame.direction).utf8 {
                    print = (print ^ UInt64(byte)) &* 0x100_0000_01b3
                }
            }
        }
        #expect(String(print, radix: 16) == "c4372815cee4006d")
    }
}
