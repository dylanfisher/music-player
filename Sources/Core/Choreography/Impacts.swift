import Analysis
import Foundation

/// The big impacts beside the bursts (plan entry 4u): when one may start, and those with no home of
/// their own, the slam (ADR 0562), the collision and the snap (ADR 0566). The director answers a phrase's or a surge's comet, the moments
/// the map foretells (`ImpactMoments`), a stop and start heard live, and now and then a strong beat
/// of an intense part, each with a pick among them (`ImpactPicks`, ADR 0563). None starts over
/// another. A key starts one by hand. Values in, values out.
package struct Impacts {
    /// How long after one the flock settles before another impact.
    static let settleSeconds: Float = 4
    /// The seconds from one at a moment of its own to the next such, drawn.
    static let rests: ClosedRange<Float> = 45...120
    /// The bars after a comet or an impact before a loose flock may take another.
    static let runBars: Float = 1
    private static let salt: UInt32 = 0x0562_51A3

    package private(set) var slam = Slam()
    package private(set) var staged = StagedImpact()
    /// How fresh what a flyby drew out is, 1 while it passes, forgotten over `wakeSeconds`.
    private(set) var wake: Float = 0
    static let wakeSeconds: Float = 9
    /// The beat the staged one lands on by the map, nil by the clock alone.
    private var lands: Double?
    /// Where the map may stage one, laid with the plan.
    var stages: [StagedMoments.Moment] = []
    /// Where a mass may pass by, and whether the last impact was one, after which the others keep
    /// their distance (`isAfterFlyby`).
    var passes: [StagedMoments.Moment] = []
    private var wasFlyby = false
    private(set) var sinceLast = Float.infinity
    private var rest: Float = 0
    private var asked: ByHand?
    /// Which one, how large and where, and what charges a run of them.
    var picks = ImpactPicks()
    /// Why the director threw a comet this step that a pick may answer: a phrase or a surge.
    var asks: String?
    private var beat: Int?
    private var count: UInt32 = 0
    /// Where the map has one, laid with the plan, and how far the position has read them.
    var moments: [ImpactMoments.Moment] = []
    private var position: Double?
    private var stopStart = StopStart()
    /// How near the hit now due is to the track's hardest, 0 for none: nothing else starts, and a
    /// lesser one lets go.
    private(set) var coming: Float = 0
    /// Whether it is so near that what is in its way lets go now.
    private(set) var clears = false
    /// How near the hit that struck in the last step is to the track's hardest, 0 for none: what
    /// has the whole flock then answers it in the slam's place, a macro-event by letting go, a
    /// field by its shake, a cannon by its plume.
    var struck: Float = 0
    /// How near the hit that the impact now running answers is to the track's hardest.
    private var answers: Float = 0
    /// The plan's drops, whose own impacts nothing sends away.
    private var drops: [Double] = []
    /// A big hit whose way isn't clear yet, and how long it still waits.
    private var waiting: (moment: ImpactMoments.Moment, left: Float)?
    /// The seconds a burst or a comet, just before a hit however big, throws the body for; the most
    /// a big hit waits for its way; and how long before it nothing else starts and a lesser impact
    /// lets go.
    static let releaseSeconds: Float = 0.6
    static let waitSeconds: Float = 0.35
    static let clearsSeconds: Float = 2
    static let letsGoSeconds: Float = 0.6
    /// The build from which no impact starts.
    static let mostBuild: Float = 0.3

    package var isRunning: Bool { slam.isRunning || staged.isRunning }
    /// How far a split of the body gives way: to a big hit now due, and to what answers it.
    var claim: Float { max(coming, isRunning ? answers : 0) }
    /// Whether one runs or its aftermath still settles.
    var isBusy: Bool { isRunning || sinceLast < Self.settleSeconds }
    /// How far one has the flock now, 0 to 1.
    var amount: Float { max(slam.frame.amount, staged.strike) }

    package init() {}

    package enum ByHand: Sendable { case slam, collision, snap, flyby }

    /// Lays the moments of `plan`.
    mutating func lay(_ plan: SongPlan) {
        (moments, stages) = (ImpactMoments.laid(plan), StagedMoments.laid(plan))
        passes = FlybyMoments.laid(plan)
        drops = plan.events.filter(\.isDrop).map(\.seconds)
    }

    /// Asks for one by hand, which starts at the next step unless one runs.
    package mutating func fire(_ kind: ByHand = .slam) { asked = kind }

    /// Throws the body, or a part of it, at an unseen surface.
    mutating func slam(_ size: Float, aside: ImpactPicks.Aside?, seed: UInt32) {
        start(size, aside: aside, seed: seed)
    }

    /// Whether the clock's `count` began a beat this step.
    mutating func beganBeat(_ count: Int) -> Bool {
        defer { beat = count }
        return beat.map { $0 != count } ?? false
    }

    /// Lets go of the one running, eased.
    mutating func letGo() {
        slam.letGo()
        staged.letGo()
    }

    /// A new track: its own moments are laid with its plan.
    mutating func startTrack() {
        letGo()
        (moments, position, rest, stopStart) = ([], nil, 0, StopStart())
        (asks, beat, stages, lands) = (nil, nil, [], nil)
        (passes, wasFlyby) = ([], false)
        (coming, clears, waiting, drops) = (0, false, nil, [])
        (struck, answers) = (0, 0)
    }

    private mutating func start(
        _ size: Float, aside: ImpactPicks.Aside? = nil, seed: UInt32
    ) {
        count &+= 1
        var random = SeededRandom(seed: seed ^ Self.salt ^ (count &* 0x9E37_79B9))
        slam.start(size, aside: aside, random: &random)
    }

    /// What a step reads of the music.
    struct Reading {
        /// The map's position, nil with none.
        var position: Double?
        var level: Float
        /// How loud the whole track gets, 0 with no map.
        var loudest: Float
        /// Whether a drum or an onset struck this step.
        var isHit: Bool
        /// Whether nothing else has the flock, whether hard hits belong here, and how far a
        /// build holds them for what it leads to.
        var free: Bool
        var isHard: Bool
        var build: Float = 0
        /// How far a slow build is held, and the seconds since a burst or a comet and those that
        /// keep an impact clear of one.
        var hold: Float
        var since: Float
        var clear: Float
        /// How much the music's own power lets a big hit count (`BigHits.power`).
        var power: Float
        /// Whether a chain of detonations settles, by the share of its settling asked for.
        var settles: (Float) -> Bool = { _ in false }
        /// The seconds to the next drop, infinite with none.
        var toDrop: Float
    }

    /// A moment the music has for one, how much of one hard hit it is and its own size.
    struct Heard {
        var why: String
        var sharp: Float
        var size: Float
        /// How near it is to the track's hardest hit.
        var near: Float = 0
    }

    /// Whether a hit as `near` to the track's hardest as that may start an impact. The nearer, the
    /// less count the bars after a burst or a comet, a build and its hold, the rest and the settling
    /// after another impact; at 1 not at all, but for a burst's own throw.
    private func isFree(_ reading: Reading, near: Float) -> Bool {
        let less = 1 - near
        return reading.free && reading.isHard && reading.build * less < Self.mostBuild
            && reading.hold * less < QuietBuild.bars
            && reading.since >= max(reading.clear * less, min(Self.releaseSeconds, reading.clear))
            && !isRunning && sinceLast >= Self.settleSeconds * less && !reading.settles(less)
            && rest <= near * near * Self.rests.upperBound
            && reading.toDrop > Self.settleSeconds
    }

    /// The moment the music has now, by its chance times `lever`, nil for none.
    mutating func hear(_ reading: Reading, lever: Float, seed: UInt32, dt: Float) -> Heard? {
        guard dt > 0 else { return nil }
        rest = max(rest - dt, 0)
        let restarts = stopStart.step(reading, dt: dt)
        let from = position
        position = reading.position
        (coming, clears) = (0, false)
        if let from, let to = reading.position, to > from, to - from < 1 {
            if let held = waiting {
                waiting = held.left > dt ? (held.moment, held.left - dt) : nil
            }
            for moment in moments where from < moment.starts + Double(Self.waitSeconds) {
                let near = moment.near * reading.power
                let ahead = Float(moment.starts - to)
                guard ahead < Self.clearsSeconds else { break }
                guard moment.draw(seed) < moment.chance(near) * lever else { continue }
                let strikes = moment.starts + Double(Slam.flightSeconds)
                if from < strikes, to >= strikes, moment.draw(seed) < near { struck = near }
                if from < moment.starts, ahead <= 0 { waiting = (moment, near * Self.waitSeconds) }
                guard near > 0, ahead > 0 || waiting?.moment == moment else { continue }
                if ahead < near * Self.clearsSeconds { coming = max(coming, near) }
                clears = clears || ahead < Self.letsGoSeconds
            }
            if let moment = waiting?.moment {
                let near = moment.near * reading.power
                if near == 0 { waiting = nil }
                if isFree(reading, near: near) {
                    (waiting, answers) = (nil, near)
                    rests(seed)
                    return Heard(
                        why: moment.why.rawValue, sharp: moment.why.sharp, size: moment.size,
                        near: near)
                }
            }
        } else {
            waiting = nil
        }
        if clears { giveWay(coming) }
        guard let size = restarts, isFree(reading, near: 0) else { return nil }
        var random = SeededRandom(seed: seed ^ ~Self.salt ^ (count &* 0x85EB_CA6B))
        guard random.next() < StopStart.chance * lever else {
            // The next stop draws anew.
            count &+= 1
            return nil
        }
        rests(seed)
        return Heard(why: "the music starts again", sharp: 0.7, size: size)
    }

    /// Lets an impact go that is less than a hit as `near` to the track's hardest as that, but for
    /// one that lands on a drop.
    private mutating func giveWay(_ near: Float) {
        if slam.frame.size <= near { slam.letGo() }
        let isDrops = lands.map { at in drops.contains { abs($0 - at) < 0.3 } } ?? false
        if staged.frame.size <= near, !isDrops { staged.letGo() }
    }

    /// How near the hit that strikes at `position`, by a step of `dt`, is to the track's hardest.
    func striking(at position: Double, dt: Double) -> Float {
        moments.first {
            let struck = $0.starts + Double(Slam.flightSeconds)
            return $0.why == .hit && struck <= position && position < struck + max(dt, 0.02)
        }?.near ?? 0
    }

    mutating func rests(_ seed: UInt32) {
        count &+= 1
        var random = SeededRandom(seed: ~seed ^ Self.salt ^ (count &* 0x9E37_79B9))
        rest = Self.rests.lowerBound
        rest += (Self.rests.upperBound - Self.rests.lowerBound) * random.next()
    }

    /// Starts a collision or a snap that lands `lead` seconds on, on the map's beat at `lands`.
    mutating func stage(
        _ kind: StagedImpact.Kind, size: Float, lead: Float, lands: Double? = nil, seed: UInt32
    ) {
        count &+= 1
        var random = SeededRandom(seed: seed ^ 0x0566_C011 ^ (count &* 0x9E37_79B9))
        staged.start(kind, size: size, lead: lead, random: &random)
        wasFlyby = kind == .flyby
        self.lands = lands
    }

    /// The moment whose build the map's `position` is in, past its own start and with room left
    /// before its beat, unless it has had its one.
    func stageDue(at position: Double, seed: UInt32) -> StagedMoments.Moment? {
        due(stages, at: position, seed: seed)
    }

    /// The moment of a flyby likewise, once the last big impact is long enough past: one the seed
    /// draws, at `likely` times its chance.
    func flybyDue(at position: Double, seed: UInt32, likely: Float) -> StagedMoments.Moment? {
        rest > 0 || sinceLast < Self.rests.lowerBound
            ? nil
            : due(
                passes.filter { $0.draw(seed) < $0.chance * likely }, at: position, seed: seed)
    }

    private func due(_ moments: [StagedMoments.Moment], at position: Double, seed: UInt32)
        -> StagedMoments.Moment?
    {
        moments.first {
            position >= $0.from && $0.lands - position >= Double($0.leads.lowerBound)
                && $0.lands != lands && position >= $0.starts(seed)
        }
    }

    /// Whether a flyby passed so lately that no other big impact follows yet.
    var isAfterFlyby: Bool { wasFlyby && rest > 0 }

    /// How far each impact's lever lets it run.
    package struct Levers {
        var slam: Float = 1
        var collision: Float = 1
        var snap: Float = 1
        var flyby: Float = 1

        package init(_ base: TuningValues) {
            (slam, collision) = (base.float(.slam), base.float(.collision))
            (snap, flyby) = (base.float(.snap), base.float(.flyby))
        }
        init() {}
        func of(_ kind: StagedImpact.Kind) -> Float {
            switch kind {
            case .collision: collision
            case .snap: snap
            case .flyby: flyby
            }
        }
    }

    /// Steps what runs by `dt`, at the `levers`, at the map's `position`, nil with none, on a drum of
    /// size `hit`, first starting one asked for by hand.
    package mutating func step(
        _ levers: Levers, at position: Double? = nil, hit: Float = 0, seed: UInt32, dt: Float
    ) {
        if let asked, !isRunning {
            switch asked {
            case .slam: if levers.slam > 0 { start(0.9, seed: seed) }
            case .collision:
                if levers.collision > 0 {
                    stage(.collision, size: 0.9, lead: StagedImpact.handLead, seed: seed)
                }
            case .snap:
                if levers.snap > 0 {
                    stage(.snap, size: 0.9, lead: StagedImpact.handLead, seed: seed)
                }
            case .flyby:
                if levers.flyby > 0 {
                    stage(.flyby, size: 0.9, lead: FlybyMoments.handLead, seed: seed)
                }
            }
        }
        asked = nil
        sinceLast = isRunning ? 0 : sinceLast + dt
        if !isRunning { answers = 0 }
        slam.step(lever: levers.slam, dt: dt)
        wake *= wake > 0.01 ? exp(-dt / Self.wakeSeconds) : 0
        if staged.isRunning, staged.frame.kind == .flyby { wake = max(wake, staged.frame.amount) }
        let toBeat = lands.flatMap { lands in position.map { Float(lands - $0) } }
        staged.step(lever: levers.of(staged.frame.kind), toBeat: toBeat, hit: hit, dt: dt)
    }
}

/// Where the music all but stops for a moment and comes back at once with a hit, heard live. Values
/// in, values out.
struct StopStart {
    /// How far under the level lately a stop falls, and how much of it the return reaches, as
    /// shares; how long a stop may be, in seconds; and the chance one is a slam.
    static let falls: Float = 0.45
    static let returns: Float = 0.8
    static let lasts: ClosedRange<Float> = 0.2...3
    static let chance: Float = 0.45
    static let latelySeconds: Float = 4

    private var lately: Float = 0
    private var stopped: Float = 0

    /// The size of a return this step, nil for none.
    mutating func step(_ reading: Impacts.Reading, dt: Float) -> Float? {
        if reading.level < Self.falls * lately {
            stopped += dt
            // Past a stop's length it is a quiet part, and what comes back is another's to answer.
            if stopped > Self.lasts.upperBound { lately = reading.level }
            return nil
        }
        defer {
            if reading.level >= Self.returns * lately || stopped == 0 {
                lately += (reading.level - lately) * SongCues.share(dt, Self.latelySeconds)
                stopped = 0
            }
        }
        guard Self.lasts.contains(stopped), reading.level >= Self.returns * lately, reading.isHit
        else { return nil }
        return min(reading.level / max(reading.loudest, reading.level, 0.3), 1)
    }
}

/// Where a track's map has a moment for an impact: laid once with the plan, each with a chance and
/// a size of its own, so most pass with none. Values in, values out.
enum ImpactMoments {
    /// What makes one, for the log.
    enum Why: String {
        case stop = "a stop ends"
        case hit = "the hardest hit"
        case crash = "a crash opens the part"

        /// How much of one hard hit it is.
        var sharp: Float { self == .hit ? 1 : 0.7 }
    }

    struct Moment: Equatable {
        var why: Why
        /// When it starts, so that it lands on its beat.
        var starts: Double
        var size: Float
        var chance: Float
        /// How near its hit is to the track's hardest, 0 to 1.
        var near: Float

        /// The chance of one, certain for the hardest hit of all where it counts wholly: a play
        /// may leave a lesser moment out, never that one.
        func chance(_ near: Float) -> Float {
            chance + max(ImpactMoments.certain - chance, 0) * near * near
        }

        /// Its own draw of the track's `seed`, 0 to 1.
        func draw(_ seed: UInt32) -> Float {
            var random = SeededRandom(
                seed: seed ^ 0x0562_F1B7
                    ^ (UInt32(truncatingIfNeeded: Int(starts * 1000)) &* 0x85EB_CA6B))
            return random.next()
        }
    }

    /// The chance of one at a stop's end, the hardest hit and a crash that opens a loud part.
    static let stopChance: Float = 0.65
    static let hitChance: Float = 0.9
    static let crashChance: Float = 0.5
    static let certain: Float = 1
    /// How far the hardest hit must stand out over the track's other hard ones to count wholly, and
    /// how near to it a stop's end or a crash may come, by its size.
    static let standsOut: ClosedRange<Float> = 0.1...0.5
    static let mostOther: Float = 0.6
    static let otherSizes: ClosedRange<Float> = 0.6...1
    static let crash: Float = 0.5
    static let loudPart: Float = 0.4
    /// The seconds a track opens over, with none.
    static let opening = 10.0

    static func laid(_ plan: SongPlan) -> [Moment] {
        let map = plan.map
        var made: [Moment] = []
        /// How loud it is at `at` against the track's loudest.
        func loud(_ at: Double) -> Float {
            guard plan.loudest > 0 else { return 0.5 }
            return min(map.frame(at: min(at + 0.2, map.durationSeconds)).level / plan.loudest, 1)
        }
        func slam(_ why: Why, _ at: Double, chance: Float, sure: Float = 0) {
            guard at >= opening else { return }
            // As large as the music it lands in.
            let intensity = map.frame(at: min(at + 1, map.durationSeconds)).intensity
            let size = loud(at) * (why == .hit ? 1 : 0.45 + 0.55 * intensity)
            made.append(
                Moment(
                    why: why, starts: at - Double(Slam.flightSeconds), size: size,
                    chance: chance * loud(at),
                    near: why == .hit
                        ? TrackCharacter.smooth(sure, standsOut)
                        : mostOther * TrackCharacter.smooth(size, otherSizes)))
        }
        for moment in map.deep?.moments ?? [] {
            switch moment.kind {
            case .stop:
                slam(.stop, moment.endSeconds ?? moment.seconds, chance: stopChance)
            case .largestHit:
                slam(.hit, moment.seconds, chance: hitChance, sure: moment.confidence)
            default: break
            }
        }
        for (index, section) in map.sections.enumerated().dropFirst()
        where section.intensity >= loudPart && !plan.opensWithDrop(index) {
            let cymbal = map.sounds?.score(SoundLabels.cymbal, at: section.startSeconds) ?? 0
            if cymbal >= crash { slam(.crash, section.startSeconds, chance: crashChance) }
        }
        return made.sorted { $0.starts < $1.starts }
    }
}

extension Director {
    /// How far the other drums' answers give way to a whole slam or a staged impact's landing.
    static let slamHeld: Float = 0.4

    /// Whether nothing else has the flock, so that a big impact may start: no takeover,
    /// macro-event, cannon, split, barrage or drop's act holds it, no turn of a cycle is waited
    /// for, and the last burst and comet are `clear` seconds past.
    func hasFreeFlock(_ direction: Direction, clear: Float) -> Bool {
        !isIdle && direction.burst == 0 && min(sinceBurst, sinceComet) >= clear
            && heldShare(direction) < 0.2 && !heardSnare.barrage.isRunning
            && !dropMoves.turns.waits(seed: trackSeed)
            && max(direction.cannon.amount, direction.cellSplit.amount) < 0.2
    }

    /// The seconds from the map's `position`, nil with none, to the next drop, infinite with none.
    func secondsToDrop(_ position: Double?) -> Float {
        position.flatMap { at in
            plan?.events.first { $0.isDrop && $0.seconds > at }.map { Float($0.seconds - at) }
        } ?? .infinity
    }

    /// Steps the big impacts (`Impacts`) on `direction` at the map's `position`, nil with none,
    /// before the chain of detonations, which waits for them. A burst, a takeover or a barrage lets
    /// one go; a comet waits it out; the drums' other answers give way by it. No camera move.
    @inline(never) mutating func stepImpacts(
        _ direction: inout Direction, _ features: LiveFeatures, _ live: LiveFeatures,
        at position: Double?, _ base: TuningValues, _ dt: Float
    ) {
        let levers = Impacts.Levers(base)
        // Without the others a comet is what it was before there was a pick.
        let picks =
            max(
                levers.slam, levers.collision, levers.snap, levers.flyby,
                base.float(.chainDetonation)) > 0
        let asks = impacts.asks
        (impacts.asks, impacts.struck) = (nil, 0)
        guard picks || impacts.isRunning else { return }
        // A drop's burst on the beat a staged one lands on is its own (`landsOn`).
        if direction.burst > 0 && !impacts.staged.isLanding || heldShare(direction) > 0.5
            || heardSnare.barrage.isRunning
        {
            impacts.letGo()
        }
        if impacts.isRunning, direction.comet > 0 {
            direction.comet = 0
            note("comet held back by an impact")
        }
        if picks { pickImpact(&direction, live, asks: asks, at: position, base, dt) }
        impacts.step(
            levers, at: position,
            hit: DetonationCue.hit(features.isTapped ? features.drums : .none), seed: trackSeed,
            dt: dt)
        direction.slam = impacts.slam.frame
        direction.staged = impacts.staged.frame
        guard impacts.isRunning else { return }
        let open = 1 - Self.slamHeld * impacts.amount
        direction.kickWave *= open
        direction.kick *= open
        direction.snareTwist *= open
        direction.shock *= open
    }

    /// Answers a comet asked for, a moment of the music's or a beat of a charged flock with a pick
    /// (`ImpactPicks`).
    @inline(never) private mutating func pickImpact(
        _ direction: inout Direction, _ live: LiveFeatures, asks: String?,
        at position: Double?, _ base: TuningValues, _ dt: Float
    ) {
        let bar = Float(Self.barBeats) * clock.beatSeconds
        let clear = Detonation.clearBars * bar
        let isHit =
            live.onsets.max() > 0.5
            || DetonationCue.hit(live.isTapped ? piano.lead.heard(live.drums) : .none) > 0
        let hold = answerBudget.quiet.hold
        let hasHits = shown.calm < LookDirector.calmLooks
        let builds = max(leadIn.build.value, build.value)
        let isHard = hasHits && builds < Impacts.mostBuild && hold < QuietBuild.bars
        let toDrop = secondsToDrop(position)
        let isBarrage = heardSnare.barrage.isRunning
        impacts.picks.start(seed: trackSeed)
        impacts.picks.step(
            intense: isHard && !isIdle && !isBarrage && toDrop > 2 * bar
                ? impactDrive(at: position) : 0, bar: bar, dt: dt)
        if isBarrage { impacts.picks.spend(dt / bar) }
        if direction.burst > 0 { impacts.picks.spend(0.5) }
        let settled = !detonation.isRunning && dropMoves.acts.frame.amount == 0
        let isFree =
            settled && !detonation.isBusy && direction.comet == 0
            && hasFreeFlock(direction, clear: clear)
        let heard = impacts.hear(
            Impacts.Reading(
                position: position, level: live.isTapped ? live.level : 0,
                loudest: plan?.loudest ?? 0, isHit: isHit,
                free: settled && detonation.frame.amount < 0.2 && direction.comet == 0
                    && hasFreeFlock(direction, clear: 0),
                isHard: hasHits, build: builds, hold: hold, since: min(sinceBurst, sinceComet),
                clear: clear,
                power: answerBudget.big.power, settles: detonation.isBusy, toDrop: toDrop),
            lever: min(max(base.float(.slam), base.float(.chainDetonation)), 1), seed: trackSeed,
            dt: dt)
        let began = impacts.beganBeat(clock.beats)
        let isBar = clock.beats % Self.barBeats == 0
        let near = heard?.near ?? 0
        if impacts.coming > 0, near == 0 {
            if impacts.clears, detonation.isRunning, detonation.force <= impacts.coming {
                detonation.giveWay()
            }
            // A phrase's comet would be in its way.
            if asks != nil, !isBarrage { direction.comet = 0 }
            return
        }
        if near == 0,
            stageImpact(direction, settled: settled, clear: clear, at: position, base)
        {
            return
        }
        if near == 0, passFlyby(direction, isFree: isFree, isHard: isHard, at: position, base) {
            return
        }
        if impacts.isAfterFlyby, near == 0 {
            if asks != nil, !isBarrage { direction.comet = 0 }
            return
        }
        if let asks, direction.comet > 0, !isBarrage {
            var moment = impactMoment(direction, at: position, sharp: 0.4, base)
            // Where another has the flock, a comet still crosses it.
            if !isHard || !settled || direction.burst > 0 || heldShare(direction) >= 0.2 {
                (moment.open[.slam], moment.open[.chain]) = (0, 0)
            }
            if let call = impacts.picks.pick(moment) { run(call, why: asks, into: &direction) }
        } else if let heard {
            var moment = impactMoment(direction, at: position, sharp: heard.sharp, base)
            moment.least = heard.size * max(0.6 + 0.4 * impacts.picks.grown, heard.sharp)
            moment.near = near
            // A comet would hide a look that hasn't had its beats yet.
            if holdsLook { moment.open[.comet] = 0 }
            if let call = impacts.picks.pick(moment) {
                run(call, why: heard.why, into: &direction)
            }
        } else if began, isHard, settled, !holdsLook, direction.comet == 0, !impacts.isRunning,
            toDrop > Impacts.settleSeconds, impacts.sinceLast >= Impacts.runBars * bar,
            sinceComet >= Impacts.runBars * bar, sinceBurst >= clear,
            hasFreeFlock(direction, clear: 0),
            impacts.picks.strikes(isBar: isBar)
        {
            var moment = impactMoment(direction, at: position, sharp: 0.35, base)
            // Its halves part from one bar's first beat and meet on the next's.
            moment.open[.collision] =
                isBar && bar >= StagedImpact.leastLead && toDrop > 2 * bar
                ? min(base.float(.collision), 1) : 0
            let loose = impacts.picks.loose
            if let call = impacts.picks.pick(moment) {
                run(call, why: "a charged flock", into: &direction)
                breakUp(call, loose: loose, base: base)
            }
        }
    }

    /// Stages a collision or a snap where the map has a moment for one and nothing else has the
    /// flock (`StagedMoments`), and returns whether it did. Never on a calm or a gentle track.
    @inline(never) private mutating func stageImpact(
        _ direction: Direction, settled: Bool, clear: Float, at position: Double?,
        _ base: TuningValues
    ) -> Bool {
        guard let position, let due = impacts.stageDue(at: position, seed: trackSeed),
            settled, direction.comet == 0, !impacts.isBusy,
            due.kind == .collision || !impacts.isAfterFlyby, !macro.gathersIntoDrop,
            hasFreeFlock(direction, clear: clear), shown.calm < LookDirector.calmLooks,
            gentle < StagedMoments.gentlest
        else { return false }
        let kind: ImpactPicks.Kind = due.kind == .collision ? .collision : .snap
        // A split is a body's; a sparse look still has two sides, but fewer of them get one.
        let fits = due.kind == .collision ? 0.7 + 0.3 * impactBody : 1
        guard
            due.draw(trackSeed) < due.chance * fits * min(impacts.picks.readiness(kind), 1.3)
                * min(Impacts.Levers(base).of(due.kind), 1) * piano.lead.left
        else { return false }
        let lead = Float(due.lands - position)
        impacts.stage(due.kind, size: due.size, lead: lead, lands: due.lands, seed: trackSeed)
        impacts.picks.used(kind, size: due.size)
        note(String(format: "\(kind) %.2f, lands in %.1f s", due.size, lead))
        return true
    }

    /// Sends an unseen mass past the body where the map has a moment for one (`FlybyMoments`), on a
    /// flock free of a burst, a comet or another impact for as long as two of them keep apart, and
    /// returns whether it did.
    @inline(never) private mutating func passFlyby(
        _ direction: Direction, isFree: Bool, isHard: Bool, at position: Double?,
        _ base: TuningValues
    ) -> Bool {
        let lever = min(base.float(.flyby), 1)
        guard lever > 0, let position, isFree, isHard, !macro.gathersIntoDrop,
            min(sinceComet, sinceBurst) >= FlybyMoments.afterHits,
            gentle < StagedMoments.gentlest,
            let due = impacts.flybyDue(
                at: position, seed: trackSeed,
                likely: min(impacts.picks.readiness(.flyby), 1.3) * lever)
        else { return false }
        let lead = Float(due.lands - position)
        impacts.stage(.flyby, size: due.size, lead: lead, lands: due.lands, seed: trackSeed)
        impacts.rests(trackSeed)
        impacts.picks.used(.flyby, size: due.size)
        note(String(format: "flyby %.2f, nearest in %.1f s", due.size, lead))
        return true
    }

    /// Whether `drop` is the one a collision or a snap lands on: that is its answer, on the look that
    /// is there, with no burst's shock over it, and the look changes bars later.
    mutating func landsOn(_ drop: SongPlan.Event) -> Bool {
        guard impacts.staged.isLanding else { return false }
        note("\(drop.description): the \(impacts.staged.frame.kind) lands on it")
        dropMoves.shocking = true
        dropMoves.acts.letGo(over: Float(Self.barBeats) * clock.beatSeconds)
        var random = DropActs.stream(drop, seed: trackSeed)
        dropMoves.acts.keepLook(drop, at: clock.beats, random: &random)
        return true
    }
}
