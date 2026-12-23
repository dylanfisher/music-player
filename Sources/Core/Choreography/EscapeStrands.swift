import Foundation
import simd

/// Strands that escape far out (ADR 0490, ADR 0493, plan entry 4c). The owner, round 8, at
/// Tree Hopping 1:31: "wispy trails of particles extending far off in various directions ... to
/// make the space we are looking at seem much bigger"; at Gantz Graf 0:51: "strands/tendrils
/// extend way off in some directions - creating unique asymmetrical forms ... research on
/// Ikebana"; and on the first build: "should not be limited to two or three ... its a emergent
/// property where any number can extend any length".
///
/// No strand is drawn. Some showings of a look, drawn per change of look from a stream of the
/// track's seed, turn on an escape field over the ways out of the body: a narrow-peaked noise
/// that drifts slowly, leaning toward one drawn side (`EscapeStrandShaders`). Wherever the field
/// stands over the drawn share's threshold, particles at the body's edge are let go and pushed
/// out, as far as the peak is high, so the field has as many strands as peaks, none to many,
/// each its own length. Most showings turn it on not at all.
///
/// A showing is likelier where the part isn't calm (`PartReading`). The field's weight grows in
/// over a bar or two, holds, and falls back, eased; on a change of look or a new track a field
/// still out falls back first and the new draw grows in after, so no drawn value changes while
/// the weight is above 0. Escape Strands scales the chance, the reach and the pull; at 0 nothing
/// is drawn and the director is as before, bit for bit. Values in, values out.
package struct EscapeStrands {
    /// The field as the steer pass reads it; all 0 with none out.
    package struct Frame: Equatable, Sendable, CustomStringConvertible {
        /// How far the field acts, 0 to 1, times the lever: the push and the share of the
        /// bound given back.
        package var weight: Float = 0
        /// The unit way most strands leave by.
        package var side = SIMD3<Float>.zero
        /// The share of the ways whose field stands over the threshold, before the side's lean.
        package var share: Float = 0
        /// How far past the body's edge the highest peak carries its particles, in body radii,
        /// times the lever.
        package var reach: Float = 0
        /// The noise's cells per unit of way: larger gives more, narrower peaks.
        package var scale: Float = 0
        /// Where the noise is sampled from now, moving slowly, so the peaks wander and change.
        package var drift = SIMD3<Float>.zero
        /// The noise's own seed, under 2^16 so the shader's float holds it exactly.
        package var seed: Float = 0

        package var description: String {
            weight == 0
                ? "no strands"
                : "\(weight) side \(side) share \(share) reach \(reach) scale \(scale) "
                    + "drift \(drift) seed \(seed)"
        }
    }

    /// The chance a showing draws the field where the part suits it least and most: a part
    /// that isn't calm, loud and driven.
    static let chances: ClosedRange<Float> = 0.15...0.35
    /// The share of the ways over the threshold, drawn evenly in its logarithm: at the low end
    /// one or two narrow peaks, at the top many.
    static let shares: ClosedRange<Float> = 0.004...0.08
    /// How far past the edge the highest peak carries, in body radii, drawn evenly in its
    /// logarithm: some showings stay near the body, some reach well past the frame.
    static let reaches: ClosedRange<Float> = 1...6
    /// The noise's cells per unit of way.
    static let scales: ClosedRange<Float> = 2.5...5
    /// How fast the peaks wander, radians of way a second, at the drawn scale.
    static let drifts: ClosedRange<Float> = 0.015...0.05
    /// The bars the field waits after the change, grows, holds and falls back, and the least
    /// seconds it grows and falls back, so a fast track's strands still glide.
    static let waitBars: ClosedRange<Float> = 0...1.5
    static let growBars: ClosedRange<Float> = 1...2
    static let holdBars: ClosedRange<Float> = 8...24
    static let fallBars: Float = 2
    static let leastSeconds: Float = 2
    /// The stream's salt, apart from the director's own and every other showing's draw.
    static let salt: UInt32 = 0x0490_E5C4

    /// One drawn field: its values before the lever and its timing in seconds.
    struct Drawn {
        var side = SIMD3<Float>(1, 0, 0)
        var share: Float = 0
        var reach: Float = 0
        var scale: Float = 0
        var drift = SIMD3<Float>(0, 0, 0)
        var seed: Float = 0
        var wait: Float = 0
        var grow: Float = 1
        var hold: Float = 1
        var fall: Float = 1
    }

    enum Stage { case idle, waiting, growing, holding, falling }

    /// The field now, under the lever.
    private(set) var frame = Frame()
    /// Whether the last change of look drew a field.
    private(set) var drawn = false
    private(set) var shown: Drawn?
    private(set) var next: Drawn?
    private(set) var stage = Stage.idle
    private var clock: Float = 0
    private var from: Float = 0
    private var weight: Float = 0
    /// Where the noise is sampled from, moved by the shown field's drift.
    private var place = SIMD3<Float>.zero
    private var changes = 0
    private var random = SeededRandom(seed: 1)
    private var seed: UInt32?

    /// How well the part suits strands, 0 to 1: its energy and the music not calm.
    static func suit(calm: Float, energy: Float) -> Float {
        0.5 * min(max(energy, 0), 1) + 0.5 * (1 - min(max(calm, 0), 1))
    }

    /// The chance a showing at `suit` draws the field under Escape Strands `lever`.
    static func chance(suit: Float, lever: Float) -> Float {
        let lever = min(max(lever, 0), 1)
        return lever * (chances.lowerBound + (chances.upperBound - chances.lowerBound) * suit)
    }

    private static func lerp(_ range: ClosedRange<Float>, _ x: Float) -> Float {
        range.lowerBound + (range.upperBound - range.lowerBound) * x
    }

    private static func logLerp(_ range: ClosedRange<Float>, _ x: Float) -> Float {
        range.lowerBound * pow(range.upperBound / range.lowerBound, x)
    }

    private static func smooth(_ x: Float) -> Float {
        let x = min(max(x, 0), 1)
        return x * x * (3 - 2 * x)
    }

    /// Two numbers as a unit way, evenly over the sphere.
    private static func way(_ a: Float, _ b: Float) -> SIMD3<Float> {
        let z = 2 * a - 1
        let ring = (1 - z * z).squareRoot()
        let angle = 2 * Float.pi * b
        return SIMD3(ring * cos(angle), ring * sin(angle), z)
    }

    /// Draws a showing from the stream: the same count of numbers whatever it decides, so a
    /// showing's draw depends on the music at that showing alone.
    private mutating func draw(chance: Float, bar: Float) -> Drawn? {
        let roll = random.next()
        var drawn = Drawn()
        drawn.side = Self.way(random.next(), random.next())
        drawn.share = Self.logLerp(Self.shares, random.next())
        drawn.reach = Self.logLerp(Self.reaches, random.next())
        drawn.scale = Self.lerp(Self.scales, random.next())
        let drift = Self.lerp(Self.drifts, random.next()) * drawn.scale
        drawn.drift = Self.way(random.next(), random.next()) * drift
        drawn.seed = Float(Int(random.next() * 65_536) % 65_536)
        drawn.wait = Self.lerp(Self.waitBars, random.next()) * bar
        drawn.grow = max(Self.lerp(Self.growBars, random.next()) * bar, Self.leastSeconds)
        drawn.hold = Self.lerp(Self.holdBars, random.next()) * bar
        drawn.fall = max(Self.fallBars * bar, Self.leastSeconds)
        return roll < chance ? drawn : nil
    }

    /// Follows the director: a new seed starts the stream over; a new count of changes of look
    /// draws again, and a field still out falls back before the new one grows in; the course
    /// steps by `dt` on a beat `beat` long. `quiet` is a slow build's hold, which scales the
    /// chance and eases the shown field's share and reach.
    mutating func step(
        changes: Int, seed: UInt32, suit: Float, lever: Float, quiet: QuietBuild = QuietBuild(),
        beat: Float, dt: Float
    ) {
        let lever = min(max(lever, 0), 1)
        let newSeed = seed != self.seed
        if newSeed {
            self.seed = seed
            random = SeededRandom(seed: seed ^ Self.salt)
        }
        if newSeed || changes != self.changes {
            self.changes = changes
            next = draw(
                chance: Self.chance(suit: suit, lever: lever) * quiet.strandChance,
                bar: Float(Director.barBeats) * beat)
            drawn = next != nil
            switch stage {
            case .growing, .holding: (stage, clock, from) = (.falling, 0, weight)
            case .waiting: (stage, shown) = (.idle, nil)
            case .idle, .falling: break
            }
        }
        advance(dt: max(dt, 0))
        frame = Frame()
        guard lever > 0, let shown, weight > 0 else { return }
        frame = Frame(
            weight: weight * lever, side: shown.side, share: shown.share * quiet.strandShare,
            reach: shown.reach * lever * quiet.strandReach, scale: shown.scale, drift: place,
            seed: shown.seed)
    }

    /// Steps the course by `dt`, and the field's drift while it shows.
    private mutating func advance(dt: Float) {
        clock += dt
        if stage == .idle, let next {
            (shown, self.next, stage, clock, place) = (next, nil, .waiting, 0, .zero)
        }
        guard let shown else { return }
        place += shown.drift * dt
        switch stage {
        case .idle: weight = 0
        case .waiting:
            weight = 0
            if clock >= shown.wait { (stage, clock) = (.growing, 0) }
        case .growing:
            weight = Self.smooth(clock / shown.grow)
            if clock >= shown.grow { (stage, clock) = (.holding, 0) }
        case .holding:
            weight = 1
            if clock >= shown.hold { (stage, clock, from) = (.falling, 0, 1) }
        case .falling:
            weight = from * (1 - Self.smooth(clock / shown.fall))
            if clock >= shown.fall { (stage, weight, self.shown) = (.idle, 0, nil) }
        }
    }
}

extension Director {
    /// Steps the escaping strands (`EscapeStrands`) on the part at the map's `position`, nil
    /// with none, into `direction`. Out of line, so `step`'s frame stays small.
    @inline(never) mutating func stepEscapeStrands(
        _ direction: inout Direction, at position: Double?, _ base: TuningValues, _ dt: Float
    ) {
        let part = PartReading(plan: plan, position: position, live: intensity.value)
        escapeStrands.step(
            changes: looks.changes, seed: trackSeed,
            suit: EscapeStrands.suit(calm: shown.calm, energy: part.energy),
            lever: base.float(.escapeStrands), quiet: answerBudget.quiet,
            beat: clock.beatSeconds, dt: dt)
        direction.escapeStrands = escapeStrands.frame
    }
}
