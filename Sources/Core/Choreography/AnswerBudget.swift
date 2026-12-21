import Foundation

/// A budget of answers per part (ADR 0482, plan entry 4). The owner, round 7, with every new
/// lever at 1: "this scene should be a little bit more focused"; at Wormhole 0:37, a lone kick
/// in a buildup, the flash, the hit light and the kick's throw all answered at once. Each
/// frame the part's energy (`PartReading`) sets how much of the answers the part can carry:
/// in a buildup or a quiet part one lead answer keeps its whole share and the rest ease back
/// toward a floor, the light on a hit (the flash, the hit light, the hats' sparkle)
/// toward a lower one; in a drop or an intense main part every answer keeps its share. The
/// lead is what the part's music has (rule 12): the kick while kicks sound, else the snare,
/// else the toms and claps, else the analysis's answer most wanting now; it holds until
/// another sounds while it doesn't, and is chosen again at a section's start. Shares ease over about a beat,
/// rising in a quarter of one, and the restraint over 1.5 s.
/// Answer Budget scales the restraint: at 0 every share is 1 and each answer is as before,
/// bit for bit. Values in, values out.
struct AnswerBudget {
    /// The answers the budget shares out.
    enum Answer: Int, CaseIterable {
        case kick, snare, tomClap, light, outline, crash, swell, acid, pulse, moment, turn
        case entrance
    }

    /// The drums, which lead in this order where they sound, and the answers that may lead
    /// where no drum does, the most wanting first. The light and the outline never lead.
    static let drums: [Answer] = [.kick, .snare, .tomClap]
    static let textures: [Answer] = [.crash, .swell, .acid, .pulse, .moment, .turn, .entrance]
    /// The share a held-back answer eases to in the quietest part, and the light's.
    static let floor: Float = 0.3
    static let lightFloor: Float = 0.1
    /// The part's energy over which the budget opens from the floors to every answer whole:
    /// the range the part counts as driven over.
    static let opens = PartReading.drivenRange
    /// The bars a driver counts as sounding after it last wanted to answer.
    static let heldBars: Float = 2
    /// What an answer must want to count as sounding.
    static let leastWant: Float = 0.05
    /// The shortest ease, in seconds, so a fast beat doesn't jump the shares; a share rising
    /// to the lead's takes a quarter of it, so a beat coming back hits within the beat.
    static let leastEaseSeconds: Float = 0.5
    static let riseShare: Float = 4
    /// The seconds the restraint eases over: a part's energy changes over bars.
    static let restraintSeconds: Float = 1.5
    /// The size under which a held-back flash isn't started at all: rare in a buildup.
    static let leastFlash: Float = 0.1

    /// Each answer's share, 0 to 1, by `Answer`'s order.
    private(set) var shares = [Float](repeating: 1, count: Answer.allCases.count)
    /// The answer that keeps its whole share, nil before any has sounded.
    private(set) var lead: Answer?
    /// How much the budget holds back now, eased: Answer Budget where the part is quiet, 0
    /// where it is intense. The panel's marker.
    private(set) var restraint: Float = 0
    private var since = [Float](repeating: .infinity, count: Answer.allCases.count)
    private var section: Int?

    func share(_ answer: Answer) -> Float { shares[answer.rawValue] }

    /// `tune`, the lever of `answer`, from `base` times its share.
    func lever(_ answer: Answer, _ tune: Tune, _ base: TuningValues) -> Float {
        base.float(tune) * share(answer)
    }

    /// Steps `dt` at a beat `beat` long, in a part of `energy` 0 to 1, in map section
    /// `section` (nil with none), each answer wanting `wants` (by `Answer`'s order, 0 for
    /// none), under Answer Budget `lever`. A beat `returns` (the director's burst on a drums
    /// return) hands the kick the lead, whole at once: the kick that follows isn't held back.
    mutating func step(
        energy: Float, wants: [Float], section: Int?, lever: Float, beat: Float, dt: Float,
        returns: Bool = false
    ) {
        guard lever > 0 || restraint > 0 || shares.contains(where: { $0 != 1 }) else { return }
        if dt > 0 {
            for index in since.indices {
                since[index] = wants[index] > Self.leastWant ? 0 : since[index] + dt
            }
        }
        // The beat's return counts as the kick sounding, so it leads and the next frame's
        // choice of lead doesn't take it back.
        if returns, lever > 0 { since[Answer.kick.rawValue] = 0 }
        let held = Self.heldBars * Float(Director.barBeats) * beat
        func sounding(_ answer: Answer) -> Bool { since[answer.rawValue] <= held }
        // A lead whose driver falls silent holds until another sounds: a lull's kick leads
        // the beat coming back.
        if section != self.section || lead.map(sounding) != true {
            self.section = section
            let sounds =
                Self.drums.first(where: sounding)
                ?? Self.textures.filter(sounding).max { wants[$0.rawValue] < wants[$1.rawValue] }
            lead = sounds ?? lead
        }
        if returns, lever > 0 { shares[Answer.kick.rawValue] = 1 }
        let seconds = max(beat, Self.leastEaseSeconds)
        let open = TrackCharacter.smooth(energy, Self.opens)
        restraint += (lever * (1 - open) - restraint) * SongCues.share(dt, Self.restraintSeconds)
        for answer in Answer.allCases {
            let floor = answer == .light ? Self.lightFloor : Self.floor
            let target = answer == lead ? 1 : 1 - restraint * (1 - floor)
            let share = shares[answer.rawValue]
            let ease = SongCues.share(dt, target > share ? seconds / Self.riseShare : seconds)
            shares[answer.rawValue] += (target - share) * ease
        }
    }

    /// The shares on `direction`'s answers that are already decided this frame: the kick's
    /// wave, size and forces, the snare's throw, the light on a hit and the bound's outline.
    /// The analysis's answers take theirs through their levers (`lever`).
    func apply(to direction: inout Direction) {
        guard shares.contains(where: { $0 != 1 }) else { return }
        // The kick's throw, push and thump, and the snare's, are their sizes times their rows.
        direction.kickWave *= share(.kick)
        direction.kick *= share(.kick)
        direction.snareTwist *= share(.snare)
        let light = share(.light)
        direction.orchestrated[.hitLight] = MomentAnswer.scaled(
            direction.orchestrated[.hitLight], light, in: .hitLight)
        direction.hatSparkle *= light
        direction.flash.level *= light
        direction.flash.size *= light
        if light < 1, direction.flash.size < Self.leastFlash { direction.flash.size = 0 }
        direction.body.outline.amount *= share(.outline)
    }
}

extension Director {
    /// Steps the budget of answers (`AnswerBudget`) at the map's `position`, nil with none,
    /// on what answered this frame, and gives `direction`'s decided answers their shares.
    /// Last of the answers, so it reads them all. Out of line, so `step`'s frame stays small.
    @inline(never) mutating func stepBudget(
        _ direction: inout Direction, at position: Double?, _ base: TuningValues, _ dt: Float
    ) {
        let energy = PartReading(plan: plan, position: position, live: intensity.value).energy
        var wants = [Float](repeating: 0, count: AnswerBudget.Answer.allCases.count)
        func want(_ answer: AnswerBudget.Answer, _ value: Float) { wants[answer.rawValue] = value }
        want(.kick, heardKick.hearing || direction.kickWave > 0 ? 1 : 0)
        want(.snare, direction.snareTwist != 0 ? 1 : 0)
        want(.tomClap, direction.tomClap)
        want(.crash, direction.crash)
        want(.swell, direction.swell)
        want(.acid, direction.answers.y)
        want(.pulse, direction.answers.x)
        want(.moment, direction.moment)
        want(.turn, direction.sectionTurn)
        want(.entrance, direction.instrumentEntrance)
        let section = position.flatMap { position in plan.map { $0.map.section(at: position) } }
        answerBudget.step(
            energy: energy, wants: wants, section: section, lever: base.float(.answerBudget),
            beat: clock.beatSeconds, dt: dt,
            returns: direction.burst > 0)
        answerBudget.apply(to: &direction)
        direction.budget = answerBudget.restraint
    }
}
