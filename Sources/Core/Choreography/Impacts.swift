import Analysis
import Foundation

/// The big impacts that aren't a comet, a burst or a chain (plan entry 4u): the slam (ADR 0562).
/// None starts until the last has settled. The director starts one now and then
/// (`Director.stepImpacts`), at moments the map foretells (`ImpactMoments`) or where the music stops
/// and starts again; a key starts one by hand. The later impacts, picking among them, the comet and
/// the chain, and runs of them go here (plan entry 4u, slice 7). Values in, values out.
package struct Impacts {
    /// How long after one the flock settles before another impact.
    static let settleSeconds: Float = 4
    /// The seconds from one the director starts to its next, drawn.
    static let rests: ClosedRange<Float> = 28...80
    private static let salt: UInt32 = 0x0562_51A3

    package private(set) var slam = Slam()
    private var sinceLast = Float.infinity
    private var rest: Float = 0
    private var isAsked = false
    private var count: UInt32 = 0
    /// Where the map has one, laid with the plan, and how far the position has read them.
    var moments: [ImpactMoments.Moment] = []
    private var position: Double?
    private var stopStart = StopStart()

    package var isRunning: Bool { slam.isRunning }
    /// Whether one runs or its aftermath still settles.
    var isBusy: Bool { isRunning || sinceLast < Self.settleSeconds }
    /// How far one has the flock now, 0 to 1.
    var amount: Float { slam.frame.amount }

    package init() {}

    /// Asks for one by hand, which starts at the next step unless one runs.
    package mutating func fire() { isAsked = true }

    /// Lets go of the one running, eased.
    mutating func letGo() { slam.letGo() }

    /// A new track: its own moments are laid with its plan.
    mutating func startTrack() {
        letGo()
        (moments, position, rest, stopStart) = ([], nil, 0, StopStart())
    }

    private mutating func start(_ size: Float, seed: UInt32) {
        count &+= 1
        var random = SeededRandom(seed: seed ^ Self.salt ^ (count &* 0x9E37_79B9))
        rest = Self.rests.lowerBound
        rest += (Self.rests.upperBound - Self.rests.lowerBound) * random.next()
        slam.start(size, random: &random)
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
        /// Whether nothing else has the flock, and whether hard hits belong here.
        var free: Bool
        var isHard: Bool
        /// The seconds to the next drop, infinite with none.
        var toDrop: Float
    }

    /// Starts one where the music has a moment for it, by its chance, and returns it for the log.
    mutating func hear(_ reading: Reading, slam: Float, seed: UInt32, dt: Float) -> String? {
        guard dt > 0 else { return nil }
        rest = max(rest - dt, 0)
        let restarts = stopStart.step(reading, dt: dt)
        let from = position
        position = reading.position
        let free =
            reading.free && reading.isHard && !isBusy && rest <= 0
            && reading.toDrop > Self.settleSeconds
        if let from, let to = reading.position, to > from, to - from < 1 {
            for moment in moments where from < moment.starts && moment.starts <= to {
                guard free, moment.draw(seed) < moment.chance * min(slam, 1) else { continue }
                start(moment.size, seed: seed)
                return "slam: \(moment.why.rawValue)"
            }
        }
        guard let size = restarts, free else { return nil }
        var random = SeededRandom(seed: seed ^ ~Self.salt ^ (count &* 0x85EB_CA6B))
        guard random.next() < StopStart.chance * min(slam, 1) else {
            // The next stop draws anew.
            count &+= 1
            return nil
        }
        start(size, seed: seed)
        return "slam: the music starts again"
    }

    /// Steps what runs by `dt`, at the lever's `slam`, first starting one asked for by hand.
    package mutating func step(slam lever: Float, seed: UInt32, dt: Float) {
        if isAsked, !isRunning, lever > 0 { start(0.9, seed: seed) }
        isAsked = false
        sinceLast = isRunning ? 0 : sinceLast + dt
        slam.step(lever: lever, dt: dt)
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
    }

    struct Moment: Equatable {
        var why: Why
        /// When it starts, so that it lands on its beat.
        var starts: Double
        var size: Float
        var chance: Float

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
        func slam(_ why: Why, _ at: Double, chance: Float) {
            guard at >= opening else { return }
            // As large as the music it lands in.
            let intensity = map.frame(at: min(at + 1, map.durationSeconds)).intensity
            made.append(
                Moment(
                    why: why, starts: at - Double(Slam.flightSeconds),
                    size: loud(at) * (why == .hit ? 1 : 0.45 + 0.55 * intensity),
                    chance: chance * loud(at)))
        }
        for moment in map.deep?.moments ?? [] {
            switch moment.kind {
            case .stop:
                slam(.stop, moment.endSeconds ?? moment.seconds, chance: stopChance)
            case .largestHit: slam(.hit, moment.seconds, chance: hitChance)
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
    /// How far the other drums' answers give way to a whole slam.
    static let slamHeld: Float = 0.75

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
    /// one go; a phrase's comet waits it out; the drums' other answers give way by it. No camera
    /// move.
    @inline(never) mutating func stepImpacts(
        _ direction: inout Direction, _ features: LiveFeatures, _ live: LiveFeatures,
        at position: Double?, _ base: TuningValues, _ dt: Float
    ) {
        let slam = base.float(.slam)
        guard slam > 0 || impacts.isRunning else { return }
        if direction.burst > 0 || heldShare(direction) > 0.5 || heardSnare.barrage.isRunning {
            impacts.letGo()
        }
        let clear = Detonation.clearBars * Float(Self.barBeats) * clock.beatSeconds
        let isSettled =
            !detonation.isBusy && dropMoves.acts.frame.amount == 0
            && direction.comet == 0
        let started = impacts.hear(
            Impacts.Reading(
                position: position, level: live.isTapped ? live.level : 0,
                loudest: plan?.loudest ?? 0,
                isHit: live.onsets.max() > 0.5
                    || DetonationCue.hit(live.isTapped ? live.drums : .none) > 0,
                free: isSettled && hasFreeFlock(direction, clear: clear),
                isHard: shown.calm < LookDirector.calmLooks
                    && max(leadIn.build.value, build.value) < 0.3
                    && answerBudget.quiet.hold < QuietBuild.bars,
                toDrop: secondsToDrop(position)), slam: slam, seed: trackSeed, dt: dt)
        if let started { note(started) }
        if impacts.isRunning, direction.comet > 0 {
            direction.comet = 0
            note("comet held back by the slam")
        }
        impacts.step(slam: slam, seed: trackSeed, dt: dt)
        direction.slam = impacts.slam.frame
        guard impacts.isRunning else { return }
        let open = 1 - Self.slamHeld * direction.slam.amount
        direction.kickWave *= open
        direction.kick *= open
        direction.snareTwist *= open
        direction.shock *= open
    }
}
