import Foundation
import simd

/// The unseen predator the flocks dart from (ADR 0636, plan entry 27). It lives among the flocks that
/// have parted from the body, on their grid on the GPU (`ShoalField`), where it goes for the densest
/// near it, and is never drawn. This is what it lives on: heavy hits give it energy by their weight,
/// and it tires without them. Its energy is how fast it goes, how much what it comes near takes
/// fright, and how far the fright runs. So nothing here says when it strikes or how often it passes.
/// Values in, values out.
package struct Shoaling: Sendable {
    /// What the renderer takes. Lengths are in the body's own radii.
    package struct Frame: Equatable, Sendable, CustomStringConvertible {
        /// How much energy it has, 0 to 1, 0 for none.
        package var energy: Float = 0
        /// How fresh the last hit that fed it is, 0 to 1: a lunge, which is faster and frightens farther.
        package var lunge: Float = 0
        /// Where it comes in from and which way it goes then, when it has been away.
        package var start = SIMD3<Float>(0, 0, 2)
        package var way = SIMD3<Float>(0, 0, -1)
        /// Moves its wandering and the uneven run of the fright on, new for each track.
        package var seed: Float = 0
        /// How shaken a fright leaves those that took it, 0 to 1.
        package var shakes: Float = 0

        package init() {}

        package var description: String {
            energy > 0
                ? "predator \(energy) lunge \(lunge) from \(start) going \(way) seed \(seed)"
                : "no predator"
        }
    }

    /// The energy under which there is none.
    static let least: Float = 0.02
    /// The seconds its energy falls to 1/e over, and those a lunge does.
    static let tires: Float = 2
    static let lungeSeconds: Float = 0.16
    /// The most of what it has room for that one hit gives it.
    static let bite: Float = 0.75
    /// The hit's size, the music's hardness and its calm between which a hit goes from giving it nothing
    /// to all, and for the calm back.
    static let hits: ClosedRange<Float> = 0.25...0.95
    static let hards: ClosedRange<Float> = 0.25...0.75
    static let calms: ClosedRange<Float> = 0.15...0.4
    /// How far out it comes in from, in body radii.
    static let away: Float = 1.9
    static let salt: UInt32 = 0x0636_5A0A

    private(set) var frame = Frame()
    private var seed: UInt32?
    private var random = SeededRandom(seed: 1)

    /// What a hit of `size` is worth to it, 0 to 1, in music this hard and calm.
    static func weight(_ size: Float, hardness: Float, calm: Float) -> Float {
        TrackCharacter.smooth(size, hits) * TrackCharacter.smooth(hardness, hards)
            * (1 - TrackCharacter.smooth(calm, calms))
    }

    /// Follows the director: `hit` is the size of the kick or snare starting now, 0 for none.
    mutating func step(
        seed: UInt32, hit: Float, hardness: Float, calm: Float, lever: Float, dt: Float
    ) {
        if seed != self.seed {
            self = Shoaling()
            self.seed = seed
            random = SeededRandom(seed: seed ^ Self.salt)
            frame.seed = (random.next() * 4096).rounded(.down)
        }
        guard dt > 0 else { return }
        frame.energy *= exp(-dt / Self.tires)
        frame.lunge *= exp(-dt / Self.lungeSeconds)
        let fed =
            hit > 0
            ? min(max(lever, 0), 1) * Self.weight(hit, hardness: hardness, calm: calm) : 0
        if fed > 0 {
            if frame.energy == 0 { comeIn() }
            frame.energy += (1 - frame.energy) * Self.bite * fed
            frame.lunge = max(frame.lunge, fed)
        }
        if frame.energy < Self.least { (frame.energy, frame.lunge) = (0, 0) }
    }

    private mutating func ball() -> SIMD3<Float> {
        let z = 2 * random.next() - 1
        let angle = 2 * Float.pi * random.next()
        let r = (1 - z * z).squareRoot()
        return SIMD3(r * cos(angle), r * sin(angle), z)
    }

    /// Where it comes in from when it has been away: any side, a little to one side of the middle.
    private mutating func comeIn() {
        let out = ball()
        frame.start = Self.away * out
        frame.way = simd_normalize(0.7 * ball() - frame.start)
    }
}

extension Director {
    /// Steps the predator into `direction`, on the hits as they go out; with no flocks out it has
    /// nothing. Out of line, so `step`'s frame stays small.
    @inline(never) mutating func stepShoaling(
        _ direction: inout Direction, _ base: TuningValues, _ dt: Float
    ) {
        shoaling.step(
            seed: trackSeed, hit: max(direction.kickWave, direction.flash.size),
            hardness: shown.hardness, calm: shown.calm,
            lever: direction.tempers.weight > 0 ? base.float(.shoaling) : 0, dt: dt)
        direction.shoal = shoaling.frame
        direction.shoal.shakes = base.float(.shakenFlocks)
    }
}
