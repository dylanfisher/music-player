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
        #expect(quietFlashes < 0.4 * dropFlashes, "\(quietFlashes) \(dropFlashes)")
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

    /// At Answer Budget 0 every share stays 1 exactly and nothing is held back.
    @Test func atZeroNothingIsHeldBack() {
        let budget = Self.run(0, seconds: 66).director.answerBudget
        #expect(budget.shares.allSatisfy { $0 == 1 } && budget.restraint == 0)
    }
}
