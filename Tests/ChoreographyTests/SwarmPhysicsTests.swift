import Foundation
import TestSupport
import Testing
import simd

@testable import Analysis
@testable import Choreography

/// The swarm's physics by the kind of part, the macro-events, the orbs' ripples and the
/// renderer's use of them (ADR 0259).
@Suite(.largeStack) struct SwarmPhysicsTests {
    static let dt: Float = 1 / 60
    static let beat: Float = 60.0 / 138

    // MARK: Order against disorder

    static func moment(
        _ kind: SongSection.Kind? = nil, breakdown: Bool = false, build: Float = 0,
        calm: Float = 0, idle: Bool = false
    ) -> SwarmPhysics.Moment {
        SwarmPhysics.Moment(
            kind: kind, isBreakdown: breakdown, build: build, calm: calm, isIdle: idle,
            beatSeconds: beat, dt: dt)
    }

    /// The frames of `seconds` of `moment`, from the physics as it stands.
    static func frames(
        _ physics: inout SwarmPhysics, _ moment: SwarmPhysics.Moment, seconds: Float
    ) -> [SwarmPhysics.Frame] {
        (0..<Int(seconds / dt)).map { _ in physics.step(moment) }
    }

    @Test func aMainPartWandersAroundTheTransitionABreakdownGoesToChaosAndABuildToOrder() {
        var physics = SwarmPhysics()
        let main = Self.frames(&physics, Self.moment(.main), seconds: 60)
        // Around the transition: its mean is 1 and it tips both ways.
        let noises = main.dropFirst(120).map(\.noise)
        #expect(abs(noises.reduce(0, +) / Float(noises.count) - 1) < 0.1)
        #expect(noises.min()! < 0.8 && noises.max()! > 1.2, "\(noises.min()!) \(noises.max()!)")
        let breakdown = Self.frames(&physics, Self.moment(.breakdown), seconds: 10).last!
        #expect(breakdown.noise > 2 && breakdown.alignment < 0.6, "\(breakdown)")
        let build = Self.frames(&physics, Self.moment(.build), seconds: 10).last!
        #expect(build.noise < 0.3 && build.alignment > 4, "\(build)")
        // The build is well ahead of the transition and the breakdown past it.
        #expect(build.noise < noises.min()! && breakdown.noise > noises.max()!)
    }

    /// The filaments' field turns with the music (ADR 0520): slowly on calm music, faster on
    /// driving music, and it stops, never going back, with nothing playing.
    @Test func theFilamentsFieldTurnsWithTheMusic() {
        func turned(_ moment: SwarmPhysics.Moment, seconds: Float = 20) -> Float {
            var physics = SwarmPhysics()
            return Self.frames(&physics, moment, seconds: seconds).last!.filamentTurn
        }
        var driving = Self.moment(.main)
        driving.drive = 1
        let calm = turned(Self.moment(.main, calm: 1))
        #expect(calm > 0.2 && turned(driving) > 3 * calm, "\(calm) \(turned(driving))")
        var physics = SwarmPhysics()
        _ = Self.frames(&physics, driving, seconds: 5)
        let rested = Self.frames(&physics, Self.moment(idle: true), seconds: 20).suffix(300)
        #expect(rested.last!.filamentTurn - rested.first!.filamentTurn < 1e-3)
    }

    @Test func theLiveCuesGiveTheMoodWhenThereIsNoMap() {
        #expect(SwarmPhysics.mood(of: Self.moment(breakdown: true)) == .breakdown)
        #expect(SwarmPhysics.mood(of: Self.moment(build: 0.8)) == .build)
        #expect(SwarmPhysics.mood(of: Self.moment()) == .main)
        // The map's kind wins over the cues, and calm music is calm whatever the part.
        #expect(SwarmPhysics.mood(of: Self.moment(.drop, breakdown: true)) == .drop)
        #expect(SwarmPhysics.mood(of: Self.moment(.main, calm: 0.9)) == .calm)
    }

    @Test func aChangeOfMoodEasesOverAFewBeatsNotInAStep() {
        var physics = SwarmPhysics()
        _ = Self.frames(&physics, Self.moment(.main), seconds: 10)
        let before = physics.frame.noise
        let first = physics.step(Self.moment(.breakdown))
        #expect(abs(first.noise - before) < 0.1, "\(before) to \(first.noise)")
        let later = Self.frames(&physics, Self.moment(.breakdown), seconds: 1.5).last!
        #expect(later.noise > before + 0.5)
    }

    @Test func aDropFadesTheSlimeFastAndACalmPartKeepsItLong() {
        var physics = SwarmPhysics()
        let drop = Self.frames(&physics, Self.moment(.drop), seconds: 10).last!
        let calm = Self.frames(&physics, Self.moment(.main, calm: 0.9), seconds: 20).last!
        #expect(drop.slimeSeconds < 1.5 && calm.slimeSeconds > 6, "\(drop) \(calm)")
        #expect(drop.cells > calm.cells && calm.gravity > drop.gravity)
        #expect(Self.frames(&physics, Self.moment(.build), seconds: 10).last!.gravity < 0.05)
    }

    /// Hard music sits at the transition as every other does, its main part wandering around
    /// it, but its noise circles, so the flock stays tight (ADR 0247, ADR 0259); its breakdown
    /// goes past it with a wandering noise, and a softer track's noise never circles.
    @Test func hardMusicKeepsItsNoiseAndCirclesIt() {
        var physics = SwarmPhysics()
        var moment = Self.moment(.main)
        moment.hardness = 1
        let main = Self.frames(&physics, moment, seconds: 60).dropFirst(120)
        let noises = main.map(\.noise)
        #expect(abs(noises.reduce(0, +) / Float(noises.count) - 1) < 0.1)
        #expect(noises.min()! < 0.8 && noises.max()! > 1.2, "\(noises.min()!) \(noises.max()!)")
        #expect(main.dropFirst(480).allSatisfy { $0.circling > 0.99 }, "\(main.last!)")
        moment = Self.moment(.drop)
        moment.hardness = 1
        let drop = Self.frames(&physics, moment, seconds: 10).last!
        #expect(abs(drop.noise - 0.6) < 0.05 && drop.circling > 0.99, "\(drop)")
        moment = Self.moment(.breakdown)
        moment.hardness = 1
        let breakdown = Self.frames(&physics, moment, seconds: 10).last!
        #expect(breakdown.noise > 2 && breakdown.circling < 0.01, "\(breakdown)")
        // Techno, 0.65, circles half its noise; a track not yet heard, 0.4, none.
        moment = Self.moment(.main)
        moment.hardness = 0.65
        let techno = Self.frames(&physics, moment, seconds: 10).last!
        #expect(abs(techno.circling - 0.5) < 0.05, "\(techno)")
        moment.hardness = 0.4
        #expect(Self.frames(&physics, moment, seconds: 10).last!.circling < 0.01)
    }

    /// A change of hardness or of mood eases the circling, as every other value.
    @Test func theCirclingEases() {
        var physics = SwarmPhysics()
        var moment = Self.moment(.main)
        moment.hardness = 1
        let circling = Self.frames(&physics, moment, seconds: 3).map(\.circling)
        #expect(circling.first! < 0.1 && circling.last! > 0.9, "\(circling.last!)")
        #expect(zip(circling, circling.dropFirst()).allSatisfy { abs($1 - $0) < 0.05 })
    }

    @Test func withNothingPlayingThePhysicsRestsAtTheTransition() {
        var physics = SwarmPhysics()
        _ = Self.frames(&physics, Self.moment(.breakdown), seconds: 10)
        let idle = Self.frames(&physics, Self.moment(.breakdown, idle: true), seconds: 20).last!
        #expect(abs(idle.noise - 1) < 0.5 && idle.alignment > 0.9, "\(idle)")
    }

    @Test func wavesAndSpeciesEaseWithCalmAndBusyDistinctBands() {
        var physics = SwarmPhysics()
        let busy = SwarmPhysics.Moment(
            kind: .main, isBreakdown: false, build: 0, calm: 0, isIdle: false,
            beatSeconds: Self.beat, dt: Self.dt, drive: 0.9, distinctBands: 0.9, macroActive: false)
        let afterBusy = Self.frames(&physics, busy, seconds: 3).last!
        #expect(afterBusy.wave > 0.9 && afterBusy.species > 0.85, "\(afterBusy)")
        // A macro-event, calm track, or flat/single band drops species smoothly to 0.
        let calm = SwarmPhysics.Moment(
            kind: .main, isBreakdown: false, build: 0, calm: 0.9, isIdle: false,
            beatSeconds: Self.beat, dt: Self.dt, drive: 0.9, distinctBands: 0.9, macroActive: false)
        let afterCalm = Self.frames(&physics, calm, seconds: 4).last!
        #expect(afterCalm.wave < 0.05 && afterCalm.species < 0.05, "\(afterCalm)")
        // Distinct bands distinguish multi-group contrast from flat noise or silence.
        var flat = SIMD16<Float>(repeating: 0.5)
        #expect(SwarmPhysics.distinctBands(flat, isTapped: true) < 0.05)
        #expect(SwarmPhysics.distinctBands(flat, isTapped: false) == 0)
        flat[0] = 0.9
        flat[1] = 0.85
        flat[6] = 0.5
        flat[7] = 0.45
        flat[14] = 0.05
        #expect(SwarmPhysics.distinctBands(flat, isTapped: true) > 0.7)
    }

    /// A busy main part with distinct bands, where the species come in, gets 1.3 times the
    /// noise of a main part without them, which breaks the walls of the cell foam (ADR 0470);
    /// a drop keeps its own.
    @Test func aBusyMainPartWithSpeciesGetsMoreNoise() {
        func last(_ kind: SongSection.Kind, drive: Float) -> SwarmPhysics.Frame {
            var physics = SwarmPhysics()
            let moment = SwarmPhysics.Moment(
                kind: kind, isBreakdown: false, build: 0, calm: 0, isIdle: false,
                beatSeconds: Self.beat, dt: Self.dt, drive: drive, distinctBands: 0.9,
                macroActive: false)
            return Self.frames(&physics, moment, seconds: 8).last!
        }
        let plain = last(.main, drive: 0)
        let busy = last(.main, drive: 0.9)
        #expect(busy.species > 0.99 && plain.species == 0, "\(busy) \(plain)")
        #expect(abs(busy.noise / plain.noise - 1.3) < 0.01, "\(busy.noise) \(plain.noise)")
        #expect(last(.drop, drive: 0.9).noise == last(.drop, drive: 0).noise)
    }

    /// The map of `theDirectorGivesEachSectionsPhysics…`, in the character `calm`.
    static func partsMap(calm: Float = 0.1) -> SongMap {
        SongPlanTests.map(
            duration: 120,
            [
                SongPlanTests.Part(start: 0, kind: .main, intensity: 0.8),
                SongPlanTests.Part(start: 30, kind: .breakdown, intensity: 0.15),
                SongPlanTests.Part(start: 60, kind: .build, intensity: 0.5),
                SongPlanTests.Part(start: 80, kind: .drop, intensity: 0.95, dropRank: 1),
            ], calm: calm)
    }

    /// With the director on and a map, the frame follows the section: the main part's noise
    /// near the transition, the breakdown's past it, and the build's under it. This track is
    /// hard, 0.9, and keeps all of it: its noise circles, but for the breakdown's. The panel
    /// holds the shells, since the cells look sets the swarm's noise in place of the part's.
    @Test func theDirectorGivesEachSectionsPhysics() {
        var base = TuningValues.trackOnly
        base[.formation] = Double(Formation.allCases.firstIndex(of: .shells)!)
        let run = SongPlanTests.run(
            seconds: 79, map: Self.partsMap(), base: base, source: SongPlanTests.lull)
        func swarm(_ seconds: Double) -> SwarmPhysics.Frame {
            run.frames[Int(seconds * SongPlanTests.fps)].direction.swarm
        }
        #expect(run.director.character.traits.hardness > SwarmPhysics.circlingHardness.upperBound)
        #expect(swarm(25).mood == .main && abs(swarm(25).noise - 1) < 0.5, "\(swarm(25))")
        #expect(swarm(25).circling > 0.9, "\(swarm(25))")
        #expect(swarm(55).mood == .breakdown && swarm(55).noise > 2, "\(swarm(55))")
        #expect(swarm(55).circling < 0.1, "\(swarm(55))")
        #expect(swarm(78).mood == .build && swarm(78).noise < 0.4, "\(swarm(78))")
        #expect(swarm(78).alignment > 3, "the build aligns: \(swarm(78))")
        #expect(swarm(78).circling > 0.9, "\(swarm(78))")
    }

    /// A track of middling hardness gets the same parts' noise, half of it circling, and its
    /// main part wanders around the transition.
    @Test func aMiddlingTrackGetsEachSectionsPhysicsToo() {
        let run = SongPlanTests.run(
            seconds: 79, map: Self.partsMap(calm: 0.35), base: .trackOnly,
            source: SongPlanTests.lull)
        let hardness = run.director.character.traits.hardness
        #expect(SwarmPhysics.circlingHardness.contains(hardness), "\(hardness)")
        let main = run.frames[Int(5 * SongPlanTests.fps)..<Int(29 * SongPlanTests.fps)].map {
            $0.direction.swarm
        }
        #expect(main.allSatisfy { $0.mood == .main })
        let noises = main.map(\.noise)
        #expect(abs(noises.reduce(0, +) / Float(noises.count) - 1) < 0.2, "\(noises)")
        #expect(noises.min()! < 0.9 && noises.max()! > 1.1, "\(noises.min()!) \(noises.max()!)")
        let circling = main.last!.circling
        #expect(circling > 0.1 && circling < 0.9, "\(circling)")
        let build = run.frames[Int(78 * SongPlanTests.fps)].direction.swarm
        #expect(build.mood == .build && build.noise < 0.4 && build.alignment > 3, "\(build)")
    }

    // MARK: Macro-events

    static func macroMoment(
        _ beats: Int, began: Bool = true, outlook: MacroEvents.Outlook? = nil,
        trackSeconds: Float = 20, sinceBurst: Float = 100, field: Bool = false,
        idle: Bool = false, jumped: Bool = false
    ) -> MacroEvents.Moment {
        MacroEvents.Moment(
            beatBegan: began, beats: beats, phraseBeats: 16, beatSeconds: beat,
            trackSeconds: trackSeconds, outlook: outlook, beatsSinceBurst: sinceBurst,
            fieldActive: field, isIdle: idle, jumped: jumped, dt: dt)
    }

    /// Steps `macro` over `beats` beats from beat `from`, one step a beat's start and the
    /// rest between, giving what each step returned.
    static func play(
        _ macro: inout MacroEvents, from: Int = 0, beats: Int,
        outlook: (Int) -> MacroEvents.Outlook? = { _ in nil }, chance: Float = 1,
        trackSeconds: (Int) -> Float = { _ in 20 }
    ) -> [(beat: Int, frame: MacroEvents.Frame, note: String?)] {
        var out: [(Int, MacroEvents.Frame, String?)] = []
        let steps = Int(beat / dt)
        for count in from..<(from + beats) {
            for step in 0..<steps {
                let result = macro.step(
                    macroMoment(
                        count, began: step == 0, outlook: outlook(count),
                        trackSeconds: trackSeconds(count)),
                    chance: chance)
                out.append((count, result.frame, result.note))
            }
        }
        return out
    }

    static func intro(eventBeats: Float? = nil) -> MacroEvents.Outlook {
        MacroEvents.Outlook(kind: .intro, eventBeats: eventBeats)
    }

    /// Whether any seed in `seeds` starts one in `outlook` over `beats`, and the first that
    /// does with what it ran.
    static func firstSeed(
        _ seeds: Range<UInt32>, beats: Int, outlook: (Int) -> MacroEvents.Outlook?,
        trackSeconds: (Int) -> Float = { _ in 20 }
    ) -> (seed: UInt32, run: [(beat: Int, frame: MacroEvents.Frame, note: String?)])? {
        for seed in seeds {
            var macro = MacroEvents(seed: seed)
            let run = play(
                &macro, beats: beats, outlook: outlook, trackSeconds: trackSeconds)
            if run.contains(where: { $0.note?.hasPrefix("macro-event:") == true }) {
                return (seed, run)
            }
        }
        return nil
    }

    @Test func anIntroGathersTheFlockHoldsItAndLetsItGoWithABurst() throws {
        let found = try #require(
            Self.firstSeed(1..<200, beats: 16 * 40, outlook: { _ in Self.intro() }))
        let run = found.run
        let started = try #require(run.first { $0.note?.hasPrefix("macro-event: ") == true })
        #expect(started.beat % 16 == 0, "on a phrase's downbeat")
        let weights = run.map(\.frame.weight)
        #expect(weights.max()! == 1 && weights.last! == 0)
        // It comes in smoothly, not in a step.
        #expect(zip(weights, weights.dropFirst()).allSatisfy { $1 - $0 < 0.1 })
        // One release, a burst, and only after it has been held.
        let releases = run.filter { $0.frame.release > 0 }
        try #require(releases.count == 1, "\(releases.count) releases")
        let held = run.filter { $0.frame.weight == 1 }.map(\.beat)
        #expect(releases[0].beat >= held.min()!)
    }

    @Test func itNeverStartsWithItsChanceAtZeroOrWithAFieldTakeoverIn() {
        var off = MacroEvents(seed: 3)
        let run = Self.play(
            &off, beats: 16 * 400, outlook: { _ in Self.intro() }, chance: 0)
        #expect(run.allSatisfy { $0.frame.weight == 0 && $0.note == nil })
        // With a field takeover in it waits, whatever the roll.
        for seed in UInt32(1)..<200 {
            var macro = MacroEvents(seed: seed)
            let moment = Self.macroMoment(0, outlook: Self.intro(), field: true)
            let result = macro.step(moment, chance: 1)
            #expect(result.note == nil)
        }
    }

    @Test func itIsRareAndOnlyOneAnIntro() {
        var started = 0
        for seed in UInt32(1)..<200 {
            var macro = MacroEvents(seed: seed)
            let run = Self.play(
                &macro, beats: 16 * 8, outlook: { _ in Self.intro() })
            let starts = run.filter { $0.note?.hasPrefix("macro-event: ") == true }
                .filter { $0.note?.contains("let go") == false }
            #expect(starts.count <= 1, "seed \(seed): \(starts.count) in one intro")
            started += starts.count
        }
        // At the panel's top, 1, eight phrases of 8% each start one in 1 - 0.92⁸ of intros,
        // about 97 of 199, within three of its spread of 7 (about one in five at the 0.5
        // default and a usual intro's three or four phrases).
        #expect(started >= 76 && started <= 118, "\(started) of 199 intros")
    }

    @Test func anIntroOneStartsOnlyWhereNoPlannedEventComesNear() {
        // A planned event 40 beats off is within the sequence and the burst's spacing after.
        let near = Self.firstSeed(1..<200, beats: 16 * 8) { _ in Self.intro(eventBeats: 40) }
        #expect(near == nil, "started \(near?.seed ?? 0) with a drop 40 beats ahead")
        let far = Self.firstSeed(1..<200, beats: 16 * 8) { _ in Self.intro(eventBeats: 400) }
        #expect(far != nil)
        // Other sections and late in the track, with no map, never.
        #expect(
            Self.firstSeed(
                1..<200, beats: 16 * 8,
                outlook: { _ in MacroEvents.Outlook(kind: .main, eventBeats: 400) }) == nil)
        #expect(
            Self.firstSeed(
                1..<200, beats: 16 * 8, outlook: { _ in nil }, trackSeconds: { _ in 200 }) == nil)
        // Live, in a track's opening, one may.
        #expect(
            Self.firstSeed(
                1..<200, beats: 16 * 8, outlook: { _ in nil }, trackSeconds: { _ in 20 })
                != nil)
    }

    /// Before the largest drop it ends on the drop and adds no burst of its own, and a lesser
    /// drop gets none.
    @Test func aSequenceBeforeTheLargestDropEndsOnItAndAddsNoBurst() throws {
        func outlook(_ beat: Int, size: Float = 1) -> MacroEvents.Outlook {
            beat >= 16 * 20
                ? MacroEvents.Outlook(kind: .drop)
                : MacroEvents.Outlook(
                    kind: .main, dropBeats: Float(16 * 20 - beat), dropSize: size,
                    eventBeats: Float(16 * 20 - beat))
        }
        let found = try #require(
            Self.firstSeed(1..<200, beats: 16 * 20 + 4, outlook: { outlook($0) }))
        let run = found.run
        let start = try #require(run.first { $0.note?.contains("ending on the drop") == true })
        // It starts a sequence's length (8 to 12 beats) to a phrase before the drop.
        #expect(16 * 20 - start.beat <= 12 + 16 && 16 * 20 - start.beat >= 8, "\(start.beat)")
        #expect(run.allSatisfy { $0.frame.release == 0 }, "the drop's burst is its release")
        // It holds to the drop's first beat, then lets go on it.
        let holding = run.filter { $0.frame.weight == 1 }.map(\.beat)
        #expect(holding.max()! >= 16 * 20 - 1, "held to \(holding.max()!)")
        let letGo = try #require(run.first { $0.note?.contains("let go") == true })
        #expect(letGo.beat == 16 * 20, "let go on beat \(letGo.beat)")
        #expect(run.last!.frame.weight == 0)
        // A lesser drop's gets none.
        #expect(
            Self.firstSeed(
                1..<200, beats: 16 * 20 + 4, outlook: { outlook($0, size: 0.6) }) == nil)
    }

    /// A drop's compression gathers on from the pull a sequence letting go still has, with no
    /// dip or jump, as a drop firing late out of a rest finds it; and it spends none of the
    /// macro-events' rest, so one may still gather into the next drop, 4 phrases on.
    @Test func aCompressionGathersFromThePullThereIsAndSpendsNoRest() throws {
        let found = try #require(
            Self.firstSeed(1..<200, beats: 16 * 8, outlook: { _ in Self.intro() }))
        var macro = MacroEvents(seed: found.seed)
        var (beat, letGo) = (0, false)
        while !letGo && beat < 16 * 8 * 30 {
            let note = macro.step(Self.macroMoment(beat, outlook: Self.intro()), chance: 1).note
            letGo = note?.contains("let go") == true
            beat += 1
        }
        try #require(letGo)
        _ = macro.step(Self.macroMoment(beat, began: false), chance: 1)
        let before = macro.frame.weight
        #expect(before > 0.3 && before < 0.95, "\(before)")
        _ = macro.compress()
        let next = macro.step(Self.macroMoment(beat, began: false), chance: 1).frame.weight
        #expect(next >= before && next - before < 0.07, "\(before) to \(next)")
        func nextDrop(_ beat: Int) -> MacroEvents.Outlook {
            MacroEvents.Outlook(
                kind: .main, dropBeats: Float(16 * 4 - beat), dropSize: 1,
                eventBeats: Float(16 * 4 - beat))
        }
        let gathered = (1..<200 as Range<UInt32>).first { seed in
            var macro = MacroEvents(seed: seed)
            _ = macro.compress()
            return Self.play(&macro, beats: 16 * 4, outlook: nextDrop).contains {
                $0.note?.contains("ending on the drop") == true
            }
        }
        #expect(gathered != nil)
    }

    @Test(arguments: ["silence", "a seek", "a new track"])
    func silenceASeekAndANewTrackEndItWithoutABurst(_ how: String) throws {
        let found = try #require(
            Self.firstSeed(1..<200, beats: 16 * 8, outlook: { _ in Self.intro() }))
        var macro = MacroEvents(seed: found.seed)
        var beat = 0
        while !macro.isActive && beat < 16 * 8 {
            _ = macro.step(Self.macroMoment(beat, outlook: Self.intro()), chance: 1)
            beat += 1
        }
        try #require(macro.isActive)
        var frames: [MacroEvents.Frame] = []
        func step(idle: Bool = false, jumped: Bool = false) {
            frames.append(
                macro.step(
                    Self.macroMoment(beat, began: false, idle: idle, jumped: jumped), chance: 1
                ).frame)
        }
        switch how {
        case "silence": step(idle: true)
        case "a seek": step(jumped: true)
        default:
            macro.startTrack(seed: nil)
            step()
        }
        for _ in 0..<240 { step() }
        #expect(!macro.isActive)
        #expect(frames.allSatisfy { $0.release == 0 }, "\(how) lets go with no burst")
        #expect(frames.last!.weight < 0.01, "\(how) eases out: \(frames.last!.weight)")
    }

    @Test func aRunRepeatsFromItsSeed() {
        func notes(_ seed: UInt32) -> [String] {
            var macro = MacroEvents(seed: seed)
            return Self.play(&macro, beats: 16 * 40, outlook: { _ in Self.intro() })
                .compactMap(\.note)
        }
        #expect(notes(7) == notes(7))
    }

    // MARK: The director with a macro-event

    static let introMap = SongPlanTests.map(
        duration: 150,
        [
            SongPlanTests.Part(start: 0, kind: .intro, intensity: 0.3),
            SongPlanTests.Part(start: 100, kind: .main, intensity: 0.8),
        ])

    static func macroTuning() -> TuningValues {
        var base = TuningValues.trackOnly
        base[.macroEvents] = 1
        return base
    }

    /// In an intro with no event near, a macro-event gathers the flock and its release is the
    /// director's only burst, with the field takeover and the live bursts held back.
    @Test func theDirectorReleasesAnIntroMacroEventWithItsOwnSingleBurst() throws {
        var found: SongPlanTests.Run?
        for seed in UInt32(1)..<60 {
            let run = SongPlanTests.run(
                seconds: 95, map: Self.introMap, base: Self.macroTuning(), seed: seed,
                source: DirectorTests.hard)
            if run.frames.contains(where: { $0.direction.macro.weight > 0.9 }) {
                found = run
                break
            }
        }
        let run = try #require(found, "no seed started an intro macro-event")
        let bursts = run.frames.filter { $0.direction.burst > 0 }
        #expect(bursts.count == 1, "\(bursts.map(\.time))")
        let release = try #require(bursts.first)
        let event = release.direction.event
        #expect(event == .burst(.macro), "\(String(describing: event))")
        #expect(release.direction.macro.release > 0)
        let gathered = run.frames.filter { $0.direction.macro.weight > 0.9 }.map(\.time)
        #expect(gathered.min()! < release.time)
        #expect(
            run.frames.filter { $0.time > gathered.min()! && $0.time < release.time }
                .allSatisfy { $0.direction.burst == 0 && $0.direction.field.weight == 0 })
        #expect(run.director.log.lines.contains { $0.contains("macro-event:") })
    }

    /// While a macro-event holds the flock nothing else fires into it: no phrase event, no
    /// bar's shock, and no unclump, though the gathered flock reads as a clump throughout.
    @Test func nothingElseFiresWhileAMacroEventHoldsTheFlock() throws {
        var found: SongPlanTests.Run?
        for seed in UInt32(1)..<60 {
            let run = SongPlanTests.run(
                seconds: 95, map: Self.introMap, base: Self.macroTuning(), seed: seed,
                occupancy: 0.02, source: DirectorTests.hard)
            if run.frames.contains(where: { $0.direction.macro.weight > 0.9 }) {
                found = run
                break
            }
        }
        let run = try #require(found, "no seed started an intro macro-event")
        let start = try #require(run.frames.first { $0.direction.macro.weight > 0 }).time
        let release = try #require(run.frames.first { $0.direction.macro.release > 0 }).time
        let held = run.frames.filter { $0.time >= start && $0.time < release }
        let fired = held.filter { frame in
            switch frame.direction.event {
            case .phrase, .unclump, .bar: true
            default: frame.direction.comet > 0 || frame.direction.shock > 0
            }
        }
        #expect(held.count > 100)
        #expect(
            fired.isEmpty,
            "\(fired.map { "\($0.time) \(String(describing: $0.direction.event))" })")
    }

    /// Before the largest planned drop the sequence ends on the drop's own burst: one burst in
    /// the track, on the drop's beat, none of the macro-event's.
    @Test func aMacroEventBeforeThePlannedDropAddsNoBurstToIt() throws {
        var found: SongPlanTests.Run?
        for seed in UInt32(1)..<80 {
            let run = SongPlanTests.run(
                seconds: 95, map: SongPlanTests.dropMap, base: Self.macroTuning(), seed: seed,
                source: SongPlanTests.lull)
            if run.frames.contains(where: { $0.direction.macro.weight > 0.9 }) {
                found = run
                break
            }
        }
        let run = try #require(found, "no seed started a macro-event before the drop")
        let bursts = SongPlanTests.bursts(run)
        #expect(bursts.count == 1 && abs(bursts[0] - 80) <= 1 / SongPlanTests.fps, "\(bursts)")
        #expect(run.frames.allSatisfy { $0.direction.macro.release == 0 })
        let gathered = run.frames.filter { $0.direction.macro.weight > 0.9 }.map(\.time)
        let (low, high) = (gathered.min()!, gathered.max()!)
        #expect(low > 60 && high >= 79, "\(low)...\(high)")
        // After the drop's beat it lets go.
        let after = run.frames[Int(82 * SongPlanTests.fps)].direction.macro.weight
        #expect(after < 0.05, "\(after)")
    }

    // MARK: The orbs' ripples

    @Test func anOrbKeepsTheSecondsSinceItsOnsetAndHowFarItRose() {
        var orbs = Orbs()
        func features(low: Float) -> LiveFeatures {
            LiveFeatures(
                bands: SIMD16(repeating: 0.5), level: 0.5, onsets: SIMD3(low, 0, 0), isTapped: true)
        }
        let tuning = TuningValues()
        func step(_ low: Float, dt: Float = 1 / 60) {
            orbs.update(
                features(low: low), seconds: 0, huePhase: 0, dt: dt, tuning: tuning)
        }
        for _ in 0..<30 { step(0) }
        let before = orbs.orbs[0].ripple.x
        #expect(before > 0.4, "\(before)")
        step(0.9)
        #expect(orbs.orbs[0].ripple.x == 0 && abs(orbs.orbs[0].ripple.y - 0.9) < 1e-5)
        for _ in 0..<12 { step(0.5) }
        // A decaying pulse isn't a new onset: the age runs on.
        #expect(abs(orbs.orbs[0].ripple.x - 12 / 60) < 1e-4, "\(orbs.orbs[0].ripple)")
        // A step of zero advances nothing.
        step(0, dt: 0)
        #expect(abs(orbs.orbs[0].ripple.x - 12 / 60) < 1e-4)
    }
}
