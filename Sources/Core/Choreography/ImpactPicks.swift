import Foundation
import simd

/// Which big impact a moment gets, how large and where (ADR 0563, plan entry 4u). Nothing here is
/// a list, a count or a schedule: each impact has a weight from what the music does, the look on
/// screen, what the track leans to and how lately it was used, and the draw goes by those. Every
/// impact leaves the next one larger for a while, so a track's first are small and off to one side.
///
/// Runs come of themselves. An intense part charges the flock slowly; any strong beat may let some
/// of the charge go, seldom; and each impact, whatever set it off, loosens the flock for a few
/// bars, in which the next is likelier. Each spends charge, so a run dies away sooner or later, and
/// one may end after a single impact. Values in, values out.
struct ImpactPicks {
    enum Kind: Int, CaseIterable {
        case comet, slam, chain, collision, snap, flyby
    }

    /// Where an impact on a part of the body is: from its middle, as seen, right, up and toward the
    /// eye, in body radii, and how far round there it reaches.
    struct Aside: Equatable {
        var place: SIMD3<Float>
        var span: Float
    }

    /// One picked.
    struct Call: Equatable {
        var kind: Kind
        /// 0 to 1.
        var size: Float
        /// The part of the body it is on, nil for all of it.
        var aside: Aside?
        /// How far a chain spreads, 0 to 1.
        var spread: Float
    }

    /// What the weights read, each 0 to 1.
    struct Moment {
        /// How much of one hard hit it is, and how thick the drums come.
        var sharp: Float
        var drums: Float
        /// How driven the part is, and how near the most the track gets.
        var drive: Float
        var peak: Float
        /// How much of the look is one compact body.
        var body: Float
        /// The impacts that may run, by how far their levers let them.
        var open: [Kind: Float]
        /// The least size, for a moment that has one of its own.
        var least: Float = 0
        /// How near it is to the track's hardest hit, which takes the whole body and leans to a
        /// slam.
        var near: Float = 0
    }

    /// The smallest impact.
    static let leastSize: Float = 0.3
    /// How much of its weight an impact used just now loses, and the seconds it takes most of it
    /// back over.
    static let tires: Float = 0.9
    static let rested: Float = 75
    /// How much of the way to the largest each impact leaves the next, drawn, and the seconds that
    /// is forgotten over.
    static let grows: ClosedRange<Float> = 0.15...0.4
    static let shrinks: Float = 150
    /// The seconds of a whole intense part that charge the flock, drawn for each track, and those
    /// the charge leaks away over outside one.
    static let charges: ClosedRange<Float> = 40...130
    static let leaks: Float = 25
    /// How driven the music is from which it charges the flock, and wholly.
    static let intense: ClosedRange<Float> = 0.5...0.85
    /// How much more driven a part the map calls intense counts, at most.
    static let lends: Float = 0.3
    /// The chance a bar's first beat sets off an impact on a fully charged flock at rest, and what
    /// a loose flock adds, a hit within the bar counting for less.
    static let atRest: Float = 0.05
    static let whenLoose: Float = 1
    static let withinBar: Float = 0.2
    /// How much of their weight the others lose to the slam at the track's hardest hit: what it
    /// gets still differs from play to play.
    static let leansToSlam: Float = 0.5
    /// The bars a loose flock settles over, and how much charge an impact spends, drawn.
    static let looseBars: Float = 2.6
    static let spends: ClosedRange<Float> = 0.12...0.5
    /// How far off the middle an impact on a part is, and how much of the body it takes.
    static let places: ClosedRange<Float> = 0.45...0.8
    static let spans: ClosedRange<Float> = 0.5...0.85
    /// The size from which one of a run may break the body up into the next look, and its chance.
    static let breaksFrom: Float = 0.6
    static let breaks: Float = 0.35
    private static let salt: UInt32 = 0x0563_B16F

    private(set) var charge: Float = 0
    private(set) var loose: Float = 0
    private(set) var grown: Float = 0
    private var intense: Float = 0
    /// How lately each was used, 1 for now.
    private(set) var recent: [Kind: Float] = [:]
    private var random = SeededRandom(seed: salt)
    private var seed: UInt32?
    private var chargeSeconds: Float = 60

    /// A new track's own stream and leanings.
    mutating func start(seed: UInt32) {
        guard seed != self.seed else { return }
        self = Self()
        (self.seed, random) = (seed, SeededRandom(seed: seed ^ Self.salt))
        chargeSeconds = drawn(Self.charges)
    }

    private mutating func drawn(_ range: ClosedRange<Float>) -> Float {
        range.lowerBound + (range.upperBound - range.lowerBound) * random.next()
    }

    /// Steps the charge by `dt` where the music is as `intense` as that, 0 to 1, at a bar's length.
    mutating func step(intense: Float, bar: Float, dt: Float) {
        guard dt > 0 else { return }
        self.intense = intense
        charge = min(charge + intense * dt / chargeSeconds, 1)
        charge *= exp(-(1 - intense) * dt / Self.leaks)
        loose *= exp(-dt / (Self.looseBars * max(bar, 0.5)))
        grown *= exp(-dt / Self.shrinks)
        for kind in Kind.allCases {
            recent[kind, default: 0] *= exp(-dt / Self.rested)
        }
    }

    /// Whether a beat sets one off.
    mutating func strikes(isBar: Bool) -> Bool {
        let chance = intense * charge * charge * (Self.atRest + Self.whenLoose * loose)
        return random.next() < chance * (isBar ? 1 : Self.withinBar)
    }

    static func weight(_ kind: Kind, _ moment: Moment) -> Float {
        switch kind {
        case .comet: (0.6 + 0.5 * moment.drive) * (1 - 0.35 * moment.body)
        case .slam: (0.35 + 1.1 * moment.sharp) * (0.7 + 0.6 * moment.body)
        case .chain: (0.1 + 1.1 * moment.drums) * (0.75 + 0.5 * moment.body)
        // The whole body's, so for a part near the track's most intense.
        case .collision: 0.9 * moment.peak * moment.peak * (0.5 + 0.8 * moment.body)
        // Only a riser or a build has one (`StagedMoments`), and only the map foretells a flyby's
        // moment (`FlybyMoments`).
        case .snap, .flyby: 0
        }
    }

    /// The impact of `moment`, nil where none may run, and what it leaves behind.
    mutating func pick(_ moment: Moment) -> Call? {
        let others = (moment.open[.slam] ?? 0) > 0 ? 1 - Self.leansToSlam * moment.near : 1
        let choices = Kind.allCases.map { kind in
            (
                kind,
                Self.weight(kind, moment) * (moment.open[kind] ?? 0)
                    * readiness(kind) * (kind == .slam ? 1 : others)
            )
        }
        var left = random.next() * choices.reduce(0) { $0 + $1.1 }
        var picked: Kind?
        for (kind, weight) in choices where weight > 0 {
            picked = kind
            if left < weight { break }
            left -= weight
        }
        guard let kind = picked else { return nil }
        let own = moment.peak * (0.4 + 0.6 * grown) * drawn(0.6...1.1)
        let size = min(
            max(Self.leastSize + (1 - Self.leastSize) * own, moment.least), 1)
        // The smaller, the likelier on a part of the body than on all of it.
        let isAside = random.next() < (1.05 - size) * (1 - moment.near) && kind != .collision
        let call = Call(
            kind: kind, size: size, aside: isAside ? aside(size) : nil,
            spread: 0.35 + 0.5 * size * drawn(0.5...1))
        used(kind, size: size)
        return call
    }

    /// How readily the track goes to `kind` now: its leaning, less how lately it was used.
    func readiness(_ kind: Kind) -> Float {
        DropActs.leaning(100 + kind.rawValue, seed: seed ?? 0)
            * (1 - Self.tires * (recent[kind] ?? 0))
    }

    private mutating func aside(_ size: Float) -> Aside {
        let angle = 2 * Float.pi * random.next()
        let depth = 0.8 * (random.next() - 0.5)
        let across = (1 - depth * depth).squareRoot()
        return Aside(
            place: drawn(Self.places) * SIMD3(across * cos(angle), across * sin(angle), depth),
            span: drawn(Self.spans) * (0.8 + 0.4 * size))
    }

    /// The way of a comet past `place`: beside the body and not through its middle.
    mutating func wayPast(_ place: SIMD3<Float>) -> SIMD3<Float> {
        let out = simd_normalize(place)
        let any = FormBody.unit(random.next(), random.next())
        let along = any - 0.85 * simd_dot(any, out) * out
        return simd_length(along) > 0.1 ? simd_normalize(along) : FormBody.square(to: out)
    }

    /// One ran, picked here or not: it tires its kind, spends charge and loosens the flock.
    mutating func used(_ kind: Kind?, size: Float) {
        if let kind { recent[kind] = 1 }
        loose = max(loose, charge * drawn(0.4...1))
        charge = max(charge - drawn(Self.spends) * (0.4 + 0.6 * size), 0)
        grown += (1 - grown) * drawn(Self.grows)
    }

    mutating func breaksUp() -> Bool { random.next() < Self.breaks }

    /// What a snare's barrage or a burst takes of the charge: they are this part's hits.
    mutating func spend(_ share: Float) { charge *= 1 - min(max(share, 0), 1) }
}

extension Director {
    /// What the pick reads now (`ImpactPicks`), at the map's `position`, nil with none.
    func impactMoment(
        _ direction: Direction, at position: Double?, sharp: Float, _ base: TuningValues
    ) -> ImpactPicks.Moment {
        let drums = TrackCharacter.smooth(detonationCue.heat, 0.12...0.5)
        var open: [ImpactPicks.Kind: Float] = [:]
        open[.comet] = min(direction.orchestrated.directorComet, 1)
        open[.slam] = min(base.float(.slam), 1)
        // A chain needs drums to blow its pockets.
        open[.chain] = drums > 0 && !detonation.isBusy ? min(base.float(.chainDetonation), 1) : 0
        return ImpactPicks.Moment(
            sharp: sharp, drums: drums, drive: min(drive, 1),
            peak: impactPeak(at: position), body: impactBody, open: open)
    }

    /// How much of the look is one compact body.
    var impactBody: Float {
        min(max(Self.body(looks.look.formation), looks.shape.cells), 1)
    }

    /// How far the music charges the flock, 0 to 1: how driven it is, and in a part the map calls
    /// intense somewhat less will do.
    func impactDrive(at position: Double?) -> Float {
        let part = position.flatMap { at in
            plan.flatMap { $0.map.sections.isEmpty ? nil : $0.map.sections[$0.map.section(at: at)] }
        }
        let lent = min(part?.intensity ?? 0, drive + ImpactPicks.lends)
        return TrackCharacter.smooth(max(drive, lent), ImpactPicks.intense)
    }

    /// How near the music is to the most the track gets, 0 to 1: a part under its most intense, or
    /// with that still to come, keeps the full size for later.
    func impactPeak(at position: Double?) -> Float {
        guard let position, let sections = plan?.map.sections, !sections.isEmpty,
            let index = plan?.map.section(at: position)
        else { return min(drive, 1) * 0.85 }
        let most = max(sections.reduce(0) { max($0, $1.intensity) }, 0.1)
        let ahead = sections[index...].dropFirst().reduce(0) { max($0, $1.intensity) }
        let now = sections[index].intensity
        let part = TrackCharacter.smooth(now / most, 0.5...1)
        let waits = TrackCharacter.smooth((ahead - now) / most, 0...0.15)
        return part * min(0.4 + 0.6 * drive, 1) * (1 - 0.35 * waits)
    }

    /// Now and then a large one of a run on the whole body breaks it up into the next look, which
    /// mingles in over bars. Never a comet, which would cross the new look before it counts.
    mutating func breakUp(_ call: ImpactPicks.Call, loose: Float, base: TuningValues) {
        guard call.kind != .comet, call.aside == nil, call.size >= ImpactPicks.breaksFrom,
            loose > 0.15, !holdsLook,
            looks.mingle == nil, clock.beats - lookBeat >= Self.barBeats * 4,
            impacts.picks.breaksUp()
        else { return }
        changeForBurst(
            over: 4 * Float(Self.barBeats) * clock.beatSeconds, base: base, takeover: false)
    }

    /// Runs what the pick `call` says, on `direction` or in the flock's own impacts.
    mutating func run(_ call: ImpactPicks.Call, why: String, into direction: inout Direction) {
        direction.comet = 0
        direction.cometAside = CometAside()
        switch call.kind {
        case .comet:
            direction.comet = min(
                direction.orchestrated.directorComet * (0.8 + 0.6 * call.size), SnareBarrage.size)
            if let aside = call.aside {
                direction.cometAside.place = aside.place
                direction.cometAside.way = impacts.picks.wayPast(aside.place)
                direction.cometAside.width = 0.55 + 0.5 * aside.span
            }
        case .slam: impacts.slam(call.size, aside: call.aside, seed: trackSeed)
        case .chain: detonation.pick(force: call.size, spread: call.spread)
        case .collision, .snap, .flyby:
            // It parts over a bar and lands on the next bar's first beat.
            impacts.stage(
                .collision, size: call.size, lead: Float(Self.barBeats) * clock.beatSeconds,
                seed: trackSeed)
        }
        note(
            "\(why): \(call.kind)"
                + String(format: " %.2f", call.size) + (call.aside == nil ? "" : " to one side"))
    }
}
