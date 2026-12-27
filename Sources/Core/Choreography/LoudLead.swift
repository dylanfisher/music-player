import Analysis
import Foundation

/// Where a loud part is led by its drums, or has none and strains, over a track (ADR 0556, plan
/// entry 4af), each second 0 to 1: how fierce it is (`FierceParts`) times how far its drums stand
/// over the voice and the bass, or how far they are gone. What a track does much of the time isn't
/// its solo, so each counts for less where it is common. Values in, values out.
struct LoudLeads {
    /// The drums' strength over the voice's and the bass's from which they lead.
    static let over: ClosedRange<Float> = 0.05...0.25
    /// The drums' share of their usual strength over which a loud part no longer strains.
    static let gone: ClosedRange<Float> = 0.1...0.4
    /// The mean over a track above which each counts for less.
    static let common: Float = 0.15

    private(set) var drums: [Float] = []
    private(set) var strain: [Float] = []

    init(map: SongMap, fierce: FierceParts, usualDrums: Float?) {
        guard fierce.free > 0, let usualDrums, let layers = map.layers, let kit = layers.drums
        else { return }
        let seconds = 0..<SoundLayers.secondCount(durationSeconds: map.durationSeconds)
        let loud = seconds.map { fierce.value(at: Double($0) + 0.5) }
        drums = seconds.map { second in
            let others = [layers.voice, layers.bass].compactMap {
                $0?.strength(at: Double(second))
            }
            let over = kit.strength(at: Double(second)) - (others.max() ?? 0)
            return loud[second] * TrackCharacter.smooth(over, Self.over)
        }
        strain = seconds.map { second in
            let share = kit.strength(at: Double(second)) / usualDrums
            return loud[second] * (1 - TrackCharacter.smooth(share, Self.gone))
        }
        (drums, strain) = (Self.rarer(drums), Self.rarer(strain))
    }

    private static func rarer(_ values: [Float]) -> [Float] {
        let mean = values.reduce(0, +) / Float(max(values.count, 1))
        return mean > common ? values.map { $0 * common / mean } : values
    }

    /// How far the drums lead and the part strains at `position`.
    func at(_ position: Double) -> (drums: Float, strain: Float) {
        guard !drums.isEmpty else { return (0, 0) }
        let second = min(max(Int(position), 0), drums.count - 1)
        return (drums[second], strain[second])
    }
}

/// What is loud takes the picture (ADR 0556). The owner, round 16, on Perc's "Tension" at 3:12:
/// "more focus on obvious drum physics"; on "Can't Buy Love" at 0:46: "a guitar being played so
/// quickly with a really dark sound. the visualization should reflect the intensity".
///
/// Where the drums lead (`LoudLeads`) the flock's own motion steps back, most while no drum
/// sounds, so each hit moves a body that stands still: a kick throws it out, a snare is a gust
/// across it, from the other side each time, and a tom, or a hit the tracker can't name, one from
/// a side of its own. Hits that come quickly are one gesture (`Gesture`, round 23): each gust goes
/// on from the last one's way, which turns slowly, and takes the dense places and some of the
/// particles on the side it comes from, not the whole body; a solo's hits keep more of their own
/// side and more of the body. The gust is a drop's push (`DropActs`), whose lobes and particles each take
/// their own share, and gives way to a drop's own act. A loud part with no drums strains: the
/// flock is drawn out and sheared by turns, each drawn anew, and its grain roughens. Hard music
/// loses color and light and holds its edge hard. Forces and light only, and no
/// camera. At Loud Takes the Picture 0 nothing changes. Values in, values out.
struct LoudLead {
    enum Hit { case kick, snare, tom, other }

    /// The seconds the reading comes in and goes over, and lets go over at a drop.
    static let eases: (up: Float, down: Float, dropped: Float) = (0.35, 0.6, 0.08)
    /// At a whole lead: the share of the flock's speed taken away while no drum sounds, over how
    /// much of a beat after a hit it goes, and of the noise and the flow at all times.
    static let still: Float = 0.7
    static let stills: ClosedRange<Float> = 0.2...0.7
    static let quietNoise: Float = 0.75
    static let quietFlow: Float = 0.6
    /// How hard each hit's gust takes hold, and its seconds in, held and out.
    static let gusts: [Hit: Float] = [.kick: 0.35, .snare: 0.85, .tom: 0.6, .other: 0.45]
    static let gust: (into: Float, held: Float, out: Float) = (0.035, 0.05, 0.16)
    /// The same in a quick run; and how far a whole solo's hits stay their own, from which lead.
    static let quickGust: (into: Float, held: Float, out: Float) = (0.12, 0.12, 0.35)
    static let soloOwn: Float = 0.5
    /// How far a hit takes a part of the flock as a quick run's does even alone, less in a solo.
    static let part: Float = 0.85
    static let solos: ClosedRange<Float> = 0.5...0.95
    /// The gust still running at which the next takes its place, and the seconds after a named hit
    /// or an unnamed one in which an onset is the same one.
    static let replaces: Float = 0.3
    static let sameSeconds: Float = 0.12
    /// A whole kick's throw out of the body, a share of a drop's, and the seconds it falls over.
    static let thrown: Float = 0.5
    static let throwSeconds: Float = 0.1
    /// Straining: the beats of one pull, how hard, and how much rougher the grain is.
    static let pulls: ClosedRange<Float> = 1...3
    static let pullSizes: ClosedRange<Float> = 0.35...0.75
    static let rough: Float = 2
    /// In hard music, at a whole lead: the shares of the color and, under drums, whose hits light
    /// what they throw, of the light taken away; and how hard the track must be. A loud part of any
    /// track gets a part of it.
    static let gray: Float = 0.75
    /// The seconds of it over which most of the color comes back, and how much of it: held for a
    /// minute, an orange without its color is a brown.
    static let wears: ClosedRange<Float> = 3...8
    static let worn: Float = 0.75
    static let oneHue: Float = 0.7
    static let dims: Float = 0.3
    static let hards: ClosedRange<Float> = 0.25...0.65
    static let leastDark: Float = 0.6
    static let salt: UInt32 = 0x0556_F1E2

    /// How far the drums lead and the part strains now, eased.
    private(set) var drums: Float = 0
    private(set) var strain: Float = 0
    /// How hard the edge is held, times the lever.
    private(set) var edge: Float = 0
    /// How many seconds the picture has been taken for, run down half as fast once it isn't,
    /// so a drop between two such parts doesn't start it over.
    private(set) var held: Float = 0
    /// Whether this step answered a hit, and how many have been, for the tests.
    private(set) var struck = false
    private(set) var hits = 0
    private(set) var frame = DropActs.Frame()
    /// The gust's strength and age; or the pull's, with its length.
    private var gustSize: Float = 0
    /// What was left of the last gust as this one started, and the seconds this one takes.
    private var tail: Float = 0
    private var lasts = gust
    private(set) var gesture = Gesture()
    private var age: Float = .infinity
    private var pull: (size: Float, age: Float, seconds: Float)?
    private var sinceHit: Float = .infinity
    private var throwing: Float = 0
    private var side: Float = 1
    private var last = SIMD3<Float>.zero
    private var random = SeededRandom(seed: 1)
    private var seed: UInt32?

    var isIn: Bool { drums > 0 || strain > 0 }

    /// What a step reads.
    struct Moment {
        var drums: Float
        var strain: Float
        /// This step's hit and the way a tom goes, in the camera's plane.
        var hit: Hit?
        var way = SIMD2<Float>(0, 1)
        var onsets = SIMD3<Float>.zero
        /// How much harder a drop's run-up makes a hit, 0 to 1.
        var harder: Float = 0
        /// Whether a drop has just landed, which takes the picture back at once.
        var dropped = false
        /// Whether a hit may be answered now, and the push may be used.
        var isFree = true
        var hasPush = true
        var beat: Float = 0.5
    }

    /// Steps `dt` at `moment` in the track of `seed`.
    mutating func step(_ moment: Moment, seed: UInt32, dt: Float) {
        if seed != self.seed {
            (self.seed, random) = (seed, SeededRandom(seed: seed ^ Self.salt))
        }
        defer { last = moment.onsets }
        struck = false
        guard dt > 0 else { return }
        let down = moment.dropped ? Self.eases.dropped : Self.eases.down
        func ease(_ value: inout Float, _ to: Float) {
            let target = moment.dropped ? 0 : to
            value += (target - value) * SongCues.share(dt, target > value ? Self.eases.up : down)
            if target == 0, value < 1e-3 { value = 0 }
        }
        ease(&drums, moment.drums)
        ease(&strain, moment.strain)
        let taken = max(drums, strain) > 0.2
        held = min(max(held + (taken ? dt : -dt / 2), 0), Self.wears.upperBound)
        (sinceHit, age) = (sinceHit + dt, age + dt)
        gesture.step(dt: dt)
        throwing *= exp(-dt / Self.throwSeconds)
        if throwing < 1e-3 { throwing = 0 }
        var hit = moment.hit
        if hit == nil, sinceHit >= Self.sameSeconds,
            FlockEvents.isOnset(moment.onsets.y, after: last.y)
                || FlockEvents.isOnset(moment.onsets.z, after: last.z)
        {
            hit = .other
        }
        if let hit, moment.isFree, drums > 0.05 { strike(hit, moment) }
        stepPull(moment, dt: dt)
        push(moment)
    }

    private mutating func strike(_ hit: Hit, _ moment: Moment) {
        let size = min(drums * (0.75 + 0.5 * moment.harder), 1)
        (sinceHit, struck) = (0, true)
        hits += 1
        let own = Self.soloOwn * TrackCharacter.smooth(drums, Self.solos)
        gesture.start(alone: own)
        if hit == .kick { throwing = max(throwing, size) }
        guard moment.hasPush, frame.amount < Self.replaces else { return }
        var way: SIMD2<Float>
        switch hit {
        case .kick: way = SIMD2(random.next() - 0.5, 1)
        case .snare:
            side = -side
            way = SIMD2(side, 0.7 * random.next() - 0.35)
        case .tom: way = moment.way
        case .other:
            let turn = 2 * Float.pi * random.next()
            way = SIMD2(cos(turn), sin(turn))
        }
        way /= max((way * way).sum().squareRoot(), 1e-3)
        (pull, age, tail) = (nil, 0, frame.amount)
        gustSize = min(Self.gusts[hit]! * size * (0.8 + 0.4 * random.next()), 1)
        let asked = Self.across(way, depth: 0.5 * random.next() - 0.25)
        let quick = gesture.quick
        // A quick run keeps its lobes, so the same places of the body go on moving.
        aim(
            .push, gesture.turn(toward: asked, random: &random),
            quick: max(quick, Self.part * (1 - own)), keeps: quick > 0)
        func mixed(_ slow: Float, _ fast: Float) -> Float { slow + (fast - slow) * quick }
        lasts = (
            mixed(Self.gust.into, Self.quickGust.into), mixed(Self.gust.held, Self.quickGust.held),
            mixed(Self.gust.out, Self.quickGust.out)
        )
    }

    private static func across(_ way: SIMD2<Float>, depth: Float) -> SIMD3<Float> {
        let across = (1 - depth * depth).squareRoot()
        return SIMD3(across * way.x, across * way.y, depth)
    }

    private mutating func aim(
        _ act: DropActs.Act, _ way: SIMD3<Float>, quick: Float, keeps: Bool = false
    ) {
        (frame.act, frame.way) = (act, way)
        frame.seed = Float(Int(random.next() * 4095) + 1)
        if !keeps { frame.lobes = frame.seed }
        frame.quick = quick
    }

    /// Draws the next pull once the last is out.
    private mutating func stepPull(_ moment: Moment, dt: Float) {
        pull?.age += dt
        if let now = pull, now.age >= now.seconds { pull = nil }
        guard pull == nil, strain > 0.08, age > lasts.into + lasts.held + lasts.out,
            moment.hasPush
        else { return }
        func drawn(_ range: ClosedRange<Float>) -> Float {
            range.lowerBound + (range.upperBound - range.lowerBound) * random.next()
        }
        pull = (drawn(Self.pullSizes), 0, drawn(Self.pulls) * moment.beat)
        let turn = 2 * Float.pi * random.next()
        aim(
            random.next() < 0.5 ? .stretch : .turn,
            Self.across(SIMD2(cos(turn), sin(turn)), depth: 1.2 * random.next() - 0.6), quick: 0)
    }

    /// The push now: a gust, or a pull that tightens slowly and lets go fast.
    private mutating func push(_ moment: Moment) {
        frame.before = frame.amount
        let held = lasts.into + lasts.held
        var amount: Float = 0
        if let pull {
            let into = pull.age / pull.seconds
            amount =
                strain * (pull.size + 0.2 * moment.harder)
                * TrackCharacter.smooth(into, 0...0.7) * (1 - TrackCharacter.smooth(into, 0.8...1))
        } else if age < held + lasts.out {
            amount =
                (tail + (gustSize - tail) * TrackCharacter.smooth(age, 0...lasts.into))
                * (1 - TrackCharacter.smooth(age, held...held + lasts.out))
        }
        frame.amount = moment.hasPush ? amount : 0
    }

    /// Puts it on `direction` at `lever`, in music `hard`, 0 to 1, a beat of `beat` seconds; the
    /// push only where it `hasPush`.
    mutating func apply(
        to direction: inout Direction, lever: Float, hard: Float, beat: Float, hasPush: Bool
    ) {
        let (drums, strain) = (drums * lever, strain * lever)
        let dark = Self.leastDark + (1 - Self.leastDark) * TrackCharacter.smooth(hard, Self.hards)
        edge = dark * max(drums, strain)
        guard isIn || frame.amount > 0 || frame.before > 0 else { return }
        if hasPush, frame.amount > 0 || frame.before > 0 {
            direction.dropAct = frame
            direction.dropAct.amount *= lever
            direction.dropAct.before *= lever
        }
        let since = sinceHit / max(beat, 0.1)
        let still = drums * TrackCharacter.smooth(since, Self.stills)
        direction.topSpeed = MomentAnswer.scaled(
            direction.topSpeed, 1 - Self.still * still, in: .topSpeed)
        direction.scaleNoise((1 - Self.quietNoise * drums) * (1 + Self.rough * strain))
        for path in [\Direction.flowSpeed, \.pathSpeed, \.flowStrength, \.orbSpin] {
            direction[keyPath: path] *= 1 - Self.quietFlow * drums
        }
        if throwing > 0 { direction.letOut(Self.thrown * throwing * lever) }
        direction.hueBand *= 1 - Self.oneHue * edge
        // Two palettes mixing for a minute under it left the picture pale.
        let mixing = direction.look.palettesMixing * direction.schemeShare
        let gray = Self.gray * (1 - Self.worn * TrackCharacter.smooth(held, Self.wears))
        direction.saturation *= 1 - gray * edge * (1 - mixing)
        // Steady: light that rose on each hit would flash the whole picture four times a second.
        direction.light *= 1 - Self.dims * dark * drums
        direction.loudLead = max(drums, strain)
    }
}

extension Director {
    /// Steps what a loud part's own sound does to the picture (`LoudLead`) and a drop's run-up
    /// (`DropRunUp`) at the map's `position`, nil with none, after every other answer to a hit.
    /// Out of line, so `step`'s frame stays small.
    @inline(never) mutating func stepLoudLead(
        _ direction: inout Direction, _ features: LiveFeatures, at position: Double?,
        _ base: TuningValues, _ dt: Float
    ) {
        let named = drumHit(direction)
        takePicture(&direction, features, named, at: position, base, dt)
        stepRunUp(&direction, hit: named != nil || loud.struck, at: position, base, dt)
    }

    private mutating func takePicture(
        _ direction: inout Direction, _ features: LiveFeatures, _ named: LoudLead.Hit?,
        at position: Double?, _ base: TuningValues, _ dt: Float
    ) {
        let beat = clock.beatSeconds
        let lever = min(base.float(.loudLead), 1)
        guard lever > 0 else {
            loud = LoudLead()
            return
        }
        let leads = position.flatMap { plan?.loudLeads.at($0) } ?? (drums: 0, strain: 0)
        let open = (1 - min(max(heldShare(direction), 0), 1)) * (1 - runUp.hush)
        let playing: Float = isIdle ? 0 : open
        let act = dropMoves.acts.frame
        let hasPush = act.amount == 0 && act.before == 0 && !macro.isActive
        loud.step(
            LoudLead.Moment(
                drums: leads.drums * playing, strain: leads.strain * playing, hit: named,
                way: direction.snareWay * (direction.snareTwist < 0 ? -1 : 1),
                onsets: features.isTapped ? features.onsets : .zero,
                harder: max(runUp.hardens, heardSnare.figure.most),
                dropped: sinceBurst < beat,
                isFree: direction.burst == 0 && direction.comet == 0 && !impacts.isRunning
                    && sinceBurst >= CameraCuts.afterBurstBeats * beat,
                hasPush: hasPush, beat: beat), seed: trackSeed, dt: dt)
        loud.apply(
            to: &direction, lever: lever, hard: shown.hardness, beat: beat, hasPush: hasPush)
    }

    /// The drum `direction` answers this step, nil for none.
    private func drumHit(_ direction: Direction) -> LoudLead.Hit? {
        let hits = heardSnare.verbs.hits
        if hits.tom > 0 { return .tom }
        if direction.snareTwist != 0 { return .snare }
        return direction.kickWave > 0 ? .kick : nil
    }
}
