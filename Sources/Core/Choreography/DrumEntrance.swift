import Analysis

/// The drums coming in (ADR 0479's amendment, plan entry 4r). The owner, round 10, on Around
/// The World at 0:34, where the map has one main section and no drop: "miss this little drop
/// where the drums kick in". The kit is the kick with the hats, the snare or the toms and
/// claps. `KickPattern` hears the kick alone, so a kick that plays through an intro has no
/// return where the rest join it; and an entrance beside a layer event is left to that, which
/// is a kick wave at most.
///
/// Where the kit comes in after `awayBars` without it, it is answered as a small drop on its
/// beat: the build's release thrown (`BuildRelease`), each particle outward by its own
/// strength; the edge hard for a bar; and after long enough away a change of look, where the
/// rules allow one. It is larger the longer the kit was away, at most `SongPlan.lesserSize` of
/// a drop's throw, and never within `apartBars` of the last. With the map it is read from the
/// drums' courses when the plan is laid; with none, or a map without them, it is heard, some
/// beats late. No burst and no camera move of its own. Under Entrance Answer; at 0 nothing
/// changes. Values in, values out.
struct DrumEntrance {
    /// The kit coming in: its beat, and the bars it was away.
    struct Entrance: Equatable {
        var seconds: Double
        var away: Float

        /// 0 to 1, larger the longer it was away.
        var size: Float {
            let long = (away - DrumEntrance.awayBars) / (DrumEntrance.wholeBars - awayBars)
            return leastSize + (1 - leastSize) * min(max(long, 0), 1)
        }
    }

    /// The bars the kit must have been away, and the bars away that make a whole entrance.
    static let awayBars: Float = 4
    static let wholeBars: Float = 16
    static let leastSize: Float = 0.4
    /// The bars from one entrance to the next.
    static let apartBars: Float = 16
    /// The bars the kit must hold, and the gap in it that is only a missed bar or a fill's.
    static let heldBars = 4
    static let gapBars = 2
    /// The share of their usual hits the kick and another drum must both reach.
    static let inShare: Float = 0.4
    /// The size from which the look changes too: 8 bars away.
    static let lookSize: Float = 0.6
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
        return TrackCharacter.smooth(since * bar, 0...Self.edgeInBeats)
            * (1
                - TrackCharacter.smooth(
                    since, Self.edgeBars...(Self.edgeBars + Self.edgeOutBars)))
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
            guard Float(gone) >= awayBars,
                !events.contains(where: { abs($0.seconds - seconds) <= barSeconds }),
                entrances.last.map({ seconds - $0.seconds >= Double(apartBars) * barSeconds })
                    ?? true
            else { continue }
            entrances.append(Entrance(seconds: seconds, away: Float(gone)))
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
        return start.away >= Self.awayBars
            ? Entrance(seconds: Double(trackSeconds), away: start.away) : nil
    }

    /// Whether an entrance may start: `apartBars` after the last.
    var isFree: Bool { since >= Self.apartBars }

    /// Lets go an entrance of `size`.
    mutating func start(size: Float) {
        thrown.start(gathered: SongPlan.lesserSize * size)
        since = 0
    }

    /// Moves on `dt` and returns the throw now, 0 to `SongPlan.lesserSize`.
    mutating func step(dt: Float, beat: Float) -> Float {
        since += dt / (beat * Float(Director.barBeats))
        return thrown.step(dt: dt, beat: beat)
    }
}

extension Director {
    /// Answers the drums coming in (`DrumEntrance`) at the map's `position`, nil with none, on
    /// `direction`'s release, the edge (`stepEdgeHold`) and the look. Not beside a burst nor
    /// while a build prepares one (rule 8). Its lever is Entrance Answer whole: the budget
    /// holds back answers in the quiet before the drums, which this ends.
    @inline(never) mutating func stepDrumEntrance(
        _ direction: inout Direction, _ features: LiveFeatures, at position: Double?,
        _ base: TuningValues, _ dt: Float
    ) {
        let lever = base.float(.entranceAnswer)
        let beat = clock.beatSeconds
        let planned = position == nil ? nil : plan?.kits
        let heard = entranceAnswer.kit.hear(
            features.isTapped ? features.drums : .none, trackSeconds: trackSeconds, beat: beat,
            dt: isIdle ? 0 : dt)
        let crossed = entranceAnswer.kit.crossed(planned ?? [], at: position)
        guard lever > 0 else { return }
        if let entered = planned == nil ? heard : crossed, entranceAnswer.kit.isFree, !isIdle,
            !holdsCadence(direction)
        {
            entranceAnswer.kit.start(size: entered.size)
            let changes =
                entered.size >= DrumEntrance.lookSize && !holdsLook && !takenOver
                && changeLook(.section, over: 2 * beat, base: base)
            note(
                String(
                    format: "drums in after %.0f bars, size %.2f%@", entered.away, entered.size,
                    changes ? ", a new look" : ""))
        }
        let thrown = entranceAnswer.kit.step(dt: dt, beat: beat)
        guard thrown > 0 else { return }
        direction.release = max(
            direction.release,
            lever * base.float(.buildRelease) * thrown
                * (1 - min(max(direction.look.shape.takeover, 0), 1)))
    }

    /// Whether the plan's drums come in within a bar of `seconds`, whose release then answers
    /// the moment in place of a layer return's light burst.
    func drumsEnter(near seconds: Double, _ base: TuningValues) -> Bool {
        guard base.float(.entranceAnswer) > 0, let kits = plan?.kits else { return false }
        let bar = Double(Float(Self.barBeats) * clock.beatSeconds)
        return kits.contains { abs($0.seconds - seconds) <= bar }
    }
}
