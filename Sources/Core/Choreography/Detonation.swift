import Foundation

/// A chain of detonations (ADR 0540, 0594; plan entry 4u): dense pockets of the flock go off one
/// after another, each set off by the last one's front where the flock is dense and driven enough.
/// This says what the music gives a chain: the hit that starts it, the drums that go on striking,
/// and its heat, which leaves it over a few beats. How many go off, where, when and how large
/// follows on the GPU from the flock's own density (`DensePockets`), so nothing here knows it.
///
/// A chain starts on the director's word (`DetonationCue`) or by hand (`fire`), and none starts
/// while one runs or settles. Values in, values out.
package struct Detonation {
    /// How many beats the heat leaves over, by how likely a blast is to spread, and the heat
    /// under which nothing more is set off.
    static let heatBeats: ClosedRange<Float> = 2...6
    static let leastHeat: Float = 0.25
    /// The heat a chain with a known end keeps until it.
    static let keptHeat: Float = 0.5
    /// The beats with no hit after which the drums have stopped, and how much faster the heat
    /// then leaves a chain they set off.
    static let waitBeats: Float = 1.25
    static let cools: Float = 2.5
    /// The hit a chain starts on where no drum is heard: by hand, or on a drop.
    static let handHit: Float = 0.85
    /// How late the drum on a chain's known end may be and still set off its last blasts.
    static let endSeconds: Float = 0.12
    /// How long after the last blast the flock settles, when no other impact starts, and how long
    /// the largest blast may still push it.
    static let settleSeconds: Float = 4
    static let pushSeconds: Float = 2.5
    /// How hard the first chain of a set is, drawn, and how much harder each next one is, drawn
    /// for the set, up to 1. A set ends `setSeconds` after its last chain, or on a burst.
    static let firstForce: ClosedRange<Float> = 0.7...1
    static let rise: ClosedRange<Float> = 0.05...0.3
    static let setSeconds: Float = 45
    /// How much of the picture a chain has while it runs on after its first blast.
    static let running: Float = 0.35
    private static let salt: UInt32 = 0x0540_DE70

    /// What the GPU's chain reads of the music in a step.
    package struct Frame: Equatable, Sendable, CustomStringConvertible {
        /// Whether any of its blasts may still push the flock.
        package var isAlive = false
        /// Whether a new chain starts in this step, on `hit`.
        package var starts = false
        /// Whether pockets it lit may still go off, and whether a front may light more.
        package var runs = false
        package var spreads = false
        /// The drum struck in this step, 0 to 1, by how loud it is and how hard the chain is.
        package var hit: Float = 0
        /// 1 as a chain starts, down to `leastHeat`.
        package var heat: Float = 0
        package var force: Float = 0
        /// Whether drums are heard, on whose hits the pockets then wait.
        package var hasDrums = false
        package var beat: Float = 0.5
        /// The lever, at most 1.
        package var strength: Float = 0
        /// Each chain's own, a whole number a float holds.
        package var seed: Float = 0
        /// How far the chain has the picture, eased: the panel's marker, and what the other
        /// drums' answers give way by.
        package var amount: Float = 0

        package init() {}

        package var description: String {
            isAlive || amount > 0 ? "amount \(amount) heat \(heat)" : "no detonation"
        }
    }

    package private(set) var frame = Frame()
    private var random = SeededRandom(seed: salt)
    private var chains: UInt32 = 0
    private(set) var isRunning = false
    private var heat: Float = 0
    private var beats: Float = 0
    /// Since a drum was heard, whether or not a chain runs, since the chain began, and since it
    /// ended.
    private var sinceDrum = Float.infinity
    private var sinceStart = Float.infinity
    private var sinceLast = Float.infinity
    /// Since the chain's known end came, nil before.
    private var sinceEnd: Float?
    /// How hard this chain is, and how much harder the set's next is; 0 before a set's first.
    private(set) var force: Float = 0
    private var rises: Float = 0
    /// The last drum heard.
    private var lastHit: Float = 0
    /// Whether drums set the chain off, which then cools as they stop.
    private var isDrummed = false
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

    /// Asks for a chain of `force`, 0 to 1, each of whose blasts sets off others as readily as
    /// `spread`, 0 to 1, which starts at the next step unless one is busy.
    mutating func pick(force: Float, spread: Float) { picked = (force, spread) }

    /// Starts a chain of the track's `seed`. Nothing while one is busy.
    private mutating func begin(seed: UInt32, spread: Float) -> Bool {
        guard !isBusy else { return false }
        chains &+= 1
        random = SeededRandom(seed: seed ^ Self.salt ^ (chains &* 0x9E37_79B9))
        frame.seed = Float(Int(random.next() * 4095))
        if force <= 0 || sinceLast > Self.setSeconds {
            force = Self.at(random.next(), Self.firstForce)
            rises = Self.at(random.next(), Self.rise)
        } else {
            force = min(force + rises, 1)
        }
        (isRunning, heat, beats) = (true, 1, Self.at(spread, Self.heatBeats))
        (sinceStart, sinceEnd, frame.starts) = (0, nil, true)
        return true
    }

    /// Lets the chain go, what it lit not yet blown fading, and starts the set over: for a burst.
    mutating func giveWay() {
        letGo()
        force = 0
    }

    private mutating func letGo() {
        guard isRunning else { return }
        (isRunning, sinceLast) = (false, 0)
    }

    /// Steps `dt` at Chain Detonation `lever`: `starts` starts a chain on the drum `hit`, 0 to 1,
    /// that spreads as readily as `spread`; with `hasEnd` it keeps hot until `ends`, whose drum
    /// blows what is lit and lights nothing more.
    package mutating func step(
        starts: Bool = false, hasEnd: Bool = false, hit: Float, ends: Bool = false,
        spread: Float = 0.8, seed: UInt32, beat: Float, lever: Float, dt: Float
    ) {
        guard lever > 0 else {
            if frame != Frame() || isRunning || asked || picked != nil { self = Self() }
            return
        }
        guard dt > 0 else { return }
        let beat = max(beat, 0.25)
        frame.starts = false
        sinceLast += dt
        sinceStart += dt
        sinceDrum = hit > 0 ? 0 : sinceDrum + dt
        if hit > 0 { lastHit = hit }
        let hasDrums = sinceDrum < Self.waitBeats * beat
        var hit = hit
        if starts, begin(seed: seed, spread: spread) { isDrummed = true }
        if let picked, begin(seed: seed, spread: picked.spread) {
            (force, isDrummed) = (picked.force, true)
        }
        if asked, begin(seed: seed, spread: spread) {
            isDrummed = hasDrums
        }
        (picked, asked) = (nil, false)
        if frame.starts, hit <= 0 { hit = hasDrums ? lastHit : Self.handHit }
        if isRunning, !frame.starts {
            let faster = isDrummed && !hasDrums ? Self.cools : 1
            heat *= exp(-dt * faster / (beats * beat))
            if hasEnd || sinceEnd != nil { heat = max(heat, Self.keptHeat) }
            if ends || sinceEnd != nil { sinceEnd = sinceEnd.map { $0 + dt } ?? 0 }
        }
        frame.hit = hit * force
        (frame.heat, frame.force, frame.beat) = (heat, force, beat)
        (frame.hasDrums, frame.strength) = (hasDrums, min(lever, 1))
        (frame.runs, frame.spreads) = (isRunning, isRunning && sinceEnd == nil)
        if heat < Self.leastHeat || sinceEnd.map({ hit > 0 || $0 >= Self.endSeconds }) == true {
            letGo()
        }
        frame.isAlive = isRunning || sinceLast < Self.pushSeconds
        follow(beat: beat, dt)
    }

    /// Eases how far the chain has the picture: whole on its first blast, then less, so the rest
    /// of the drums are answered through it.
    private mutating func follow(beat: Float, _ dt: Float) {
        let first = exp(-max(sinceStart - 0.25, 0) / beat)
        let aim =
            isRunning || sinceStart < 0.5
            ? frame.strength * (Self.running + (1 - Self.running) * first) : 0
        frame.amount += (aim - frame.amount) * SongCues.share(dt, aim > frame.amount ? 0.1 : 0.5)
        if aim == 0, frame.amount < 1e-3 { frame.amount = 0 }
    }

    private static func at(_ share: Float, _ range: ClosedRange<Float>) -> Float {
        range.lowerBound + (range.upperBound - range.lowerBound) * share
    }
}
