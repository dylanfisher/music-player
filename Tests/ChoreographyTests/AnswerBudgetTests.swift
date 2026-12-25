import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// The budget of answers per part (ADR 0482): on a generated map with a breakdown of lone
/// kicks before a drop, every new lever at 1, the kick leads the breakdown with its whole
/// strength while the light on a hit is held back, and the drop answers with everything.
@Suite(.largeStack) struct AnswerBudgetTests {
    static let dt: Float = 1.0 / 60

    /// The defaults, every new lever at 1 (ADR 0483), Answer Budget at `budget`.
    static func base(_ budget: Double) -> TuningValues {
        var base = TuningValues()
        base[.answerBudget] = budget
        // A kick on another verb than light gives its flash up (ADR 0487), which isn't the
        // budget's doing.
        base[.drumVerbs] = 0
        return base
    }

    static func run(_ budget: Double, seconds: Double) -> SongPlanTests.Run {
        SongPlanTests.run(
            seconds: seconds, map: SongPlanTests.dropMap, base: base(budget),
            source: LoneKickTests.breakdownKick)
    }

    static func mean(_ values: [Float]) -> Float {
        values.reduce(0, +) / Float(max(values.count, 1))
    }

    /// The breakdown's lone kicks (63.5 to 66.5 s, once the budget has settled and before the
    /// build holds the flock) against the drop's kicks (90 to 105 s): at Answer Budget 1 the
    /// breakdown's flash level, its flashes' sizes and the hit light are well under the drop's
    /// and under the breakdown's own at 0, while its kick waves keep their strength. Fails if the budget doesn't read
    /// the part, or holds the lead back with the rest.
    @Test func aBreakdownsLoneKickLeadsAndTheLightIsHeldBack() {
        let on = Self.run(1, seconds: 105)
        let off = Self.run(0, seconds: 105)
        func frames(_ run: SongPlanTests.Run, _ span: ClosedRange<Double>) -> [Direction] {
            run.frames.filter { span.contains($0.time) }.map(\.direction)
        }
        let quiet = 63.5...66.5
        let drop = 90.0...105
        func level(_ directions: [Direction]) -> Float { Self.mean(directions.map(\.flash.level)) }
        func flashes(_ directions: [Direction]) -> Float {
            directions.map(\.flash.size).reduce(0, +)
        }
        func light(_ directions: [Direction]) -> Float {
            Self.mean(directions.map { $0.orchestrated[.hitLight] })
        }
        func waves(_ directions: [Direction]) -> [Float] {
            directions.map(\.kickWave).filter { $0 > 0 }
        }
        let (onQuiet, offQuiet) = (frames(on, quiet), frames(off, quiet))
        let onDrop = frames(on, drop)
        // Per second of each window.
        let quietFlashes = flashes(onQuiet) / Float(quiet.upperBound - quiet.lowerBound)
        let dropFlashes = flashes(onDrop) / Float(drop.upperBound - drop.lowerBound)
        #expect(level(onDrop) > 0.3, "\(level(onDrop))")
        #expect(level(onQuiet) < 0.4 * level(onDrop), "\(level(onQuiet)) \(level(onDrop))")
        #expect(quietFlashes < 0.55 * dropFlashes, "\(quietFlashes) \(dropFlashes)")
        #expect(light(onQuiet) < 0.6 * light(onDrop), "\(light(onQuiet)) \(light(onDrop))")
        #expect(light(onQuiet) < 0.6 * light(offQuiet), "\(light(onQuiet)) \(light(offQuiet))")
        let (onWaves, offWaves) = (waves(onQuiet), waves(offQuiet))
        #expect(onWaves.count >= 3 && onWaves.count == offWaves.count, "\(onWaves) \(offWaves)")
        #expect(
            abs(Self.mean(onWaves) - Self.mean(offWaves)) <= 0.05 * Self.mean(offWaves),
            "\(onWaves) \(offWaves)")
        let held = frames(on, 93...105).map(\.budget).max() ?? 1
        #expect(held < 0.05, "the drop holds back \(held)")
    }

    /// In the breakdown exactly one answer, the kick, holds the whole share and every other
    /// is under it; in the drop every share is whole again.
    @Test func exactlyOneAnswerLeadsTheBreakdown() {
        let quiet = Self.run(1, seconds: 66).director.answerBudget
        #expect(quiet.lead == .kick)
        let whole = AnswerBudget.Answer.allCases.filter { quiet.share($0) == 1 }
        #expect(whole == [.kick], "\(quiet.shares)")
        #expect(quiet.share(.light) < 0.3, "\(quiet.shares)")
        let drop = Self.run(1, seconds: 100).director.answerBudget
        #expect(drop.shares.allSatisfy { $0 > 0.97 }, "\(drop.shares)")
    }

    /// The shares ease: a part's energy falling from 1 to 0 and the lead handed from the kick
    /// to a swell move no share by more than a quarter beat's ease a step. Fails if a target is taken
    /// at once.
    @Test func sharesNeverJump() {
        var budget = AnswerBudget()
        let count = AnswerBudget.Answer.allCases.count
        var wants = [Float](repeating: 0, count: count)
        wants[AnswerBudget.Answer.kick.rawValue] = 1
        let most =
            SongCues.share(Self.dt, AnswerBudget.leastEaseSeconds / AnswerBudget.riseShare) + 1e-6
        var last = budget.shares
        for step in 0..<1200 {
            if step == 600 {
                wants[AnswerBudget.Answer.kick.rawValue] = 0
                wants[AnswerBudget.Answer.swell.rawValue] = 0.8
            }
            budget.step(
                energy: step < 300 ? 1 : 0, wants: wants, section: step < 900 ? 0 : 1, lever: 1,
                beat: 0.4, dt: Self.dt)
            for (now, before) in zip(budget.shares, last) {
                #expect(abs(now - before) <= most, "step \(step): \(before) to \(now)")
            }
            last = budget.shares
        }
        #expect(budget.lead == .swell)
    }

    /// A kick the director gives almost no strength starts almost no flash, at any budget: the
    /// flash is as large as its hit, and the budget only takes from it.
    @Test func aKickNearNothingFlashesNearNothing() {
        var flash = FlashTravel()
        flash.follow(seed: 3)
        let frame = flash.step(
            lever: 1, calm: 0, hardness: 0.9, kicked: true, snared: false, hit: 0.007,
            dt: Self.dt)
        #expect(frame.level > 0.7 && frame.size <= 0.007, "\(frame)")
        for lever: Float in [0, 0.5, 1] {
            var budget = AnswerBudget()
            let wants = [Float](repeating: 0, count: AnswerBudget.Answer.allCases.count)
            for _ in 0..<120 {
                budget.step(
                    energy: 0, wants: wants, section: nil, lever: lever, beat: 0.4, dt: Self.dt)
            }
            var direction = Direction(base: TuningValues())
            direction.flash = frame
            budget.apply(to: &direction)
            #expect(direction.flash.size <= 0.007, "\(lever): \(direction.flash)")
        }
    }

    /// The budget after 10 s of a part of `energy`, `loudness` and `drumsLead` at Answer
    /// Budget 1, `sounding` wanting to answer each frame.
    static func settled(
        energy: Float, loudness: Float = 0, drumsLead: Float = 0,
        sounding: [AnswerBudget.Answer] = [.kick]
    ) -> AnswerBudget {
        var budget = AnswerBudget()
        var wants = [Float](repeating: 0, count: AnswerBudget.Answer.allCases.count)
        for answer in sounding { wants[answer.rawValue] = 1 }
        for _ in 0..<600 {
            budget.step(
                energy: energy, wants: wants, section: 0, lever: 1, beat: 0.4, dt: Self.dt,
                loudness: loudness, drumsLead: drumsLead)
        }
        return budget
    }

    /// The kick's flash as the director starts it, through `budget`.
    static func kickFlash(_ budget: AnswerBudget) -> FlashTravel.Frame {
        var direction = Direction(base: TuningValues())
        direction.flash.level = 0.8
        direction.flash.size = 0.6
        budget.apply(to: &direction)
        return direction.flash
    }

    /// Round 9's hard tracks (plan entry 4n): a compressed track's 3 s mix sits near the
    /// bottom of its own range, under one dense peak, so its part reads 0.15 though the mix is
    /// as loud as hard techno; read on its energy alone, every drum but the kick eased to 0.3.
    /// Its loudness with the drums sounding reads it as a driven part: the kick still leads
    /// whole and the rest answer more than in a quiet part, less than in a drop. Fails if the
    /// budget reads the part's energy alone, or opens everything on a loud part.
    @Test func aLoudSteadyPartIsntHeldBackAsQuiet() {
        let energy = IntensityMix.scaled(0.86, lowest: 0.84, highest: 0.97)
        #expect(energy < 0.2 && IntensityMix.absolute(0.86) == 1, "\(energy)")
        let quiet = Self.settled(energy: energy)
        #expect(quiet.share(.snare) < 0.32, "\(quiet.shares)")
        let loud = Self.settled(energy: energy, loudness: 1, sounding: [.kick, .snare])
        #expect(loud.lead == .kick && loud.share(.kick) == 1, "\(loud.shares)")
        #expect(loud.share(.snare) > 0.6 && loud.share(.snare) < 0.9, "\(loud.shares)")
        // A loud part with no drums sounding is no driven part.
        let undriven = Self.settled(energy: energy, loudness: 1, sounding: [.swell])
        #expect(undriven.share(.snare) < 0.32, "\(undriven.shares)")
    }

    /// Easy's intro (round 9: "the kick isn't very obvious ... the most prominent part of this
    /// intro"): a quiet part whose drums' layer is at its usual strength over the bass reads
    /// the drums as its most present thing, and the kick leading it keeps its whole flash,
    /// where it was held to a tenth; with the bass over them it is held back as before. Fails
    /// if the lead's own light is held back with the rest.
    @Test func aPartWithOnlyAKickLetsTheKicksFlashThrough() {
        var map = SongPlanTests.map(
            duration: 120, [SongPlanTests.Part(start: 0, kind: .intro, intensity: 0.05)])
        map.layers = SoundLayers(
            drums: LayerReturnTests.layer(duration: 120) { _ in 0.8 },
            bass: LayerReturnTests.layer(duration: 120) { $0 < 60 ? 0.2 : 0.9 })
        let plan = SongPlan(map: map, families: [], phraseBeats: 16)
        let lead = PartReading.drumsLead(plan: plan, position: 30)
        #expect(lead > 0.99 && PartReading.drumsLead(plan: plan, position: 90) == 0, "\(lead)")
        let energy = PartReading(plan: plan, position: 30, live: 0.5).energy
        let kickAlone = Self.settled(energy: energy, drumsLead: lead)
        #expect(kickAlone.lead == .kick && kickAlone.share(.kick) == 1)
        let flash = Self.kickFlash(kickAlone)
        #expect(abs(flash.level - 0.8) < 0.01 && abs(flash.size - 0.6) < 0.01, "\(flash)")
        #expect(kickAlone.share(.light) < 0.15, "\(kickAlone.shares)")
        let held = Self.kickFlash(Self.settled(energy: energy))
        #expect(held.level < 0.1 && held.size == 0, "\(held)")
    }

    /// Plastikman 2:36 (round 9: "claps come in here and arent really represented"): claps
    /// coming in over the kick take the lead, so their answer has its whole share, and their
    /// throw in the snare's place, which took that share through its lever, isn't held back
    /// again as a snare's. Fails if the kick keeps the lead over a drum coming in, or the
    /// clap's throw is scaled twice.
    @Test func clapsComingInLeadAndAreHeldBackOnce() {
        var budget = Self.settled(energy: 0.1)
        #expect(budget.lead == .kick && budget.share(.tomClap) < 0.32)
        var wants = [Float](repeating: 0, count: AnswerBudget.Answer.allCases.count)
        wants[AnswerBudget.Answer.kick.rawValue] = 1
        wants[AnswerBudget.Answer.tomClap.rawValue] = 0.5
        for _ in 0..<60 {
            budget.step(energy: 0.1, wants: wants, section: 0, lever: 1, beat: 0.4, dt: Self.dt)
        }
        #expect(budget.lead == .tomClap && budget.share(.tomClap) > 0.99, "\(budget.shares)")
        #expect(budget.share(.kick) < 0.5, "\(budget.shares)")
        var base = TuningValues()
        base[.tomClapAnswer] = 1
        #expect(budget.lever(.tomClap, .tomClapAnswer, base) > 0.99)
        func twist(_ tomClapped: Bool) -> Float {
            var direction = Direction(base: TuningValues())
            direction.snareTwist = 0.4
            budget.apply(to: &direction, tomClapped: tomClapped)
            return direction.snareTwist
        }
        #expect(twist(true) == 0.4 && twist(false) < 0.2, "\(twist(true)) \(twist(false))")
        // The clap's hit reaches its own verb: on a track whose clap isn't on light it moves
        // its verb's channel.
        let seed = (UInt32(1)...64).first { DrumVerbs.pairing(seed: $0)[3] != .light } ?? 0
        #expect(!DrumVerbsTests.answer(.clap, seed: seed).moved.isEmpty)
    }

    /// At Answer Budget 0 every share stays 1 exactly and nothing is held back.
    @Test func atZeroNothingIsHeldBack() {
        let budget = Self.run(0, seconds: 66).director.answerBudget
        #expect(budget.shares.allSatisfy { $0 == 1 } && budget.restraint == 0)
    }

    /// In a slow build of music with `power`, a kick well over the steady ones around it keeps most
    /// of its kick, light and flash for its own length, and then the hold is back; the steady ones
    /// stay held, and so does the same kick in quiet music (ADR 0592).
    @Test func aHitWellOverThoseAroundItKeepsItsShare() {
        func shares(hardness: Float) -> (steady: Float, big: Float, after: Float) {
            var budget = AnswerBudget()
            var wants = [Float](repeating: 0, count: AnswerBudget.Answer.allCases.count)
            wants[AnswerBudget.Answer.swell.rawValue] = 1
            budget.big.read(loud: 1, hardness: hardness, drums: 0, calm: 0)
            var seen: (steady: Float, big: Float, after: Float) = (0, 0, 0)
            for frame in 0..<720 {
                var drums = DrumReading.none
                if frame % 30 == 0 { drums.kick = frame == 600 ? 0.8 : 0.3 }
                drums.kickConfidence = 0.4
                budget.big.step(drums: drums, known: 0, cools: false, isOn: true, dt: Self.dt)
                budget.step(
                    energy: 0.1, wants: wants, section: 0, lever: 1, beat: 0.5, dt: Self.dt)
                let least = min(budget.share(.kick), budget.share(.light))
                if frame > 300, frame < 600 { seen.steady = max(seen.steady, least) }
                if frame == 600 { seen.big = least }
                if frame == 629 { seen.after = budget.share(.light) }
            }
            return seen
        }
        let hard = shares(hardness: 0.6)
        #expect(hard.steady < 0.25 && hard.big > 0.8 && hard.after < 0.25, "\(hard)")
        let quiet = shares(hardness: 0.02)
        #expect(quiet.steady < 0.15 && quiet.big < 0.15, "\(quiet)")
    }
}
