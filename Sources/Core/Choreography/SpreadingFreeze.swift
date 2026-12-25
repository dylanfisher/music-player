import Foundation
import simd

/// A stillness that spreads (ADR 0589, plan entry 4y): some of the catches (`CatchRelease`), rather than
/// stop a region at once, start at one place in the body and pass from neighbor to neighbor through
/// it, unevenly, as far as the reach each draws. The hit that lets one go breaks it from where the
/// hit lands, and one let go by none thaws from where it began. The grid holds it
/// (`SpreadingFreezeShaders`). Values in, values out. At Spreading Freeze 0 every catch is a region's.
package struct SpreadingFreeze {
    /// The chance a stop's, a held note's or an entrance's catch spreads.
    static let chance: Float = 0.5
    /// Where it begins, from the body's middle, and how far it reaches from there, in body radii: a
    /// part of the body, never all of it.
    static let outs: ClosedRange<Float> = 0.3...0.75
    static let reaches: ClosedRange<Float> = 0.55...1.05
    /// The seconds it takes to spread that far, on music that isn't calm and on calm.
    static let spreads: (free: ClosedRange<Float>, calm: ClosedRange<Float>) = (
        0.5...1.1, 1.6...2.6
    )
    /// The seconds it takes to break as far: from a hit, and with none.
    static let breaks: (hit: Float, none: Float, calm: Float) = (0.12, 0.6, 1.4)
    /// The share of its light a particle loses as it stands still, so what still moves stands out.
    static let dimmings: ClosedRange<Float> = 0.4...0.75
    /// How many times longer than another catch one may hold.
    static let holds: Float = 1.6
    /// The most seconds that takes it to: slow music's beats made one last 7, which looked stuck.
    static let mostHold: Float = 3
    /// The beats without a hit that a held note's or an entrance's wants before it.
    static let quietBeats: Float = 1.3
    static let eases: Float = 0.06
    static let salt: UInt32 = 0x0589_F8EE

    package struct Frame: Equatable, Sendable, CustomStringConvertible {
        /// 1 while it spreads, holds or breaks, eased, 0 for none.
        package var amount: Float = 0
        /// Where it begins, in body radii from the body's middle; its speed in radii a second; how
        /// far it reaches; and its noise's seed.
        package var place = SIMD3<Float>.zero
        package var speed: Float = 0
        package var reach: Float = 0
        package var seed: Float = 0
        /// The share of its speed a stopped particle keeps, and of the particles that never stop.
        package var least: Float = 0
        package var movers: Float = 0
        /// The share of its light one that stands still loses.
        package var dims: Float = 0
        /// How fast it breaks, in radii a second, 0 until it does, and whether from a hit, which the
        /// renderer has the place of.
        package var breaking: Float = 0
        package var isStruck = false

        package init() {}
        package var description: String { amount > 0 ? "freezing \(amount) \(place)" : "no freeze" }
    }

    private(set) var frame = Frame()
    private var random = SeededRandom(seed: 1)
    private var seed: UInt32?
    /// The seconds until it has broken everywhere.
    private var left: Float = 0
    private var sinceHit: Float = 0

    /// Whether the catch `cause` starts at `moment`, with `caught` for its region, spreads instead, at
    /// the lever's `chance`. None while hits come every beat: the next would break it at once.
    mutating func takes(
        _ cause: CatchRelease.Cause, _ caught: CatchRelease.Frame, seed: UInt32,
        _ moment: CatchRelease.Moment, chance lever: Float
    ) -> Bool {
        guard lever > 0 else { return false }
        if seed != self.seed { (self.seed, random) = (seed, SeededRandom(seed: seed ^ Self.salt)) }
        guard cause != .snare, random.next() < Self.chance * lever,
            cause == .stop || sinceHit > Self.quietBeats * moment.beat
        else { return false }
        func drawn(_ range: ClosedRange<Float>) -> Float {
            range.lowerBound + (range.upperBound - range.lowerBound) * random.next()
        }
        frame = Frame()
        frame.amount = 0.001
        frame.place = drawn(Self.outs) * caught.way
        frame.reach = drawn(Self.reaches)
        let (free, slow) = (drawn(Self.spreads.free), drawn(Self.spreads.calm))
        frame.speed = frame.reach / (free + (slow - free) * moment.calm)
        frame.seed = caught.seed
        (frame.least, frame.movers) = (caught.least, caught.movers)
        frame.dims = drawn(Self.dimmings)
        return true
    }

    /// Steps `dt` with the catch still `isHeld`, or let go, by a hit if `isHit`.
    mutating func step(isHeld: Bool, isHit: Bool, calm: Float, dt: Float) {
        sinceHit = isHit ? 0 : sinceHit + dt
        guard frame.amount > 0 else { return }
        if !isHeld, frame.breaking == 0 {
            let whole = isHit ? Self.breaks.hit : Self.breaks.none
            let seconds = whole + (Self.breaks.calm - whole) * calm
            frame.breaking = frame.reach / seconds
            frame.isStruck = isHit
            // A hit may land across the body from it.
            left = 3.5 * seconds
        } else if frame.breaking > 0 {
            left -= dt
        }
        // The grid spreads and breaks it; this only keeps its own value from jumping.
        let rise = dt / Self.eases
        frame.amount =
            frame.breaking > 0 && left < Self.eases
            ? frame.amount - rise : min(frame.amount + rise, 1)
        if frame.amount <= 0 { frame = Frame() }
    }
}
