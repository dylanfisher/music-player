import Foundation

/// A chain of detonations (ADR 0540, plan entry 4u): dense pockets of the flock go off one after
/// another. Each is drawn together first, then blown apart on a hit; the next pocket is found in
/// the flock's density near the last as it goes, and gathers under its blast until the next hit.
/// Each chain draws its own course (`Course`): how many, where its largest falls and how far the
/// others stand below it. This says when each pocket gathers and blows, how hard and how large;
/// where they are, the GPU finds (`DensePockets`), and the push is each particle's own
/// (`DetonationShaders`).
///
/// A chain starts on the director's word (`DetonationCue`) or by hand (`fire`), and none starts
/// while one runs or settles. Values in, values out.
package struct Detonation {
    /// The most pockets in a chain, all of which the pass may read at once, and the places the
    /// GPU keeps, enough that a new find never takes one still read.
    package static let most = 8
    package static let places = 16
    /// The pockets of a chain by hand. The drums' own goes on by chance, and may be one alone.
    static let counts: ClosedRange<Int> = 2...most
    /// How long a pocket takes to gather whole, and the least it has gathered when a hit may
    /// blow it, in seconds; a hit sooner is the same blast's.
    static let gatherSeconds: Float = 0.2
    static let leastGather: Float = 0.14
    /// The pockets' radius in body radii as they gather, drawn, and a blast's by its weight.
    static let radii: ClosedRange<Float> = 0.25...0.36
    static let blastRadii: ClosedRange<Float> = 0.22...0.62
    /// How fast a blast's push falls by its weight, and how long its hollow holds and closes
    /// over, each times up to `longestHold` for the heaviest, in seconds.
    static let blastSeconds: ClosedRange<Float> = 0.1...0.19
    static let hollowSeconds: Float = 0.35
    static let closeSeconds: Float = 0.7
    static let longestHold: Float = 2.2
    /// The beats with no hit after which the drums have stopped: a chain with no known end is
    /// over, as its last blast was the last hit's, and one by hand goes on at its own gaps.
    static let waitBeats: Float = 1.25
    /// How long after the last blast the flock settles, when no other impact starts.
    static let settleSeconds: Float = 4
    /// The beats between blasts fired by hand where no drum is heard, drawn from these.
    static let handGaps: [Float] = [0.25, 0.5, 0.5, 0.75, 1, 1.5]
    /// How hard the first chain of a set is, drawn, and how much harder each next one is, drawn
    /// for the set, up to 1. A set ends `setSeconds` after its last chain, or on a burst.
    static let firstForce: ClosedRange<Float> = 0.45...1
    static let rise: ClosedRange<Float> = 0.05...0.3
    static let setSeconds: Float = 45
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
        /// How large it is of the largest a chain may have, 0 to 1, once blown.
        var weight: Float = 0
        var isLast = false
        /// Seconds since it began to gather, and since it blew, nil before.
        var age: Float = 0
        var since: Float?
    }

    /// How a chain's blasts stand to one another, drawn anew for each.
    struct Course: Equatable {
        /// Where in the chain its largest falls, 0 its first and 1 its last.
        var crest: Float = 1
        /// How far either side of it the others are still large, in chain lengths.
        var width: Float = 0.3
        /// The weight of those far from it.
        var least: Float = 0.2

        /// The chance the largest is the last, with a known end, on whose beat it falls, and with
        /// none; else it falls anywhere.
        static let lastChance: (known: Float, unknown: Float) = (0.7, 0.35)

        static func draw(_ random: inout SeededRandom, hasEnd: Bool) -> Course {
            let isLast = random.next() < (hasEnd ? lastChance.known : lastChance.unknown)
            let place = random.next()
            return Course(
                crest: isLast ? 1 : place, width: 0.12 + 0.6 * random.next(),
                least: 0.05 + 0.6 * random.next())
        }

        /// The weight at `place`, 0 to 1, in the chain.
        func weight(_ place: Float) -> Float {
            let off = (place - crest) / width
            return least + (1 - least) * exp(-off * off)
        }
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
    /// Since a drum was heard, whether or not a chain runs, and since the chain began.
    private var sinceDrum = Float.infinity
    private var sinceStart: Float = 0
    private(set) var course = Course()
    /// How hard this chain is, and how much harder the set's next is; 0 before a set's first.
    private(set) var force: Float = 0
    private var rises: Float = 0
    /// The lever, at most 1.
    private var strength: Float = 1
    private var sinceLast = Float.infinity
    /// The beats a chain by hand waits for its next blast where no drum is heard.
    private var gap: Float = 0
    private var isByHand = false
    private var asked = false
    /// A chain picked among the impacts (`ImpactPicks`): its force and how likely it spreads.
    private var picked: (force: Float, spread: Float)?

    /// Whether a chain runs or its aftermath still settles.
    var isBusy: Bool { isBusy(1) }
    /// The same with `share` of the settling asked for.
    func isBusy(_ share: Float) -> Bool {
        isRunning || sinceLast < Self.settleSeconds * share
    }

    package init() {}

    /// Asks for a chain by hand, which starts at the next step unless one is busy.
    package mutating func fire() { asked = true }

    /// Asks for a chain of `force`, 0 to 1, each of whose blasts sets off another by the chance
    /// `spread`, which starts at the next step unless one is busy.
    mutating func pick(force: Float, spread: Float) { picked = (force, spread) }

    /// Starts a chain of the track's `seed`, of as many pockets as come before its known end, or
    /// drawn with none. Nothing while one is busy.
    private mutating func begin(seed: UInt32, hasEnd: Bool, spread: Float? = nil) {
        guard !isBusy else { return }
        chains &+= 1
        random = SeededRandom(seed: seed ^ Self.salt ^ (chains &* 0x9E37_79B9))
        var drawn = Self.counts.lowerBound + Int(random.next() * Float(Self.counts.count))
        if let spread {
            drawn = 1
            while drawn < Self.most, random.next() < spread { drawn += 1 }
        }
        count = hasEnd ? nil : drawn
        course = Course.draw(&random, hasEnd: hasEnd)
        gap = Self.handGaps[0]
        if force <= 0 || sinceLast > Self.setSeconds {
            force = Self.at(random.next(), Self.firstForce)
            rises = Self.at(random.next(), Self.rise)
        } else {
            force = min(force + rises, 1)
        }
        (isRunning, begun, earlier, isByHand) = (true, 0, [], false)
        (sinceHit, sinceStart) = (0, 0)
        gather()
    }

    /// Lets the chain go, its next pocket unblown, and starts the set over: for a burst.
    mutating func giveWay() {
        letGo()
        force = 0
    }

    private mutating func letGo() {
        guard isRunning else { return }
        (isRunning, sinceLast) = (false, 0)
    }

    /// Steps `dt` at Chain Detonation `lever`: `starts` starts a chain, whose end is known if
    /// `hasEnd`, `left` seconds on, and each blast of which sets off another by the chance `spread`
    /// where it isn't; a `hit` of 0 to 1 blows the pocket gathered, and `ends` the
    /// last. By hand the drums' hits blow them too, or `handGaps` where none is heard.
    package mutating func step(
        starts: Bool = false, hasEnd: Bool = false, hit: Float, ends: Bool = false,
        left: Float? = nil, spread: Float = 0.8, seed: UInt32, beat: Float, lever: Float, dt: Float
    ) {
        guard lever > 0 else {
            if frame != Frame() || isRunning || asked || picked != nil { self = Self() }
            return
        }
        guard dt > 0 else { return }
        frame.find = nil
        strength = min(lever, 1)
        sinceLast += dt
        sinceDrum = hit > 0 ? 0 : sinceDrum + dt
        for index in frame.pockets.indices { advance(index, dt) }
        let runs = isRunning
        frame.pockets.removeAll {
            $0.force.isNone && $0.before.isNone && !(runs && $0.since == nil)
        }
        if starts { begin(seed: seed, hasEnd: hasEnd, spread: spread) }
        if let picked, !isBusy {
            begin(seed: seed, hasEnd: false, spread: picked.spread)
            force = picked.force
        }
        picked = nil
        if asked {
            asked = false
            if !isBusy {
                begin(seed: seed, hasEnd: false)
                isByHand = true
            }
        }
        if isRunning {
            sinceHit += dt
            sinceStart += dt
            let beat = max(beat, 0.25)
            var hit = hit
            if sinceDrum >= Self.waitBeats * beat, count != nil {
                if isByHand {
                    hit = sinceHit >= gap * beat ? 0.55 + 0.45 * random.next() : 0
                } else {
                    letGo()
                }
            }
            if isRunning, let last = frame.pockets.last, last.since == nil,
                last.age >= Self.leastGather, hit > 0 || ends
            {
                let isLast = ends || count.map { begun >= $0 } == true
                // The most there may be, with an end to come: the last waits for it.
                if isLast || begun < Self.most {
                    let place =
                        isLast
                        ? 1
                        : count.map { Float(begun - 1) / Float(max($0 - 1, 1)) }
                            ?? sinceStart / max(sinceStart + (left ?? 0), 1e-3)
                    blow(ends ? max(hit, 0.8) : hit, weight: course.weight(place), last: isLast)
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

    /// Blows the pocket gathered on a `hit`, at its `weight` in the chain, and starts the next
    /// unless it is the `last`.
    private mutating func blow(_ hit: Float, weight: Float, last isLast: Bool) {
        let index = frame.pockets.count - 1
        let hit = hit * force
        let weight = weight * (0.3 + 0.7 * hit)
        frame.pockets[index].size = hit * (0.7 + 0.3 * weight) * strength
        frame.pockets[index].weight = weight
        frame.pockets[index].radius = Self.at(weight, Self.blastRadii)
        frame.pockets[index].since = 0
        frame.pockets[index].isLast = isLast
        frame.pockets[index].force = Self.force(frame.pockets[index])
        sinceHit = 0
        gap = Self.handGaps[Int(random.next() * Float(Self.handGaps.count))]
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

    private static func at(_ share: Float, _ range: ClosedRange<Float>) -> Float {
        range.lowerBound + (range.upperBound - range.lowerBound) * share
    }

    private static func force(_ pocket: Pocket) -> Force {
        let since = pocket.since ?? 0
        let blast = exp(-since / at(pocket.weight, blastSeconds))
        let holds = 1 + (longestHold - 1) * pocket.weight
        let open = TrackCharacter.smooth(since, 0...0.08)
        let closes = TrackCharacter.smooth(
            since, (hollowSeconds * holds)...((hollowSeconds + closeSeconds) * holds))
        return Force(
            gather: 0, blast: blast > 0.01 ? pocket.size * blast : 0,
            hollow: closes < 1 ? pocket.size * max(open, 1e-3) * (1 - closes) : 0)
    }
}
