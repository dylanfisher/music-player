import Foundation

/// The spin a flock carries (ADR 0546), a property of it and not a sequence. A look that turns
/// takes some from each thing that hits it, a swell, a drop or a kick, by its size and mostly the
/// way it already turns, sometimes against it; the particles it throws off, its own drag and quiet
/// music take it away. Nothing is counted and no speed ends it: the faster it goes the less the
/// form holds it (`apply`), and the likelier a hit makes it slip, by how much and for how long
/// drawn each time. What comes of that is the forces' (`MomentumShaders`), and often it only
/// runs down. The store lives on through a change of look. Values in, values out.
struct Momentum {
    /// The spin a hit of size 1 gives, in radians a second, and a kick's share of one.
    static let gain: Float = 0.75
    static let kickShare: Float = 0.025
    /// The chance a hit comes against the spin.
    static let against: Float = 0.16
    /// The seconds it runs down over in full music and in none, and the drag of what flies off,
    /// which grows with the spin.
    static let runsDown = (loud: Float(60), quiet: Float(32))
    static let drag: Float = 0.02
    /// The spin over which a hit comes to make it slip, how likely at most, how far, and the
    /// seconds it slips for.
    static let slips: ClosedRange<Float> = 0.3...1.8
    static let slipChance: Float = 0.8
    static let slipSize: ClosedRange<Float> = 0.25...1
    static let slipSeconds: ClosedRange<Float> = 1.2...4.5
    /// How much of the form's hold the spin takes, and a whole slip.
    static let loosens: Float = 0.35
    static let letsGo: Float = 0.85
    static let most: Float = 3
    private static let salt: UInt32 = 0x0546_5B14

    /// How much of a look turns, by its formation: those that go round an axis.
    static func turning(_ formation: Formation) -> Float {
        switch formation {
        case .torus, .vortex, .galaxy: 1
        case .subFlocks, .rings, .mobius, .torusKnot: 0.8
        case .helix, .nova, .sphere: 0.5
        default: 0
        }
    }

    private(set) var frame = MomentumFrame()
    /// The spin, in radians a second, signed.
    private(set) var spin: Float = 0
    private(set) var slip: Float = 0
    private var slipFade: Float = 1
    private var share: Float = 0
    private var random = SeededRandom(seed: salt)
    private var hits: Float = 0

    mutating func startTrack(seed: UInt32) { random = SeededRandom(seed: seed ^ Self.salt) }

    private mutating func within(_ range: ClosedRange<Float>) -> Float {
        range.lowerBound + (range.upperBound - range.lowerBound) * random.next()
    }

    /// Steps `dt`: a `hit` of this size now, 0 for none, in a look that `turns`, 0 to 1, in music
    /// at `level`, 0 to 1.
    mutating func step(hit: Float, turns: Float, level: Float, dt: Float) {
        guard dt > 0 else { return }
        share += (turns - share) * SongCues.share(dt, 2)
        if share < 1e-3, turns == 0 { share = 0 }
        // A look that turns no way takes none, and what it carried runs down.
        if hit > 0, share > 0.05 {
            let size = min(hit, 1.3)
            let fast = TrackCharacter.smooth(abs(spin), Self.slips)
            let way: Float = spin == 0 ? (random.next() < 0.5 ? -1 : 1) : (spin < 0 ? -1 : 1)
            let isAgainst = random.next() < Self.against
            let push = Self.gain * size * (0.5 + random.next())
            let slipped = random.next() < Self.slipChance * fast * min(size, 1)
            // How it holds as the hit lands is new each time.
            hits = Float(Int(random.next() * 4095) + 1)
            if slipped {
                // A small one shakes only a little loose.
                let how = within(Self.slipSize) * (0.3 + 0.7 * min(size, 1))
                slip = max(slip, how)
                slipFade = within(Self.slipSeconds)
                // What flies off takes its spin along.
                spin *= 1 - how * (0.25 + 0.6 * random.next())
            }
            spin += (isAgainst ? -way : way) * push
            spin = min(max(spin, -Self.most), Self.most)
        }
        let seconds =
            Self.runsDown.quiet + (Self.runsDown.loud - Self.runsDown.quiet) * min(max(level, 0), 1)
        spin -= spin * min((1 / seconds + Self.drag * abs(spin)) * dt, 1)
        slip -= slip * SongCues.share(dt, slipFade)
        if abs(spin) < 1e-3 { spin = 0 }
        if slip < 1e-3 { slip = 0 }
        let shown = spin * share
        // Eased, so a hit against it turns it round through rest.
        frame.before = frame.spin
        frame.spin += (shown - frame.spin) * SongCues.share(dt, 0.35)
        if shown == 0, abs(frame.spin) < 1e-3 { frame.spin = 0 }
        (frame.slip, frame.seed) = (slip * share, hits)
    }

    /// The form's hold on a flock that spins: weaker the faster, and while it slips.
    func apply(_ direction: inout Direction) {
        let fast = TrackCharacter.smooth(abs(frame.spin), Self.slips)
        let hold = (1 - Self.loosens * fast) * (1 - Self.letsGo * frame.slip)
        guard hold < 1 else { return }
        direction.look.shape.shapes.first.weight *= hold
        direction.look.shape.shapes.second.weight *= hold
        direction.look.shape.rings *= hold
        direction.orbAttraction *= 0.4 + 0.6 * hold
    }
}

/// What the renderer takes of a flock's spin each frame (`Momentum`).
package struct MomentumFrame: Equatable, Sendable, CustomStringConvertible {
    /// The spin about the formations' axis now and in the step before, in radians a second.
    package var spin: Float = 0
    package var before: Float = 0
    /// How far it slips its form's hold, 0 to 1.
    package var slip: Float = 0
    /// Where round it the hold is weak, new with each hit.
    package var seed: Float = 0

    package init() {}

    package var description: String {
        spin != 0 || slip > 0 ? "spin \(spin) slip \(slip) seed \(seed)" : "no spin"
    }
}

extension Director {
    /// Steps the flock's spin (`Momentum`) on what hits it this frame: a burst, a comet, or
    /// the kick as it is drawn. A compression holds the flock still and it hits nothing, and a
    /// cannon shapes the rings itself, so the spin eases off while one is up.
    @inline(never) mutating func stepMomentum(
        _ direction: inout Direction, _ base: TuningValues, _ dt: Float
    ) {
        let lever = min(base.float(.momentum), 1)
        guard lever > 0 else {
            if dropMoves.momentum.frame != MomentumFrame() { dropMoves.momentum = Momentum() }
            return
        }
        let burst = direction.burst / max(base.float(.directorBurst), 0.1)
        let hit = max(
            burst, direction.comet > 0 ? 0.3 : 0, Momentum.kickShare * min(direction.kickWave, 1))
        let wasSlipping = dropMoves.momentum.slip
        dropMoves.momentum.step(
            hit: hit,
            turns: lever * Momentum.turning(looks.look.formation)
                * (1 - min(heldShare(direction), 1))
                * (1 - min(direction.cannon.amount, 1)),
            level: drive, dt: dt)
        let now = dropMoves.momentum
        if now.slip > wasSlipping {
            note(String(format: "the spin slips by %.2f, %.2f rad/s left", now.slip, now.spin))
        }
        now.apply(&direction)
        direction.momentum = now.frame
    }
}
