import Foundation

/// What a change of speed leaves behind it (ADR 0589, plan entry 4y): in a caught region
/// (`CatchRelease`) a few particles leave a streak that lingers as they brake and draw a long one as
/// they are let go. How long each is comes from the speed a particle really goes at and from how
/// that changes (`SpeedTrailShaders`); here each catch draws how many trail, how far and how long.
/// Values in, values out. At Speed Trails 0 nothing changes.
package struct SpeedTrails {
    /// The share of the particles that trail; the seconds of its way a braking one's streak covers
    /// at most, and a freed one's; and the seconds a particle takes to forget the speed it had.
    static let shares: ClosedRange<Float> = 0.08...0.2
    static let brakes: ClosedRange<Float> = 0.7...1.3
    static let releases: ClosedRange<Float> = 0.5...0.95
    static let memories: ClosedRange<Float> = 0.5...1.1
    /// The memories after a catch until no streak is left to draw.
    static let settled: Float = 2.5
    static let risesIn: Float = 0.05
    static let salt: UInt32 = 0x0589_57EA

    package struct Frame: Equatable, Sendable, CustomStringConvertible {
        /// How long the streaks are drawn, 0 to 1.
        package var amount: Float = 0
        package var share: Float = 0
        package var brake: Float = 0
        package var release: Float = 0
        package var memory: Float = 0.5

        package init() {}
        package var description: String { amount > 0 ? "trails \(share)" : "no trails" }
    }

    private(set) var frame = Frame()
    private var left: Float = 0
    private var catches: UInt32 = 0

    /// Steps `dt` with a catch `starting` or going on (`isCaught`) in the track of `seed`.
    mutating func step(starting: Bool, isCaught: Bool, seed: UInt32, dt: Float) {
        if starting {
            catches &+= 1
            var random = SeededRandom(seed: seed ^ Self.salt ^ catches &* 0x9E37_79B9)
            func drawn(_ range: ClosedRange<Float>) -> Float {
                range.lowerBound + (range.upperBound - range.lowerBound) * random.next()
            }
            frame.share = drawn(Self.shares)
            frame.brake = drawn(Self.brakes)
            frame.release = drawn(Self.releases)
            frame.memory = drawn(Self.memories)
        }
        let whole = Self.settled * frame.memory
        left = isCaught ? whole : left - dt
        guard left > 0 else {
            frame = Frame()
            return
        }
        // Whole within a catch's shortest onset, and gone by the time the streaks are.
        frame.amount = min(frame.amount + dt / Self.risesIn, 1, 2 * left / whole)
    }
}
