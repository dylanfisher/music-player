import Analysis
import Foundation

/// What the turning of the quiet flocks lives on (ADR 0642, plan entry 30 B): sound that is held. A
/// flock that has parted from the body may turn on itself, the more of its own kind a particle has round
/// it, and one with little round it streams off (`CirclingField`, on the GPU). Nothing here knows of a flock
/// or says that one circles. Values in, values out.
package struct Circling: Sendable {
    package struct Frame: Equatable, Sendable, CustomStringConvertible {
        /// How far the flocks turn or stream at all, 0 to 1: how soft the music is; 0 for none, the
        /// picture without it.
        package var amount: Float = 0
        /// How much held sound feeds the turning now, 0 to 1.
        package var held: Float = 0

        package init() {}

        package var description: String {
            amount > 0 ? "circling \(amount) held \(held)" : "no circling"
        }
    }

    /// The seconds a sound lasts before it counts as held, those it is missed over, so struck notes that
    /// die away hold little; and those the turning's food follows it over.
    static let holdSeconds: Float = 0.8
    static let missSeconds: Float = 0.3
    static let easeSeconds: Float = 3
    /// How loud what is held is, on the track's own range, between none and all of the food.
    static let sounds: ClosedRange<Float> = 0.45...0.9
    /// The least a track's loudest counts as, and the seconds it falls over (`QuietRest`).
    static let leastPeak = QuietRest.leastPeak
    static let peakSeconds = QuietRest.peakSeconds
    /// The amount under which there is none.
    static let least: Float = 0.004

    private(set) var frame = Frame()
    private var seed: UInt32?
    private var peak: Float = 0
    private var lasting: Float = 0

    /// Follows the director: `level` is how loud it is and `soft` how soft the music (`Tempers.Frame`).
    mutating func step(seed: UInt32, level: Float, soft: Float, lever: Float, dt: Float) {
        let lever = min(max(lever, 0), 1)
        guard lever > 0 || frame.amount > 0 else {
            if self.seed != nil { self = Circling() }
            return
        }
        if seed != self.seed { (self.seed, peak, lasting) = (seed, 0, 0) }
        guard dt > 0 else { return }
        peak = max(peak * exp(-dt / Self.peakSeconds), level, Self.leastPeak)
        lasting +=
            (level - lasting)
            * SongCues.share(dt, level > lasting ? Self.holdSeconds : Self.missSeconds)
        let ease = SongCues.share(dt, Self.easeSeconds)
        frame.held += (TrackCharacter.smooth(lasting / peak, Self.sounds) - frame.held) * ease
        let amount = lever * min(max(soft, 0), 1)
        frame.amount += (amount - frame.amount) * ease
        if amount == 0, frame.amount < Self.least { frame = Frame() }
    }
}

extension Director {
    /// Steps what the flocks' turning lives on into `direction`; with no flocks out there is none. Out of
    /// line, so `step`'s frame stays small.
    @inline(never) mutating func stepCircling(
        _ direction: inout Direction, _ features: LiveFeatures, _ base: TuningValues, _ dt: Float
    ) {
        circling.step(
            seed: trackSeed, level: features.level, soft: direction.tempers.soft,
            lever: direction.tempers.weight > 0 ? base.float(.circlingFlocks) : 0, dt: dt)
        direction.circling = circling.frame
    }
}
