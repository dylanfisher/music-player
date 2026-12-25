import Foundation
import simd

/// The big impacts that begin bars before the beat they land on (ADR 0566, plan entry 4u). In a
/// collision the body parts in two through the build, the halves fall into each other on the beat
/// and a ragged sheet sprays out sideways. In a snap the body is drawn out thin through a riser,
/// parts of it tear early on the drums, and on the beat it tears through and the pieces recoil. This
/// says when and which way; the forces are `CollisionShaders`' and `SnapShaders`'. In a flyby an unseen
/// mass passes, nearest on the beat, and draws the near side out into a tail (ADR 0577,
/// `FlybyPath`, `FlybyShaders`). Values in, values out.
package struct StagedImpact: Equatable, Sendable {
    package enum Kind: Int, CaseIterable, Sendable {
        case collision, snap, flyby
    }

    /// What the renderer takes, in body radii.
    package struct Frame: Equatable, Sendable, CustomStringConvertible {
        package var kind = Kind.collision
        /// How hard it holds the flock now and in the step before, 0 to 1.
        package var amount: Float = 0
        package var before: Float = 0
        /// The line it acts along as seen, right, up and toward the eye, of length 1.
        package var way = SIMD3<Float>(1, 0, 0)
        /// Seconds since it landed, less than 0 before.
        package var since: Float = 0
        /// How far the halves are parted or the body is drawn out, 0 to 1, and how far torn.
        package var drawn: Float = 0
        package var torn: Float = 0
        package var size: Float = 0
        /// A flyby's way, where along it the mass is, -1 at the start and 0 on the beat, and how much
        /// further it gets in a second.
        package var path = FlybyPath()
        package var along: Float = 0
        package var rate: Float = 0
        /// The seed of its ragged parts, a whole number a float holds, new with each.
        package var seed: Float = 0

        package init() {}

        package var description: String {
            amount > 0 || before > 0
                ? "\(kind) \(amount) way \(way) since \(since) drawn \(drawn) torn \(torn) "
                    + "size \(size) seed \(seed)" : "nothing staged"
        }
    }

    /// The seconds the halves fall for, the least from the start to the beat and by hand, and those
    /// after the beat that it still holds the flock, drawn.
    package static let fallSeconds: Float = 0.42
    static let leastLead: Float = 1.2
    static let handLead: Float = 2
    static let after: ClosedRange<Float> = 1.1...1.7
    static let outSeconds: Float = 0.6
    /// How far a collision's line leans out of the picture's plane, and a snap's: seen edge on a sheet
    /// would show as a line, and along itself a drawn-out body as a dot.
    static let leans: (collision: ClosedRange<Float>, snap: ClosedRange<Float>) =
        (0.35...0.65, 0...0.3)
    /// How long a flyby lasts past its beat, as a share of the time up to it, and where along it the
    /// pull is whole and where it starts to go.
    static let flownAfter: Float = 0.85
    static let pulls: ClosedRange<Float> = -0.25...0.25
    /// How far one drum tears a snap that is wholly drawn out, at most.
    static let tears: Float = 0.12
    /// The seconds either side of its beat a drop counts as the one it lands on.
    static let landing: Float = 0.12

    package private(set) var frame = Frame()
    /// The seconds from its start to its beat, and to its end, 0 for none.
    private(set) var lead: Float = 0
    private(set) var length: Float = 0

    package var isRunning: Bool { length > 0 }
    /// Whether it lands now, so that a drop on this beat is its own.
    var isLanding: Bool { isRunning && frame.kind != .flyby && abs(frame.since) <= Self.landing }
    /// How much of the flock's drums it takes: little while it gathers or a mass passes, all as it
    /// lands.
    var strike: Float {
        frame.amount * (frame.kind != .flyby && frame.since > -Self.fallSeconds ? 1 : 0.35)
    }

    /// Starts one of `kind` and `size`, 0 to 1, that lands `lead` seconds on.
    mutating func start(_ kind: Kind, size: Float, lead: Float, random: inout SeededRandom) {
        func drawn(_ range: ClosedRange<Float>) -> Float {
            range.lowerBound + (range.upperBound - range.lowerBound) * random.next()
        }
        let angle = 2 * Float.pi * random.next()
        let lean =
            drawn(kind == .collision ? Self.leans.collision : Self.leans.snap)
            * (random.next() < 0.5 ? -1 : 1)
        let across = (1 - lean * lean).squareRoot()
        self.lead = max(lead, Self.leastLead)
        frame = Frame()
        frame.kind = kind
        frame.way = SIMD3(across * cos(angle), across * sin(angle), lean)
        frame.since = -self.lead
        frame.size = min(max(size, 0.3), 1)
        frame.seed = Float(Int(random.next() * 1023) + 1)
        length = self.lead + drawn(Self.after)
        guard kind == .flyby else { return }
        frame.path = FlybyPath(random: &random)
        length = self.lead * (1 + Self.flownAfter)
    }

    /// Lets it go, eased: another takes the flock, or the music isn't where it was.
    mutating func letGo() {
        guard isRunning else { return }
        length = min(length, lead + frame.since + Self.outSeconds)
    }

    /// Steps by `dt` at the kind's `lever`, `toBeat` seconds from the beat it lands on where the map
    /// says, on a drum of size `hit`, 0 for none.
    mutating func step(lever: Float, toBeat: Float? = nil, hit: Float = 0, dt: Float) {
        guard isRunning || frame != Frame(), dt > 0 else { return }
        guard isRunning, lever > 0 else {
            self = Self()
            return
        }
        frame.before = frame.amount
        frame.since += dt
        if let toBeat, frame.since < 0 {
            // The played position is the clock; far off it, the music was sought or paused.
            if abs(-toBeat - frame.since) < 0.35 { frame.since = -toBeat } else { letGo() }
        }
        let since = lead + frame.since
        let left = length - since
        (frame.rate, frame.along) = (1 / lead, frame.since / lead)
        let held =
            frame.kind == .flyby
            ? (0.65 + 0.35 * frame.size)
                * TrackCharacter.smooth(frame.along, -1...Self.pulls.lowerBound)
                * (1 - TrackCharacter.smooth(frame.along, Self.pulls.upperBound...Self.flownAfter))
            : TrackCharacter.smooth(since, 0...min(0.4 * lead, 1.5))
        frame.amount =
            left <= 0
            ? 0 : min(lever, 1) * held * TrackCharacter.smooth(left, 0...Self.outSeconds)
        frame.drawn = frame.since < 0 ? min(since / max(0.85 * lead, 0.5), 1) : 1
        if frame.since < 0 {
            frame.torn = min(frame.torn + Self.tears * hit * frame.drawn * frame.drawn, 0.6)
        } else {
            frame.torn = 1
        }
        if left <= 0, frame.before == 0 { self = Self() }
    }
}

/// Where a track's map has room to stage a collision or a snap: laid once with the plan. A track's
/// largest drop, where something built up to it, may have a collision; a riser, a roll or a build
/// may end in a snap. Values in, values out.
enum StagedMoments {
    struct Moment: Equatable {
        var kind: StagedImpact.Kind
        /// Where its build starts, and the beat it lands on.
        var from: Double
        var lands: Double
        var size: Float
        var chance: Float

        /// The seconds from its start to its beat, at the least and the most.
        var leads: ClosedRange<Float> {
            guard kind == .flyby else { return StagedMoments.leads }
            return Float(FlybyMoments.leads.lowerBound)...Float(FlybyMoments.leads.upperBound)
        }

        private func stream(_ seed: UInt32) -> SeededRandom {
            SeededRandom(
                seed: seed ^ 0x0566_57A6 ^ UInt32(kind.rawValue + 1)
                    ^ (UInt32(truncatingIfNeeded: Int(lands * 1000)) &* 0x85EB_CA6B))
        }

        /// Its own draw of the track's `seed`, 0 to 1.
        func draw(_ seed: UInt32) -> Float {
            var random = stream(seed)
            return random.next()
        }

        /// When it starts: over most of its build, by a draw, for `leads` seconds.
        func starts(_ seed: UInt32) -> Double {
            let leads = self.leads
            var random = stream(seed)
            _ = random.next()
            let build = Float(lands - from) * (0.6 + 0.4 * random.next())
            return lands - Double(min(max(build, leads.lowerBound), leads.upperBound))
        }
    }

    /// The seconds from a start to its beat, at the least and the most.
    static let leads: ClosedRange<Float> = 1.6...12
    /// The chance of one at the largest drop, at a riser's or a roll's end and at a build's.
    static let collisionChance: Float = 0.85
    static let riserChance: Float = 0.5
    static let buildChance: Float = 0.4
    /// The track from which none is staged, by how gentle it is (`SlowChange.gentle`).
    static let gentlest: Float = 0.5
    /// A drop this many seconds past a riser's end is what it rises to.
    static let toDrop = 1.5

    static func laid(_ plan: SongPlan) -> [Moment] {
        let map = plan.map
        var made: [Moment] = []
        let drops = plan.events.filter { $0.isDrop && $0.found != .swell }
        for drop in drops where drop.size >= 1 {
            // The quieter part before it, where nothing in it is named.
            let part = map.sections.last { $0.endSeconds <= drop.seconds + 1 }
            let builds = part.map { $0.kind == .build || $0.kind == .breakdown } == true
            let from = [
                drop.reading?.buildStart, drop.cue, drop.from, builds ? part?.startSeconds : nil,
            ].compactMap { $0 }.min()
            guard let from, from < drop.seconds else { continue }
            made.append(
                Moment(
                    kind: .collision, from: from, lands: drop.seconds, size: 1,
                    chance: collisionChance))
        }
        func snap(_ from: Double, _ end: Double, chance: Float) {
            let drop = drops.first { $0.seconds >= end - 0.3 && $0.seconds < end + toDrop }
            let lands =
                drop?.seconds ?? map.beat.grid(at: end).map {
                    $0.seconds(ofBeat: $0.nearestBeat(to: end))
                }
                ?? end
            guard lands - from >= Double(leads.lowerBound),
                // One that would run on through a drop isn't that drop's build.
                !drops.contains(where: { $0.seconds > from && $0.seconds < lands - 0.1 }),
                !made.contains(where: { $0.kind == .snap && abs($0.lands - lands) < 2 })
            else { return }
            let intensity = map.frame(at: min(lands + 1, map.durationSeconds)).intensity
            made.append(
                Moment(
                    kind: .snap, from: from, lands: lands,
                    size: max(drop?.size ?? 0, 0.4 + 0.5 * intensity), chance: chance))
        }
        for moment in map.deep?.moments ?? [] where moment.kind == .riser || moment.kind == .roll {
            if let end = moment.endSeconds { snap(moment.seconds, end, chance: riserChance) }
        }
        for section in map.sections where section.kind == .build {
            snap(section.startSeconds, section.endSeconds, chance: buildChance)
        }
        return made
    }
}
