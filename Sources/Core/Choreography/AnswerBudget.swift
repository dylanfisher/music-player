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
/// another sounds while it doesn't, and is chosen again at a section's start; a drum coming in
/// takes it (Plastikman's claps). Where the map has the readings' courses (ADR 0504), the lead
/// of a part is instead the one of those sounding, the hats, the acid line and the voice among
/// them, that stands strongest there against its own range over the track; where the part is
/// loud or the drums lead it, the strongest of the drums; one coming in later takes it. A loud
/// part whose drums sound reads as driven however flat the track's range leaves its energy, and
/// where the drums are the most present thing the lead's own flash keeps its light (round 9,
/// ADR 0482). Shares ease over about a beat, rising in a quarter of one, and the restraint over
/// 1.5 s. A slow build before the track's first peak is held further (`QuietBuild`).
/// Answer Budget scales the restraint: at 0 every share is 1 and each answer is as before,
/// bit for bit. Values in, values out.
struct AnswerBudget {
    /// The answers the budget shares out.
    enum Answer: Int, CaseIterable {
        case kick, snare, tomClap, light, outline, crash, swell, acid, pulse, moment, turn
        case entrance, hats, voice, line, bass
    }

    /// The drums, which lead in this order where they sound, and the answers that may lead
    /// where no drum does, the most wanting first. The light and the outline never lead, and the
    /// hats, the voice and a line only by the map's courses (`CourseLeads`), and the bass only while
    /// it leads the parts (`BassLead`).
    static let drums: [Answer] = [.kick, .snare, .tomClap]
    static let textures: [Answer] = [.crash, .swell, .acid, .pulse, .moment, .turn, .entrance]
    /// The share a held-back answer eases to in the quietest part, and the light's, in music with
    /// no power of its own; where it has (`BigHits.power`), `BigHits.floor` and `lightFloor`.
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
    /// The energy a part at its loudest reads as while its drums sound: inside `opens`, so a
    /// loud steady part holds back less than a quiet one and more than a drop.
    static let loudEnergy: Float = 0.5
    /// The loudness with drums in, or how far they are the part's most present thing, from
    /// which only a drum leads by its course.
    static let drumsFirst: Float = 0.5
    /// How far a line that leads whole holds the other answers back, as a quiet part does, in a
    /// part of any energy (ADR 0557).
    static let lineRoom: Float = 0.5

    /// Each answer's share, 0 to 1, by `Answer`'s order.
    private(set) var shares = [Float](repeating: 1, count: Answer.allCases.count)
    /// The answer that keeps its whole share, nil before any has sounded.
    private(set) var lead: Answer?
    /// How much the budget holds back now, eased: Answer Budget where the part is quiet, 0
    /// where it is intense. The panel's marker.
    private(set) var restraint: Float = 0
    /// How far the drums are the part's most present thing, eased like the restraint: the
    /// share of its held-back light the lead drum's flash keeps.
    private(set) var drumsLead: Float = 0
    /// The hold of a slow build on what isn't an answer to a hit.
    var quiet = QuietBuild()
    /// The hits that stand out, which keep their share while they last.
    var big = BigHits()
    private var since = [Float](repeating: .infinity, count: Answer.allCases.count)
    private var section: Int?
    /// The part's answer that had the lead by its claim a step ago.
    private var claimed: Answer?

    func share(_ answer: Answer) -> Float {
        max(shares[answer.rawValue], BigHits.lifted.contains(answer) ? big.lift : 0)
    }

    /// `tune`, the lever of `answer`, from `base` times its share.
    func lever(_ answer: Answer, _ tune: Tune, _ base: TuningValues) -> Float {
        base.float(tune) * share(answer)
    }

    /// Steps `dt` at a beat `beat` long, in a part of `energy` 0 to 1, in map section
    /// `section` (nil with none), each answer wanting `wants` (by `Answer`'s order, 0 for
    /// none), under Answer Budget `lever`. A beat `returns` (the director's burst on a drums
    /// return) hands the kick the lead, whole at once: the kick that follows isn't held back.
    /// `loudness`, 0 to 1, is how loud the part is absolutely where its drums are in, and
    /// `drumsLead` how far they are its most present thing (`PartReading.drumsLead`). An answer
    /// that `leads` (the snare through its barrage, ADR 0501, or the kick over the beat before
    /// the map brings it back, ADR 0504) takes the lead while it does. `courses`, each answer's
    /// strength in the part (`CourseLeads`), nil with none, picks a part's lead. The drums and
    /// the light on their hits are held back no further than one less `entered`, how whole the
    /// drums that just came in are kept (`DrumEntrance.full`), at once; and drums heard as far as
    /// `present` keep `DrumPresence.budgetShare` of their size. A `line` that leads (`LeadPart`)
    /// has the others leave it room, and may lead a loud part over its drums; a `bass` that
    /// leads the parts has them leave it as much. The answer of the part with the most `claim`
    /// (`PartClaims`), nil where none has it, leads while it sounds, but while the drums that just came in are kept whole.
    /// `drumsFirst`, where the parts' claims say, is whether the drums have the most, in place of
    /// the loudness's rule.
    mutating func step(
        energy: Float, wants: [Float], section: Int?, lever: Float, beat: Float, dt: Float,
        returns: Bool = false, loudness: Float = 0, drumsLead: Float = 0, leads: Answer? = nil,
        courses: [Float?]? = nil, entered: Float = 0, present: Float = 0, line: Float = 0,
        bass: Float = 0, claim: Answer? = nil, drumsFirst: Bool? = nil
    ) {
        guard lever > 0 || restraint > 0 || shares.contains(where: { $0 != 1 }) else { return }
        let held = Self.heldBars * Float(Director.barBeats) * beat
        func sounding(_ answer: Answer) -> Bool { since[answer.rawValue] <= held }
        let silent = Answer.allCases.filter { !sounding($0) }
        if dt > 0 {
            for index in since.indices {
                since[index] = wants[index] > Self.leastWant ? 0 : since[index] + dt
            }
        }
        // The beat's return counts as the kick sounding, so it leads and the next frame's
        // choice of lead doesn't take it back.
        if returns, lever > 0 { since[Answer.kick.rawValue] = 0 }
        let strongest = courses.flatMap {
            Self.strongest(
                $0, sounding: sounding,
                drumsFirst: drumsFirst.map { $0 || entered >= 0.5 }
                    ?? (max(loudness, drumsLead) * (1 - line) >= Self.drumsFirst))
        }
        // A lead whose driver falls silent holds until another sounds: a lull's kick leads
        // the beat coming back. A part leads by its claim only while it has it, and what sounds
        // then takes over at once, as a drum does once the drums have the most claim.
        let lapsed =
            claimed != nil && claimed != claim && lead == claimed
            || drumsFirst == true && lead.map(Self.drums.contains) != true
        if section != self.section || lead.map(sounding) != true || lapsed {
            self.section = section
            let sounds =
                strongest ?? Self.drums.first(where: sounding)
                ?? Self.textures.filter(sounding).max { wants[$0.rawValue] < wants[$1.rawValue] }
            lead = sounds ?? lead
        }
        // The part's strongest reading leads from where it comes in, as a line a few bars late.
        if let strongest, silent.contains(strongest) { lead = strongest }
        // A drum coming in after bars without it is what the ear follows: it leads.
        if let entered = Self.drums.first(where: { silent.contains($0) && sounding($0) }) {
            lead = entered
        }
        claimed = claim.flatMap { lever > 0 && entered < 0.5 && sounding($0) ? $0 : nil }
        if let claimed { lead = claimed }
        if let leads, lever > 0 { (lead, since[leads.rawValue]) = (leads, 0) }
        if returns, lever > 0 { shares[Answer.kick.rawValue] = 1 }
        let seconds = max(beat, Self.leastEaseSeconds)
        // A loud, steady track sits near the bottom of its own range, so its parts' energy
        // reads quiet (0.01 to 0.14 on round 9's hard tracks); its loudness says otherwise.
        let loud = Self.drums.contains(where: sounding) ? Self.loudEnergy * loudness : 0
        let sooner = BigHits.sooner * big.power
        let open = TrackCharacter.smooth(max(energy, loud) + sooner, Self.opens)
        let restraintShare = SongCues.share(dt, Self.restraintSeconds)
        restraint +=
            (lever * max(1 - open, Self.lineRoom * max(line, bass)) - restraint) * restraintShare
        self.drumsLead += (drumsLead - self.drumsLead) * restraintShare
        for answer in Answer.allCases {
            let isDrum = Self.drums.contains(answer)
            let least = big.opened(Self.floor, to: BigHits.floor)
            let floor =
                answer == .light || answer == .hats
                ? big.opened(Self.lightFloor, to: BigHits.lightFloor)
                : isDrum ? max(least, DrumPresence.budgetShare * present) : least
            let opened = isDrum || answer == .light ? entered : 0
            let target = answer == lead ? 1 : 1 - restraint * (1 - opened) * (1 - floor)
            let share = max(shares[answer.rawValue], lever > 0 ? opened : 0)
            shares[answer.rawValue] = share
            let ease = SongCues.share(dt, target > share ? seconds / Self.riseShare : seconds)
            shares[answer.rawValue] += (target - share) * ease
        }
    }

    /// The answer that stands highest by `courses`, by `Answer`'s order, of those `sounding`,
    /// of the drums alone with `drumsFirst` where one sounds; nil where none that sounds has
    /// one.
    static func strongest(
        _ courses: [Float?], sounding: (Answer) -> Bool, drumsFirst: Bool
    ) -> Answer? {
        let heard = CourseLeads.answers.filter { courses[$0.rawValue] != nil && sounding($0) }
        let drums = drumsFirst ? heard.filter(drums.contains) : []
        var best: (answer: Answer, strength: Float)?
        for answer in drums.isEmpty ? heard : drums {
            let strength = courses[answer.rawValue]!
            if strength > best?.strength ?? -1 { best = (answer, strength) }
        }
        return best?.answer
    }

    /// The shares on `direction`'s answers that are already decided this frame: the kick's
    /// wave, size and forces, the snare's throw, the light on a hit and the bound's outline.
    /// The analysis's answers take theirs through their levers (`lever`), as a tom's or a
    /// clap's throw in the snare's place, `tomClapped`, has.
    func apply(to direction: inout Direction, tomClapped: Bool = false) {
        guard shares.contains(where: { $0 != 1 }) else { return }
        // The kick's throw, push and thump, and the snare's, are their sizes times their rows.
        direction.kickWave *= share(.kick)
        direction.kick *= share(.kick)
        if !tomClapped { direction.snareTwist *= share(.snare) }
        let light = share(.light)
        direction.orchestrated[.hitLight] = MomentAnswer.scaled(
            direction.orchestrated[.hitLight], light, in: .hitLight)
        direction.hatSparkle *= share(.hats)
        // The lead drum's own flash keeps its light as far as the drums lead the part, and any
        // drum's while another part leads by its claim, so a loud kick is seen under a voice.
        let flashLeads =
            lead == (direction.flash.fromSnare ? .snare : .kick) || claimed != nil
        let flash = flashLeads ? light + (1 - light) * drumsLead : light
        direction.flash.level *= flash
        direction.flash.size *= flash
        if flash < 1, direction.flash.size < Self.leastFlash { direction.flash.size = 0 }
        // Drawn out along the tunnel's walls, the outline is the form's room, not an answer.
        let outline = share(.outline)
        direction.body.outline.amount *= outline + (1 - outline) * direction.body.outline.walls
    }
}

extension Director {
    /// Steps the budget of answers (`AnswerBudget`) at the map's `position`, nil with none,
    /// on what answered this frame, and gives `direction`'s decided answers their shares.
    /// Last of the answers, so it reads them all. Out of line, so `step`'s frame stays small.
    @inline(never) mutating func stepBudget(
        _ direction: inout Direction, at position: Double?, _ base: TuningValues, _ dt: Float
    ) {
        let part = PartReading(plan: plan, position: position, live: intensity.value)
        heardKick.presence.part = part.drums
        var wants = [Float](repeating: 0, count: AnswerBudget.Answer.allCases.count)
        func want(_ answer: AnswerBudget.Answer, _ value: Float) { wants[answer.rawValue] = value }
        want(.kick, heardKick.hearing || direction.kickWave > 0 ? 1 : 0)
        want(.snare, direction.snareTwist != 0 ? 1 : 0)
        // The marker is the answer's size, its share in it: a held-back clap still sounds.
        want(.tomClap, direction.tomClap / max(answerBudget.share(.tomClap), AnswerBudget.floor))
        want(.crash, direction.crash)
        want(.swell, direction.swell)
        want(.acid, direction.answers.y)
        want(.pulse, direction.answers.x)
        want(.moment, direction.moment)
        want(.turn, direction.sectionTurn)
        want(.entrance, direction.instrumentEntrance)
        want(.hats, direction.hatSparkle)
        want(.voice, base.float(.voiceFigure) > 0 ? voice.weight : 0)
        want(.line, leadPart.leading >= LeadPart.leastLead ? leadPart.frame.hold : 0)
        want(.bass, bassLead.leads ? 1 : 0)
        // The map knows the kick's return, so its first hit is already whole (ADR 0504).
        let kickReturns =
            position.map { at in
                plan?.kick.returns(after: at, within: Double(clock.beatSeconds)) == true
            } == true
        let section = position.flatMap { position in plan.map { $0.map.section(at: position) } }
        let quiet = answerBudget.quiet
        answerBudget.step(
            energy: quiet.energy(
                part.energy, live: intensity.value, isMapped: position != nil), wants: wants,
            section: section, lever: base.float(.answerBudget),
            beat: clock.beatSeconds, dt: dt, returns: direction.burst > 0,
            loudness: (1 - quiet.hold) * part.drums
                * PartReading.loudness(plan: plan, position: position, live: intensity.loudness),
            drumsLead: PartReading.drumsLead(plan: plan, position: position),
            leads: heardSnare.barrage.isRunning ? .snare : kickReturns ? .kick : nil,
            courses: section.flatMap { plan?.courseLeads?[$0] },
            entered: base.float(.entranceAnswer) * entranceAnswer.kit.full,
            present: base.float(.drumPresence) * heardKick.presence.heard,
            line: leadPart.leading
                * (1 - (1 - LeadPart.voiceBudget) * min(voiceLeads, 1)),
            bass: bassLead.room, claim: bassLead.leads ? .bass : partLeads.answer,
            drumsFirst: partLeads.part.map { $0 == .drums })
        let hits = heardSnare.verbs.hits
        answerBudget.apply(to: &direction, tomClapped: hits.tom > 0 || hits.clap > 0)
        direction.budget = answerBudget.restraint
    }
}
