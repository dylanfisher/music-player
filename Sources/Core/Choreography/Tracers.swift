import Foundation

/// Trails on a few particles only (ADR 0434). The owner, 2026-12-15, on a fast track: "i like
/// when the particle trails come in from time to time, but on a fast song they immediately
/// blur the image. only a small amount of particles, tracers, etc. should be trailed so they
/// get maximum effect".
///
/// Every particle used to draw its streak, a line over the frames of motion the director
/// directs, so on fast music the whole flock drew as hairs and its edges went to felt. Now
/// only the tracers, a small share of the flock picked by a hash of each particle's own number,
/// draw it, longer and brighter so each reads as a line; the rest draw sharp, a streak of at
/// most `sharpFrames`. The slow trails are drawn for no larger a share. The share is the
/// panel's Tracers to a power that grows with the track's pace, so fast music has fewer: at the
/// lever's 1 every particle is a tracer and each streak is drawn as before; at 0 none is.
package enum Tracers {
    /// The power on the lever at a pace of 0, and what a pace of 1 adds to it: the default's
    /// 3% of the flock on the slowest music, 0.7% at a pace of 0.8.
    static let slowPower: Float = 1
    static let paceSteeper: Float = 0.5
    /// The frames of motion a particle that isn't a tracer draws its streak over at most.
    package static let sharpFrames: Float = 0.5
    /// How near the eye that streak starts to shorten, by the square of the distance over
    /// this: at half a frame a point far off is a dash of tens of pixels close up, and a dense
    /// knot's dashes run together into thick strokes.
    package static let sharpFrom: Float = 1.2
    /// How many times longer a tracer's streak is than the directed length, and how many
    /// times its light its line carries, so a tracer reads as a thin line over the body.
    package static let longer: Float = 3
    package static let light: Float = 8
    /// What a particle's own number is mixed with before its hash, so the tracers are not the
    /// particles another pick by the same number takes.
    package static let salt: UInt32 = 0x7AC3_2B15

    /// The share of the flock that are tracers at the panel's `lever`, on music of `pace`,
    /// 0 to 1: the lever to the power `slowPower` + `paceSteeper` × pace. 1 at a lever of 1
    /// on any music, 0 at 0.
    static func share(lever: Float, pace: Float) -> Float {
        let lever = min(max(lever, 0), 1)
        if lever >= 1 { return 1 }
        return pow(lever, slowPower + paceSteeper * min(max(pace, 0), 1))
    }
}
