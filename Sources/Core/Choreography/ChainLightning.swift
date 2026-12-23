import Analysis
import simd

/// Particle chain lightning (ADR 0266, superseding 99s tone-pass arcs): on a drop's burst or a
/// big accent, a strike seeds an excitation front near an active orb (or densest core) and jumps
/// cell-to-cell across the 64³ grid only through dense cells, branching into filaments and
/// flashing the particles it reaches hot white-violet over 0.3 to 1.2 s. At weight 0 it seeds
/// nothing and costs one uniform branch.
package struct ChainLightning {
    /// A burst this large, a drop's, strikes; so does an accent this strong with a pulse this
    /// sharp, by the weight's chance.
    static let bigBurst: Float = 1.3
    static let bigAccent: Float = 0.85
    static let sharpPulse: Float = 0.6
    /// Seconds from trigger to strike, and strike duration bounds (0.3 to 1.2 s).
    static let delay: Float = 0.12
    static let minDuration: Float = 0.35
    static let maxDuration: Float = 1.05
    /// Propagation speed across the 64³ grid in cells per second.
    package static let frontCellsPerSecond: Float = 56
    /// The seconds the flash fades out over at a strike's end, so it never drops in a frame.
    static let tailSeconds: Float = 0.15
    /// How far from an orb's shell a strike looks for its densest cell, and with no orb.
    static let nearReach: Float = 0.3
    static let anywhere: Float = 100
    /// The least seconds between strikes after a drop's and after an accent's.
    static let restAfterDrop: Float = 3
    static let restAfterAccent: Float = 6

    /// Whether a strike is currently propagating across the grid.
    package private(set) var isActive = false
    /// Seed position in world units, strike brightness weight, front speed, branch seed, and
    /// duration.
    package private(set) var origin = SIMD3<Float>.zero
    package private(set) var strength: Float = 0
    package private(set) var duration: Float = 0.6
    package private(set) var branchSeed: Float = 0
    /// 1 on the first frame of a strike, 0 thereafter.
    private(set) var seedPulse: Float = 0
    /// How far from `origin` the strike's first frame looks for its densest cell, in world
    /// units: near the orb it starts by, anywhere with none.
    private(set) var seedReach: Float = 0
    /// Whether this frame lights the cell the last one found.
    private(set) var seedLights = false
    /// What the swarm kernel reads of the seed: the reach on the first frame, -1 on the next,
    /// when the cell found lights, 0 otherwise.
    package var seedStage: Float { seedPulse > 0 ? seedReach : (seedLights ? -1 : 0) }

    private var random: SeededRandom
    private var wait: Float?
    private var age: Float?
    private var sinceStrike = Float.infinity
    private var isDrop = false
    /// The weight the strike struck with, which its flash keeps while the director moves the
    /// weight under it.
    private var struck: Float = 0
    private var wasSharp = false

    /// A strike's chance, length and place come from the track's `seed` (rule 5).
    package init(seed: UInt32) {
        random = SeededRandom(seed: seed ^ 0x0258_B017)
    }

    /// Steps `dt` seconds with the director's `burst` size, `accent`, `pulse`, `weight`, and
    /// the active `orbs`; an accent strikes only while `accentsAllowed`.
    package mutating func step(
        dt: Float, weight: Float, burst: Float, accent: Float, pulse: Float, orbs: [Orb],
        accentsAllowed: Bool
    ) {
        seedLights = seedPulse > 0
        seedPulse = 0
        guard weight > 0 else {
            if wait != nil || age != nil || isActive { reset() }
            return
        }
        if dt > 0 { sinceStrike += dt }
        if wait == nil, age == nil {
            let drop = burst >= Self.bigBurst && sinceStrike >= Self.restAfterDrop
            let sharp = accent >= Self.bigAccent && pulse >= Self.sharpPulse
            let begins = sharp && !wasSharp
            wasSharp = sharp
            let big =
                begins && sinceStrike >= Self.restAfterAccent && random.next() < weight
                && accentsAllowed
            if drop || big {
                wait = Self.delay
                isDrop = drop
            }
        }
        if let left = wait, dt > 0 {
            if left - dt > 0 {
                wait = left - dt
            } else {
                wait = nil
                age = 0
                sinceStrike = 0
                seedPulse = 1
                branchSeed = random.next()
                struck = weight
                duration =
                    Self.minDuration
                    + (Self.maxDuration - Self.minDuration) * (0.35 + 0.65 * random.next())
                (origin, seedReach) = Self.pickOrigin(orbs: orbs, random: &random)
            }
        }
        guard var currentAge = age else { return }
        if dt > 0 { currentAge += dt }
        guard currentAge < duration else {
            reset()
            return
        }
        age = currentAge
        isActive = true
        let fade = 1 - currentAge / duration
        let tail = min((duration - currentAge) / Self.tailSeconds, 1)
        strength = struck * (isDrop ? 1.0 : 0.75) * (0.35 + 0.65 * fade) * tail
    }

    /// Where a strike starts and how far from there it looks for its densest cell: by an orb's
    /// shell, or with no orb showing anywhere in the grid.
    private static func pickOrigin(orbs: [Orb], random: inout SeededRandom) -> (
        SIMD3<Float>, Float
    ) {
        let visible = orbs.filter { $0.axis.w > 0.05 }
        guard !visible.isEmpty else { return (.zero, anywhere) }
        let idx = min(Int(random.next() * Float(visible.count)), visible.count - 1)
        let pos = visible[idx].position
        let dist = simd_length(pos)
        let shell = min(2.4 * max(visible[idx].center.w, 0.07), dist)
        return (dist > 1e-4 ? pos - (pos / dist) * shell : pos, nearReach)
    }

    /// Finds and lights a running strike's first cell again, for a grid that lost its front.
    package mutating func seedAgain() {
        if isActive { seedPulse = 1 }
    }

    package mutating func reset() {
        wait = nil
        age = nil
        isActive = false
        origin = .zero
        strength = 0
        seedPulse = 0
        seedLights = false
    }
}
