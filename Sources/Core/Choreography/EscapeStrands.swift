import Foundation
import simd

/// Strands that escape far out (ADR 0490, plan entry 4c). The owner, round 8, at Tree Hopping
/// 1:31: "wispy trails of particles extending far off in various directions ... to make the
/// space we are looking at seem much bigger ... allow and encourage, not a hardfast rule"; at
/// Gantz Graf 0:51: "strands/tendrils extend way off in some directions - creating unique
/// asymmetrical forms ... research on Ikebana". Some showings of a look, drawn per change of look
/// from a stream of the track's seed, draw two or three far points on one side of the body, at
/// lengths in Ikebana's ratio of about 1, 3/4 and 9/16 and at uneven ways out. A thin share of
/// the particles is pulled out to each along a loose stream (`EscapeStrandShaders`), and falls
/// back under the body's own forces as the strand's weight eases away. Most showings draw none.
///
/// A showing is likelier where the part isn't calm (`PartReading`). Each strand grows in over a
/// bar or two, holds, and falls back, eased; on a change of look or a new track a strand still
/// out falls back first and the new draw's grows in after, so its point never moves while it
/// pulls. The points drift slowly about their ways, so the streams curve and sway. Escape
/// Strands scales the chance, the length and the pull; at 0 nothing is drawn and the director
/// is as before, bit for bit. Values in, values out.
package struct EscapeStrands {
    /// One strand as the steer pass reads it: `tip` xyz its far point and `bend` xyz the
    /// curve's middle point, both in the body's radii from its centre; `tip.w` its weight, 0 to
    /// 1, which pulls its share out and frees it from the bound; `bend.w` the stream's width at
    /// the body, in the body's radii.
    package struct Strand: Equatable, Sendable {
        package var tip = SIMD4<Float>.zero
        package var bend = SIMD4<Float>.zero
    }

    /// The three strands' slots, a weight of 0 for an empty one.
    package struct Frame: Equatable, Sendable, CustomStringConvertible {
        package var strands = [Strand](repeating: Strand(), count: EscapeStrands.slots)

        /// The largest weight of the three, 0 with none out.
        package var weight: Float { strands.reduce(0) { max($0, $1.tip.w) } }

        package var description: String {
            weight == 0
                ? "no strands" : strands.map { "\($0.tip) \($0.bend)" }.joined(separator: " ")
        }
    }

    static let slots = 3
    /// The chance a showing draws strands where the part suits them least and most: a part
    /// that isn't calm, loud and driven.
    static let chances: ClosedRange<Float> = 0.15...0.35
    /// The chance a drawing has three strands, not two.
    static let threeChance: Float = 0.5
    /// The strands' lengths, as shares of the longest (Ikebana's 1, 3/4 and 9/16).
    static let ratios: [Float] = [1, 0.75, 0.5625]
    /// How far past the body's edge the longest strand's point lies, in the body's radii.
    static let longest: ClosedRange<Float> = 1.5...2
    /// How far from the side's way each strand leaves, radians: all within a cap of 55
    /// degrees, a fifth of the sphere of directions.
    static let leaving: ClosedRange<Float> = 0.2...0.95
    /// The bars a strand waits after the change, grows, holds and falls back, and the least
    /// seconds it grows and falls back, so a fast track's strands still glide.
    static let waitBars: ClosedRange<Float> = 0...1.5
    static let growBars: ClosedRange<Float> = 1...2
    static let holdBars: ClosedRange<Float> = 8...24
    static let fallBars: Float = 2
    static let leastSeconds: Float = 2
    /// How far each point sways about its way, radians, and over how many seconds once.
    static let sway: Float = 0.25
    static let swaySeconds: ClosedRange<Float> = 24...48
    /// How far the curve's middle stands off the straight line, as a share of the strand's
    /// length, and the stream's width at the body, in the body's radii.
    static let bow: ClosedRange<Float> = 0.15...0.35
    static let widths: ClosedRange<Float> = 0.05...0.1
    /// The stream's salt, apart from the director's own and every other showing's draw.
    static let salt: UInt32 = 0x0490_E5C4

    /// One drawn strand: its way out, its length past the edge before the lever, its timing in
    /// seconds and its sway.
    struct Drawn {
        var side = SIMD3<Float>(1, 0, 0)
        var way = SIMD3<Float>(1, 0, 0)
        var swayAxis = SIMD3<Float>(0, 1, 0)
        var length: Float = 0
        var bow: Float = 0
        var width: Float = 0
        var wait: Float = 0
        var grow: Float = 1
        var hold: Float = 1
        var fall: Float = 1
        var swayRate: Float = 0
        var swayPhase: Float = 0
    }

    enum Stage { case idle, waiting, growing, holding, falling }

    /// A slot: the strand it shows, where it is in its course, and the strand drawn to follow.
    struct Slot {
        var shown: Drawn?
        var next: Drawn?
        var stage = Stage.idle
        var clock: Float = 0
        var from: Float = 0
        var weight: Float = 0
    }

    /// The strands now, under the lever.
    private(set) var frame = Frame()
    /// Whether the last change of look drew strands, and how many.
    private(set) var drawn = 0
    private(set) var slots = [Slot](repeating: Slot(), count: slots)
    private var changes = 0
    private var random = SeededRandom(seed: 1)
    private var seed: UInt32?
    private var seconds: Float = 0

    /// How well the part suits strands, 0 to 1: its energy and the music not calm.
    static func suit(calm: Float, energy: Float) -> Float {
        0.5 * min(max(energy, 0), 1) + 0.5 * (1 - min(max(calm, 0), 1))
    }

    /// The chance a showing at `suit` draws strands under Escape Strands `lever`.
    static func chance(suit: Float, lever: Float) -> Float {
        let lever = min(max(lever, 0), 1)
        return lever * (chances.lowerBound + (chances.upperBound - chances.lowerBound) * suit)
    }

    private static func lerp(_ range: ClosedRange<Float>, _ x: Float) -> Float {
        range.lowerBound + (range.upperBound - range.lowerBound) * x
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

    /// Two unit ways square to `way` and each other.
    private static func across(_ way: SIMD3<Float>) -> (SIMD3<Float>, SIMD3<Float>) {
        let other: SIMD3<Float> = abs(way.y) < 0.9 ? SIMD3(0, 1, 0) : SIMD3(1, 0, 0)
        let first = simd_normalize(simd_cross(way, other))
        return (first, simd_cross(way, first))
    }

    /// Draws a showing from the stream: the same count of numbers whatever it decides, so a
    /// showing's draw depends on the music at that showing alone.
    private mutating func draw(suit: Float, lever: Float, bar: Float) -> [Drawn?] {
        let roll = random.next()
        let three = random.next() < Self.threeChance
        let side = Self.way(random.next(), random.next())
        let (first, second) = Self.across(side)
        let longest = Self.lerp(Self.longest, random.next())
        // The longest goes to any of the slots, the shorter ones after it in a drawn turn.
        let turn = Int(random.next() * Float(Self.slots)) % Self.slots
        var azimuth = 2 * Float.pi * random.next()
        var strands = [Drawn?](repeating: nil, count: Self.slots)
        let count = roll < Self.chance(suit: suit, lever: lever) ? (three ? 3 : 2) : 0
        for index in 0..<Self.slots {
            var strand = Drawn()
            let leaving = Self.lerp(Self.leaving, random.next())
            let way = cos(azimuth) * first + sin(azimuth) * second
            strand.side = side
            strand.way = simd_normalize(cos(leaving) * side + sin(leaving) * way)
            strand.swayAxis = simd_normalize(simd_cross(strand.way, way))
            // Uneven gaps round the side, so no two pairs of strands part alike.
            azimuth += 2 * Float.pi / 3 * (0.6 + 0.8 * random.next())
            strand.length = longest * Self.ratios[(index + turn) % max(count, 1)]
            strand.bow = Self.lerp(Self.bow, random.next())
            strand.width = Self.lerp(Self.widths, random.next())
            strand.wait = Self.lerp(Self.waitBars, random.next()) * bar
            strand.grow = max(Self.lerp(Self.growBars, random.next()) * bar, Self.leastSeconds)
            strand.hold = Self.lerp(Self.holdBars, random.next()) * bar
            strand.fall = max(Self.fallBars * bar, Self.leastSeconds)
            strand.swayRate = 2 * Float.pi / Self.lerp(Self.swaySeconds, random.next())
            strand.swayPhase = 2 * Float.pi * random.next()
            if index < count { strands[index] = strand }
        }
        return strands
    }

    /// Follows the director: a new seed starts the stream over; a new count of changes of look
    /// draws again, and a strand still out falls back before the new one grows in its slot;
    /// each course steps by `dt` on a beat `beat` long.
    mutating func step(
        changes: Int, seed: UInt32, suit: Float, lever: Float, beat: Float, dt: Float
    ) {
        let lever = min(max(lever, 0), 1)
        let newSeed = seed != self.seed
        if newSeed {
            self.seed = seed
            random = SeededRandom(seed: seed ^ Self.salt)
        }
        if newSeed || changes != self.changes {
            self.changes = changes
            let fresh = draw(suit: suit, lever: lever, bar: Float(Director.barBeats) * beat)
            drawn = fresh.compactMap { $0 }.count
            for index in slots.indices {
                slots[index].next = fresh[index]
                switch slots[index].stage {
                case .growing, .holding:
                    (slots[index].stage, slots[index].clock) = (.falling, 0)
                    slots[index].from = slots[index].weight
                case .waiting:
                    (slots[index].stage, slots[index].shown) = (.idle, nil)
                case .idle, .falling: break
                }
            }
        }
        if dt > 0 { seconds += dt }
        for index in slots.indices { Self.advance(&slots[index], dt: max(dt, 0)) }
        frame = Self.frame(of: slots, lever: lever, seconds: seconds)
    }

    /// Steps `slot`'s course by `dt`.
    private static func advance(_ slot: inout Slot, dt: Float) {
        slot.clock += dt
        if slot.stage == .idle, let next = slot.next {
            (slot.shown, slot.next, slot.stage, slot.clock) = (next, nil, .waiting, 0)
        }
        guard let shown = slot.shown else { return }
        switch slot.stage {
        case .idle: slot.weight = 0
        case .waiting:
            slot.weight = 0
            if slot.clock >= shown.wait { (slot.stage, slot.clock) = (.growing, 0) }
        case .growing:
            slot.weight = smooth(slot.clock / shown.grow)
            if slot.clock >= shown.grow { (slot.stage, slot.clock) = (.holding, 0) }
        case .holding:
            slot.weight = 1
            if slot.clock >= shown.hold { (slot.stage, slot.clock, slot.from) = (.falling, 0, 1) }
        case .falling:
            slot.weight = slot.from * (1 - smooth(slot.clock / shown.fall))
            if slot.clock >= shown.fall {
                (slot.stage, slot.weight, slot.shown) = (.idle, 0, nil)
            }
        }
    }

    /// The steer pass's strands from `slots` under `lever`, `seconds` into the sway.
    private static func frame(of slots: [Slot], lever: Float, seconds: Float) -> Frame {
        var frame = Frame()
        guard lever > 0 else { return frame }
        for (index, slot) in slots.enumerated() {
            guard let shown = slot.shown, slot.weight > 0 else { continue }
            let angle = sway * sin(shown.swayRate * seconds + shown.swayPhase)
            let way = simd_normalize(
                cos(angle) * shown.way + sin(angle) * simd_cross(shown.swayAxis, shown.way))
            let reach = 1 + lever * shown.length
            // The middle stands off the line toward the sway axis, turning with the sway, so the
            // stream bows one way and then the other.
            let bowWay = simd_normalize(
                cos(angle * 3) * shown.swayAxis + sin(angle * 3) * simd_cross(way, shown.swayAxis))
            let middle = way * (1 + reach) / 2 + bowWay * shown.bow * (reach - 1)
            frame.strands[index] = Strand(
                tip: SIMD4(way * reach, slot.weight * lever), bend: SIMD4(middle, shown.width))
        }
        return frame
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
            lever: base.float(.escapeStrands), beat: clock.beatSeconds, dt: dt)
        direction.escapeStrands = escapeStrands.frame
    }
}
