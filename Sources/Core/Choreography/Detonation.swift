import Foundation

/// A chain of detonations (ADR 0540, plan entry 4u): dense pockets of the flock go off one after
/// another. Each is drawn together first, then blown apart on a hit; the next pocket is found in
/// the flock's density near the last as it goes, and gathers under its blast until the next hit.
/// The last is the largest and leaves the longest hollow. This says when each pocket gathers and
/// blows, how hard and how large; where they are, the GPU finds (`DensePockets`), and the push
/// is each particle's own (`DetonationShaders`).
///
/// A chain starts on the director's word (`DetonationCue`) or by hand (`fire`), and none starts
/// while one runs or settles. Values in, values out.
package struct Detonation {
    /// The most pockets in a chain, all of which the pass may read at once, and the places the
    /// GPU keeps, enough that a new find never takes one still read.
    package static let most = 8
    package static let places = 16
    /// The pockets of a chain with no known end.
    static let counts: ClosedRange<Int> = 4...6
    /// How long a pocket takes to gather whole, and the least it has gathered when a hit may
    /// blow it, in seconds; a hit sooner is the same blast's.
    static let gatherSeconds: Float = 0.2
    static let leastGather: Float = 0.14
    /// The pockets' radius in body radii, drawn, and the last's.
    static let radii: ClosedRange<Float> = 0.25...0.36
    static let lastRadius: Float = 0.6
    /// How fast a blast's push falls, the last's, and how long its hollow holds and closes over,
    /// each a last's times `lastHold`, in seconds.
    static let blastSeconds: Float = 0.11
    static let lastBlastSeconds: Float = 0.19
    static let hollowSeconds: Float = 0.35
    static let closeSeconds: Float = 0.7
    static let lastHold: Float = 2.2
    /// The beats with no hit after which the last pocket goes off.
    static let waitBeats: Float = 1
    /// How long after the last blast the flock settles, when no other impact starts.
    static let settleSeconds: Float = 4
    /// The seconds between blasts fired by hand, drawn from these, and before the last one.
    static let handGaps: [Float] = [0.17, 0.24, 0.34]
    static let handLastGap: Float = 0.42
    private static let salt: UInt32 = 0x0540_DE70

    /// How a pocket acts now, each 0 to 1: drawn together, blown apart, held hollow.
    package struct Force: Equatable, Sendable {
        package var gather: Float = 0
        package var blast: Float = 0
        package var hollow: Float = 0
        var isNone: Bool { gather <= 0 && blast <= 0 && hollow <= 0 }
    }

    package struct Pocket: Equatable, Sendable {
        /// Which of the GPU's `places` holds where it is.
        package var place = 0
        /// In body radii.
        package var radius: Float = 0
        /// Its ragged front's seed, a whole number a float holds.
        package var seed: Float = 0
        package var force = Force()
        /// The force of the step before, for a flock steered by halves.
        package var before = Force()
        var size: Float = 0
        var isLast = false
        /// Seconds since it began to gather, and since it blew, nil before.
        var age: Float = 0
        var since: Float?
    }

    /// A pocket to find in the density this step.
    package struct Find: Equatable, Sendable {
        /// Where its place goes, and the places of the chain's pockets before it, the last one
        /// first, near which and off which it is.
        package var place: Int
        package var earlier: [Int]
        package var seed: UInt32
    }

    package struct Frame: Equatable, Sendable, CustomStringConvertible {
        package var pockets: [Pocket] = []
        package var find: Find?
        /// How far the chain has the picture, eased: the panel's marker, and what the other
        /// drums' answers give way by.
        package var amount: Float = 0

        package init() {}

        package var description: String {
            amount > 0 || !pockets.isEmpty
                ? "amount \(amount) pockets \(pockets.map(\.force))" : "no detonation"
        }
    }

    package private(set) var frame = Frame()
    private var random = SeededRandom(seed: salt)
    private var chains: UInt32 = 0
    private var found = 0
    private var earlier: [Int] = []
    /// The chain's pockets begun, and how many it has, nil for as many as come before `ends`.
    private var begun = 0
    private var count: Int?
    private(set) var isRunning = false
    private var sinceHit: Float = 0
    /// The lever, at most 1.
    private var strength: Float = 1
    private var sinceLast = Float.infinity
    /// The gaps still to come of a chain by hand, the next last.
    private var gaps: [Float] = []
    private var isByHand = false
    private var asked = false

    /// Whether a chain runs or its aftermath still settles.
    var isBusy: Bool { isRunning || sinceLast < Self.settleSeconds }

    package init() {}

    /// Asks for a chain by hand, which starts at the next step unless one is busy.
    package mutating func fire() { asked = true }

    /// Starts a chain of the track's `seed`, of as many pockets as come before its known end, or
    /// drawn with none. Nothing while one is busy.
    private mutating func begin(seed: UInt32, hasEnd: Bool) {
        guard !isBusy else { return }
        chains &+= 1
        random = SeededRandom(seed: seed ^ Self.salt ^ (chains &* 0x9E37_79B9))
        let span = Float(Self.counts.count)
        let drawn = Self.counts.lowerBound + Int(random.next() * span)
        count = hasEnd ? nil : drawn
        (isRunning, begun, earlier, isByHand) = (true, 0, [], false)
        sinceHit = 0
        gather()
    }

    /// Lets the chain go, its next pocket unblown: for a burst.
    mutating func letGo() {
        guard isRunning else { return }
        (isRunning, sinceLast, gaps) = (false, 0, [])
    }

    /// Steps `dt` at Chain Detonation `lever`: `starts` starts a chain, whose end is known if
    /// `hasEnd`; a `hit` of 0 to 1 blows the pocket gathered, and `ends` or a wait of
    /// `waitBeats` the last.
    package mutating func step(
        starts: Bool = false, hasEnd: Bool = false, hit: Float, ends: Bool = false, seed: UInt32,
        beat: Float, lever: Float, dt: Float
    ) {
        guard lever > 0 else {
            if frame != Frame() || isRunning || asked { self = Self() }
            return
        }
        guard dt > 0 else { return }
        frame.find = nil
        strength = min(lever, 1)
        sinceLast += dt
        for index in frame.pockets.indices { advance(index, dt) }
        let runs = isRunning
        frame.pockets.removeAll {
            $0.force.isNone && $0.before.isNone && !(runs && $0.since == nil)
        }
        if starts { begin(seed: seed, hasEnd: hasEnd) }
        if asked {
            asked = false
            if !isBusy {
                begin(seed: seed, hasEnd: false)
                isByHand = true
                gaps = (0..<(count ?? Self.counts.upperBound)).map { _ in
                    Self.handGaps[Int(random.next() * Float(Self.handGaps.count))]
                }
                gaps[0] = Self.handLastGap
            }
        }
        if isRunning {
            sinceHit += dt
            var (hit, ends) = (hit, ends)
            if isByHand {
                hit = gaps.last.map { sinceHit >= $0 } == true ? 1 : 0
            } else if sinceHit >= Self.waitBeats * max(beat, 0.25) {
                ends = true
            }
            if let last = frame.pockets.last, last.since == nil,
                last.age >= Self.leastGather, hit > 0 || ends
            {
                let isLast = ends || count.map { begun >= $0 } == true
                // The most there may be, with an end to come: the last waits for it.
                if isLast || begun < Self.most {
                    blow(max(hit, isLast ? 0.8 : 0) * strength, last: isLast)
                }
            }
        }
        let aim: Float = isRunning || sinceLast < 0.5 ? min(lever, 1) : 0
        frame.amount += (aim - frame.amount) * SongCues.share(dt, aim > 0 ? 0.1 : 0.6)
        if aim == 0, frame.amount < 1e-3 { frame.amount = 0 }
    }

    /// A new pocket, whose place this step finds.
    private mutating func gather() {
        var pocket = Pocket()
        found = (found + 1) % Self.places
        pocket.place = found
        let radii = Self.radii
        pocket.radius =
            radii.lowerBound + (radii.upperBound - radii.lowerBound) * random.next()
        pocket.seed = Float(Int(random.next() * 4095))
        frame.pockets.append(pocket)
        frame.find = Find(
            place: found, earlier: earlier, seed: UInt32(random.next() * 65_535))
        earlier.insert(found, at: 0)
        begun += 1
    }

    /// Blows the pocket gathered, and starts the next unless it is the `last`.
    private mutating func blow(_ size: Float, last isLast: Bool) {
        let index = frame.pockets.count - 1
        frame.pockets[index].size = size
        frame.pockets[index].since = 0
        frame.pockets[index].isLast = isLast
        if isLast { frame.pockets[index].radius = Self.lastRadius }
        frame.pockets[index].force = Self.force(frame.pockets[index])
        sinceHit = 0
        if !gaps.isEmpty { gaps.removeLast() }
        if isLast {
            (isRunning, sinceLast) = (false, 0)
        } else {
            gather()
        }
    }

    private mutating func advance(_ index: Int, _ dt: Float) {
        var pocket = frame.pockets[index]
        pocket.before = pocket.force
        pocket.age += dt
        if let since = pocket.since {
            pocket.since = since + dt
            pocket.force = Self.force(pocket)
        } else if isRunning {
            pocket.force.gather =
                strength * TrackCharacter.smooth(pocket.age, 0...Self.gatherSeconds)
        } else {
            // Let go unblown: it eases off.
            pocket.force.gather = max(pocket.force.gather - dt / Self.gatherSeconds, 0)
        }
        frame.pockets[index] = pocket
    }

    private static func force(_ pocket: Pocket) -> Force {
        let since = pocket.since ?? 0
        let blast = exp(-since / (pocket.isLast ? lastBlastSeconds : blastSeconds))
        let holds = pocket.isLast ? lastHold : 1
        let open = TrackCharacter.smooth(since, 0...0.08)
        let closes = TrackCharacter.smooth(
            since, (hollowSeconds * holds)...((hollowSeconds + closeSeconds) * holds))
        return Force(
            gather: 0, blast: blast > 0.01 ? pocket.size * blast : 0,
            hollow: closes < 1 ? pocket.size * max(open, 1e-3) * (1 - closes) : 0)
    }
}
