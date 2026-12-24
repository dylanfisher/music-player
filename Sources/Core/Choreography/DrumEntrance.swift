import Analysis

/// The drums coming in (ADR 0479's amendment, plan entry 4r). The owner, round 10, on Around
/// The World at 0:34, where the map has one main section and no drop: "miss this little drop
/// where the drums kick in". The kit is the kick with the hats, the snare or the toms and
/// claps. `KickPattern` hears the kick alone, so a kick that plays through an intro has no
/// return where the rest join it; and an entrance beside a layer event is left to that, which
/// is a kick wave at most.
///
/// Where the kit comes in after `awayBars` without it, it is answered as a small drop on its
/// beat. Known ahead from the map, the body draws in and dims a little over the last
/// `leadBeats`; on the beat it is let go and thrown (`BuildRelease`), each particle outward by
/// its own strength, a flash runs from the kick's place, the body swells, the edge is hard for a
/// bar and the drums' own answers are whole for `fullBars`; and the look changes over
/// `lookBeats`, on a section's start in place of the section's own slow change, or after long
/// enough away. It is larger the longer the kit was away, in bars or in seconds, since a tempo
/// read at half time halves the bars, and on hard music with drops; always under a whole drop's,
/// and never within `apartBars` of the last. With the map it is read from the drums' courses
/// when the plan is laid; with none, or a map without them, it is heard, some beats late. No
/// burst and no camera move of its own. It carries the answer to the music coming back after a
/// breakdown too (`Comeback`). Under Entrance Answer; at 0 nothing changes. Values in,
/// values out.
struct DrumEntrance {
    /// The kit coming in: its beat, and the bars and seconds it was away; or the music coming
    /// back after a breakdown, `comeback`, with no bars away where no kit comes in with it.
    struct Entrance: Equatable {
        var seconds: Double
        var away: Float
        var awaySeconds: Float
        var comeback: Comeback? = nil

        /// 0 to 1 from the shortest absence to a whole one's, by the bars or the seconds,
        /// whichever says it was longer.
        var long: Float {
            func share(_ value: Float, _ range: ClosedRange<Float>) -> Float {
                min(max((value - range.lowerBound) / (range.upperBound - range.lowerBound), 0), 1)
            }
            return max(share(away, longBars), share(awaySeconds, longSeconds))
        }

        /// 0 to 1, larger the longer it was away; 0 with no kit.
        var size: Float { away > 0 ? leastSize + (1 - leastSize) * long : 0 }
    }

    /// The bars the kit must have been away; or, for a tempo read at half time, so many fewer
    /// where they last `awaySeconds`.
    static let awayBars: Float = 4
    static let slowBars: Float = 2
    static let awaySeconds: Float = 7
    /// The bars and the seconds away from the least entrance to a whole one.
    static let longBars: ClosedRange<Float> = 4...16
    static let longSeconds: ClosedRange<Float> = 7...24
    static let leastSize: Float = 0.7
    /// A whole entrance's throw, a share of a drop's, on hard music with drops; other music's is
    /// `SongPlan.lesserSize`. And the hardness times the drops over which it goes from one to
    /// the other.
    static let mostThrow: Float = 0.9
    static let punches: ClosedRange<Float> = 0.2...0.6
    /// The bars from one entrance to the next.
    static let apartBars: Float = 16
    /// The bars the kit must hold, and the gap in it that is only a missed bar or a fill's.
    static let heldBars = 4
    static let gapBars = 2
    /// The share of their usual hits the kick and another drum must both reach.
    static let inShare: Float = 0.4
    /// How long away (`Entrance.long`) the look changes from where no section starts, about 7
    /// bars or 10 s; the beats it changes over; and the beats before it no other change starts
    /// in, which would be too young to follow.
    static let lookLong: Float = 0.2
    static let lookBeats: Float = 2
    static let clearBeats = Director.shapeFloorBeats
    /// The beats the body draws in and dims over before an entrance the map gives, how far into
    /// a build a whole one draws it, the light it takes away, and the beats it follows over; it
    /// lets go over the build's own release (`DropLeadIn.releaseBeats`).
    static let leadBeats: Float = 4
    static let leadBuild: Float = 0.12
    static let leadDim: Float = 0.35
    static let leadEaseBeats: Float = 0.5
    /// The bars the drums' own answers stay whole, and let go over; the least the director's
    /// kick is meanwhile, a share of the throw; and the beats after the entrance's flash in
    /// which the first kick starts none of its own.
    static let fullBars: Float = 2
    static let fullOutBars: Float = 2
    static let kickFloor: Float = 0.9
    static let flashBeats: Float = 0.5
    /// The edge's hold: the beats it comes in over, and the bars it holds and lets go over.
    static let edgeInBeats: Float = 0.5
    static let edgeBars: Float = 1
    static let edgeOutBars: Float = 2
    /// Heard: the kicks a beat apart, and the other drums' hits among them, that make a kit;
    /// and the beats between two kicks that count as one.
    static let liveKicks = 3
    static let liveHits = 2
    static let beatApart: ClosedRange<Float> = 0.8...1.25

    /// The throw let go at an entrance, over the drop's own release's beats.
    private var thrown = BuildRelease()
    /// Bars since the last entrance.
    private var since = Float.infinity
    private var last: Double?
    /// The entrance the map's position crossed this step; whether its plan has the drums'
    /// courses; and whether the look waits for an entrance that will change it.
    private(set) var crossing: Entrance?
    /// The entrance to answer: the one crossed, and for a beat a comeback the director was
    /// idle at, whose music is still to sound.
    private(set) var due: Entrance?
    private var lateBeats: Float = 0
    private(set) var isPlanned = false
    private(set) var holdsLook = false
    /// The bars left for which the look on screen is kept after an entrance that plays on it.
    private var keepsFor: Float = 0
    /// The section whose look came due while the look waited, which the entrance changes to.
    var owed: Int?
    /// The size of the last entrance, a kit's its throw, 0 to 1, and whether it did this step.
    private(set) var thrownSize: Float = 0
    private(set) var struck = false
    /// How far the body is drawn in before an entrance, 0 to 1, eased.
    private(set) var lead = Director.Eased(0)
    /// How far into its build a coming comeback is, up to its size times
    /// `SongPlan.lesserSize`, which the director's build follows as it does a drop's.
    private(set) var gathering: Float = 0
    /// Whether the last answer was a comeback's, and how firmly it holds the edge: a kit whole,
    /// a comeback less on calm music.
    private var isBack = false
    private var firmness: Float = 1

    // Heard, in bars: since the last kick and other drum, without the kit, and without it when
    // it seemed to start, with the bars since.
    private var sinceKick = Float.infinity
    private var sinceHit = Float.infinity
    private var away: Float = 0
    private var starting: (away: Float, bars: Float)?
    private var kicks = 0
    private var hits = 0
    private var trackSeconds: Float = 0

    /// How hard the edge is held now, 0 to 1.
    var edge: Float {
        guard since < Self.edgeBars + Self.edgeOutBars else { return 0 }
        let bar = Float(Director.barBeats)
        return firmness * TrackCharacter.smooth(since * bar, 0...Self.edgeInBeats)
            * (1
                - TrackCharacter.smooth(
                    since, Self.edgeBars...(Self.edgeBars + Self.edgeOutBars)))
    }

    /// How whole the drums' own answers are kept, 0 to 1.
    var full: Float {
        1 - TrackCharacter.smooth(since, Self.fullBars...(Self.fullBars + Self.fullOutBars))
    }

    /// Whether a comeback let go within the bar, and the build before it with it.
    var letsGo: Bool { isBack && since < 1 }

    /// Whether the entrance's flash is still the first kick's.
    var flashes: Bool { since * Float(Director.barBeats) < Self.flashBeats }

    /// A whole entrance's throw on a track of `traits`.
    static func most(_ traits: TrackCharacter.Traits) -> Float {
        SongPlan.lesserSize + (mostThrow - SongPlan.lesserSize)
            * TrackCharacter.smooth(traits.hardness * traits.drops, punches)
    }

    /// Whether `bars` without the kit, `seconds` long, are enough for its return to be one.
    static func isAway(bars: Float, seconds: Float) -> Bool {
        bars >= awayBars || bars >= slowBars && seconds >= awaySeconds
    }

    /// The entrances of `map`'s kit, each on the bar nearest it, none within a bar of a planned
    /// event in `events`, which answers the same moment; nil with no course of the kick or of
    /// any other drum.
    static func entrances(in map: SongMap, events: [SongPlan.Event]) -> [Entrance]? {
        guard let deep = map.deep, let kick = deep.kick else { return nil }
        let others = [deep.hats, deep.snare, deep.tomClap].compactMap { $0 }
        let bars = SectionTurns.bars(of: map)
        guard !others.isEmpty, bars.count > heldBars else { return nil }
        let count = SoundLayers.secondCount(durationSeconds: map.durationSeconds)
        func share(_ course: Course, _ second: Int) -> Float {
            course.middle > 0 ? course.value(at: Double(second)) / course.middle : 0
        }
        let kit = (0..<count).map { second in
            min(share(kick, second), others.map { share($0, second) }.max()!)
        }
        /// The bar nearest where the kit crosses the line between the second before and this.
        func bar(crossing second: Int) -> Int {
            guard second > 0 else { return 0 }
            guard second < count else { return bars.count }
            let (before, after) = (kit[second - 1], kit[second])
            let at = Double(second) - 0.5 + Double((before - inShare) / (before - after))
            return bars.indices.min { abs(bars[$0] - at) < abs(bars[$1] - at) }!
        }
        var runs: [(start: Int, end: Int)] = []
        var from: Int?
        for second in 0...count {
            let isIn = second < count && kit[second] >= inShare
            if isIn, from == nil { from = second }
            guard !isIn, let first = from else { continue }
            from = nil
            let (start, end) = (bar(crossing: first), bar(crossing: second))
            if let last = runs.last, start - last.end < gapBars {
                runs[runs.count - 1].end = end
            } else {
                runs.append((start, end))
            }
        }
        runs = runs.filter { $0.end - $0.start >= heldBars }
        let barSeconds = (bars.last! - bars.first!) / Double(bars.count - 1)
        var entrances: [Entrance] = []
        for (index, run) in runs.enumerated() where run.start < bars.count {
            let gone = run.start - (index == 0 ? 0 : runs[index - 1].end)
            let seconds = bars[run.start]
            let goneSeconds = Float(Double(gone) * barSeconds)
            guard isAway(bars: Float(gone), seconds: goneSeconds),
                !events.contains(where: { abs($0.seconds - seconds) <= barSeconds }),
                entrances.last.map({ seconds - $0.seconds >= Double(apartBars) * barSeconds })
                    ?? true
            else { continue }
            entrances.append(
                Entrance(seconds: seconds, away: Float(gone), awaySeconds: goneSeconds))
        }
        return entrances
    }

    /// The entrance the map's `position` crossed this step, none where it jumped.
    mutating func crossed(_ entrances: [Entrance], at position: Double?) -> Entrance? {
        defer { last = position }
        guard let last, let position, position > last,
            position - last <= SongPlan.jumpSeconds
        else { return nil }
        return entrances.first { $0.seconds > last && $0.seconds <= position }
    }

    /// Follows the map's `position`, nil with none, among `entrances`, whose kits `isMapped`
    /// says the drums' courses gave, at beats `beat` seconds long: which it crossed, how far the
    /// body draws in for the next, whole at `most`, or for a comeback over `buildBeats` as for
    /// a drop, and whether the look waits for the next, which `changes` says of one. At a
    /// `lever` of 0 nothing is drawn in and nothing waits.
    mutating func follow(
        _ entrances: [Entrance], isMapped: Bool, at position: Double?, lever: Float, most: Float,
        buildBeats: Float, beat: Float, dt: Float, changes: (Entrance) -> Bool
    ) {
        if let last, position.map({ abs($0 - last) > SongPlan.jumpSeconds }) ?? true {
            (owed, due, keepsFor) = (nil, nil, 0)
        }
        isPlanned = position != nil && isMapped
        crossing = crossed(entrances, at: position)
        lateBeats = crossing == nil ? lateBeats + dt / beat : 0
        if crossing != nil || due?.comeback == nil || lateBeats > 1 { due = crossing }
        struck = false
        if crossing?.comeback?.keepsLook == true, lever > 0 { keepsFor = Comeback.keepBars }
        (holdsLook, lead.target, gathering) = (keepsFor > 0, 0, 0)
        keepsFor = max(keepsFor - dt / (beat * Float(Director.barBeats)), 0)
        let next = position.flatMap { at in entrances.first { $0.seconds > at } }
        if lever > 0, let position, let coming = crossing ?? next,
            isFree || coming.comeback != nil
        {
            let beats = Float(coming.seconds - position) / beat
            holdsLook = holdsLook || beats <= Self.clearBeats && changes(coming)
            if let back = coming.comeback {
                let into = min(max(1 - beats / buildBeats, 0), 1)
                gathering = crossing == nil ? lever * SongPlan.lesserSize * back.size * into : 0
            } else if crossing == nil, beats < Self.leadBeats {
                let into = TrackCharacter.smooth(Self.leadBeats - beats, 0...Self.leadBeats)
                lead.target = most * coming.size * into
            }
        }
        let beats = lead.target > lead.value ? Self.leadEaseBeats : DropLeadIn.releaseBeats
        lead.step(SongCues.share(dt, beats * beat))
        if lead.target == 0, lead.value < 1e-4 { lead.value = 0 }
    }

    /// Hears `drums` for `dt` at beats `beat` seconds long, `trackSeconds` into the track, and
    /// returns an entrance on the kick that makes a kit of them after `awayBars` without one.
    /// One missed bar isn't away, and hits with no kick a beat apart, a fill, are no kit.
    mutating func hear(
        _ drums: DrumReading, trackSeconds: Float, beat: Float, dt: Float
    ) -> Entrance? {
        if trackSeconds < self.trackSeconds {
            (sinceKick, sinceHit, away, starting) = (.infinity, .infinity, 0, nil)
        }
        self.trackSeconds = trackSeconds
        guard dt > 0 else { return nil }
        let bar = Float(Director.barBeats)
        let bars = dt / (beat * bar)
        sinceKick += bars
        sinceHit += bars
        let hit = max(
            drums.snare > 0 ? drums.snareConfidence : 0, drums.hat > 0 ? drums.hatConfidence : 0)
        if hit >= DrumReading.heard {
            sinceHit = 0
            hits += 1
        }
        let gap = sinceKick * bar
        // The refractory: a reading held over two steps is one kick.
        let kicked =
            drums.kick > 0 && drums.kickConfidence >= DrumReading.heard
            && gap >= Self.beatApart.lowerBound / 2
        if kicked {
            if !Self.beatApart.contains(gap) { (kicks, hits) = (0, 0) }
            kicks += 1
            sinceKick = 0
        }
        guard max(sinceKick, sinceHit) < Float(Self.gapBars) else {
            // Away since the last of what is missing, or the track's start.
            let gone = max(sinceKick, sinceHit)
            away = away > 0 || !gone.isFinite ? away + bars : gone
            starting = nil
            return nil
        }
        // Drums sound: the first bars may be the kit's start.
        if away > 0 { starting = (away, 0) }
        away = 0
        guard let start = starting else { return nil }
        starting = start.bars > Float(Self.gapBars) ? nil : (start.away, start.bars + bars)
        guard kicked, kicks >= Self.liveKicks, hits >= Self.liveHits else { return nil }
        starting = nil
        let seconds = start.away * bar * beat
        return Self.isAway(bars: start.away, seconds: seconds)
            ? Entrance(
                seconds: Double(trackSeconds), away: start.away, awaySeconds: seconds) : nil
    }

    /// Whether an entrance may start: `apartBars` after the last.
    var isFree: Bool { since >= Self.apartBars }

    /// Lets go an entrance of `size` that throws `gathered`, or as much where nil.
    mutating func start(size: Float, throwing gathered: Float? = nil, firmness: Float = 1) {
        thrown.start(gathered: gathered ?? size)
        (since, thrownSize, struck, due) = (0, size, true, nil)
        (isBack, self.firmness) = (gathered != nil, firmness)
    }

    /// Moves on `dt` and returns the throw now, 0 to the last's size.
    mutating func step(dt: Float, beat: Float) -> Float {
        since += dt / (beat * Float(Director.barBeats))
        return thrown.step(dt: dt, beat: beat)
    }
}

extension Director {
    /// Follows the plan's drums at the map's `position` (`DrumEntrance.follow`), first of the
    /// frame, so a section's change of look on the entrance's beat already waits for it.
    @inline(never) mutating func followDrums(
        at position: Double?, base: TuningValues, beat: Float, dt: Float
    ) {
        let span = Double(DrumEntrance.clearBeats * beat)
        let bar = Double(Float(Self.barBeats) * beat)
        entranceAnswer.kit.follow(
            plan?.entering ?? [], isMapped: plan?.kits != nil, at: position,
            lever: base.float(.entranceAnswer), most: DrumEntrance.most(character.traits),
            buildBeats: max(base.float(.planLead), 1), beat: beat, dt: dt
        ) { [plan, calm = character.traits.calm] entrance in
            // Calm music's look changes slowly, with its section.
            if entrance.comeback != nil { return calm < LookDirector.calmLooks }
            return entrance.long >= DrumEntrance.lookLong
                || plan?.sectionLook(from: entrance.seconds - span, to: entrance.seconds + bar)
                    != nil
        }
    }

    /// Starts the answer to the drums coming in (`DrumEntrance`), crossed on the map or heard
    /// in `features`, before the drums' own answers, so the first kick is already whole. Not
    /// beside a burst nor while a build prepares one (rule 8). Its lever is Entrance Answer
    /// whole: the budget holds back answers in the quiet before the drums, which this ends.
    @inline(never) mutating func startDrums(
        _ direction: inout Direction, _ features: LiveFeatures, _ base: TuningValues, _ dt: Float
    ) {
        let beat = clock.beatSeconds
        let heard = entranceAnswer.kit.hear(
            features.isTapped ? features.drums : .none, trackSeconds: trackSeconds, beat: beat,
            dt: isIdle ? 0 : dt)
        let lever = base.float(.entranceAnswer)
        let kit = entranceAnswer.kit
        if lever > 0, let entered = kit.due, let back = entered.comeback, !isIdle,
            !(direction.burst > 0 || direction.comet > 0),
            sinceBurst >= CameraCuts.afterBurstBeats * beat
        {
            // The build this ends is the comeback's own, so it doesn't hold it as the cadence's.
            answerComeback(back, entered, &direction, base)
        } else if lever > 0, let entered = kit.isPlanned ? kit.crossing : heard,
            entered.comeback == nil, kit.isFree, !isIdle, !holdsCadence(direction)
        {
            let size = DrumEntrance.most(character.traits) * entered.size
            entranceAnswer.kit.start(size: size)
            swellAim = max(swellAim, lever * size * base.float(.arrivalSwell))
            let changes = changeForDrums(entered, base: base)
            note(
                String(
                    format: "drums in after %.0f bars, %.0f s, throw %.2f%@", entered.away,
                    entered.awaySeconds, size, changes ? ", a new look" : ""))
        } else if let owed = kit.owed, !(isIdle && kit.due?.comeback != nil),
            kit.crossing.map({ $0.comeback?.keepsLook != true }) ?? !kit.holdsLook
        {
            // The entrance the section's look waited for didn't answer.
            changeOwed(owed, over: 2 * Float(Self.barBeats) * beat, base: base, quick: false)
        }
        let whole = lever * entranceAnswer.kit.full * (1 - shown.calm)
        guard whole > 0 else { return }
        direction.kick = max(
            direction.kick, whole * DrumEntrance.kickFloor * entranceAnswer.kit.thrownSize)
    }

    /// Answers the music coming back, `back`, with the drums of `entered` where they come in
    /// with it (`Comeback`): the larger of the two lets the body out and sizes the flash.
    private mutating func answerComeback(
        _ back: Comeback, _ entered: DrumEntrance.Entrance, _ direction: inout Direction,
        _ base: TuningValues
    ) {
        let lever = base.float(.entranceAnswer)
        let kit = DrumEntrance.most(character.traits) * entered.size
        let thrown = max(Comeback.letOut * max(wound.value, release.held), kit)
        entranceAnswer.kit.start(
            size: max(back.size, kit), throwing: thrown, firmness: 1 - shown.calm)
        swellAim = max(swellAim, lever * back.size * base.float(.arrivalSwell))
        let changes =
            !back.keepsLook && character.traits.calm < LookDirector.calmLooks
            && changeForDrums(entered, base: base)
        burstBack(back, &direction, lever: lever)
        note(
            String(
                format: "back with a rise, size %.2f, throw %.2f%@", back.size, thrown,
                changes ? ", a new look" : ""))
    }

    /// The change of look on the drums' beat: the look of the section whose change waited for
    /// it or comes within the bar, else after long enough away a new one. False where the look
    /// showing is too young or hidden.
    private mutating func changeForDrums(
        _ entered: DrumEntrance.Entrance, base: TuningValues
    ) -> Bool {
        let beat = clock.beatSeconds
        let seconds = DrumEntrance.lookBeats * beat
        let coming =
            entranceAnswer.kit.isPlanned || entered.comeback != nil
            ? plan?.sectionLook(
                from: entered.seconds, to: entered.seconds + Double(Float(Self.barBeats) * beat))
            : nil
        if let index = entranceAnswer.kit.owed ?? coming {
            return changeOwed(index, over: seconds, base: base, quick: true)
        }
        guard entered.comeback != nil || entered.long >= DrumEntrance.lookLong,
            sinceLook >= Self.shapeFloorBeats * beat,
            !takenOver
        else { return false }
        return changeLook(.section, over: seconds, base: base, quick: true)
    }

    /// Changes to section `index`'s look over `seconds` and keeps it as the section's, where the
    /// look showing is old enough and nothing hides it.
    @discardableResult private mutating func changeOwed(
        _ index: Int, over seconds: Float, base: TuningValues, quick: Bool
    ) -> Bool {
        entranceAnswer.kit.owed = nil
        let changed =
            sinceLook >= Self.shapeFloorBeats * clock.beatSeconds
            && changeSectionLook(
                index, over: seconds, base: base, hidden: takenOver, quick: quick)
        recall.record(looks.look, of: index)
        return changed
    }

    /// The drums' entrance on `direction`: its throw on the release, and before it the body
    /// dimmed as it draws in (`stepRise`), both given way to a takeover.
    @inline(never) mutating func stepDrumEntrance(
        _ direction: inout Direction, _ base: TuningValues, _ dt: Float
    ) {
        let kit = entranceAnswer.kit
        let thrown = entranceAnswer.kit.step(dt: dt, beat: clock.beatSeconds)
        guard thrown > 0 || kit.lead.value > 0 else { return }
        let lever = base.float(.entranceAnswer)
        let open = 1 - min(max(direction.look.shape.takeover, 0), 1)
        direction.light *= 1 - lever * open * DrumEntrance.leadDim * kit.lead.value
        guard thrown > 0 else { return }
        direction.letOut(lever * base.float(.buildRelease) * thrown * open)
    }

    /// The entrance's flash on `direction`, after the drums' verbs and the budget: one chain
    /// from the kick's place, which stands for the first kick's own. None with Flash Travel at
    /// 0 or on calm music, whose level is 0.
    @inline(never) mutating func flashDrums(_ direction: inout Direction, _ base: TuningValues) {
        let lever = base.float(.entranceAnswer)
        guard lever > 0, entranceAnswer.kit.flashes, direction.flash.level > 0 else { return }
        if entranceAnswer.kit.struck {
            direction.flash.fromSnare = false
            direction.flash.size = max(
                direction.flash.size,
                lever * entranceAnswer.kit.thrownSize * (1 - min(max(heldShare(direction), 0), 1)))
        } else if !direction.flash.fromSnare {
            direction.flash.size = 0
        }
    }

    /// Whether the plan's drums come in within a bar of `seconds`, whose release then answers
    /// the moment in place of a layer return's light burst.
    func drumsEnter(near seconds: Double, _ base: TuningValues) -> Bool {
        guard base.float(.entranceAnswer) > 0, let kits = plan?.kits else { return false }
        let bar = Double(Float(Self.barBeats) * clock.beatSeconds)
        return kits.contains { abs($0.seconds - seconds) <= bar }
    }
}
