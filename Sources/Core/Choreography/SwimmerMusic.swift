import Foundation

/// The swimmers in the music (ADR 0497, plan entry 4e, round 9). The owner, at Easy 0:28: "i
/// don't see the swimmers affected by the kick or excited by the music like the other particles
/// are"; at 1:16, "more affected by the spin of the rest of the particles, so it looks like they
/// are moving around the spheres". A swimmer steps under the paused flock's balance (ADR 0433):
/// its own slow flow, a top speed a quarter of the panel's, and of the body's forces only the
/// shares Swimmers feel the body gives (ADR 0440), none of the body's flow, its circulation or
/// the kick's waves and thump. Under Swimmers in music the swimmers' kernel adds them: the
/// body's flow, its circulation round the swimmer and the orbs' spin, at a strength drawn here
/// per look; and every drum push the body gets, each swimmer by a number of its own.
///
/// The strength comes from a stream of its own, drawn with each track and each change of look,
/// so the swimmers' draw keeps its order, and the value shown moves toward it at most
/// `easeSpans` a second, as Swimmers Join's does, so no draw steps it. Values in, values out.
struct SwimmerMusic {
    /// The share of the body's flow and circulation a look's swimmers take, before the lever.
    static let strengths: ClosedRange<Float> = 0.3...1
    /// The stream's salt, apart from the swimmers' draw and the director's own.
    static let salt: UInt32 = 0x0497_5D1C
    /// The most of its span the value shown moves in a second.
    static let easeSpans = Swimmers.joinEaseSpans

    private var random = SeededRandom(seed: 1)
    /// The strength the last draw gave.
    private(set) var strength: Float = 0
    /// The value shown, the lever times the strength, eased.
    private(set) var shown: Float = 0

    /// Starts the stream over for a track's `seed` and draws its first strength.
    mutating func restart(seed: UInt32) {
        random = SeededRandom(seed: seed ^ Self.salt)
        draw()
    }

    /// Draws the strength for a new look: one number, whatever the music.
    mutating func draw() {
        strength =
            Self.strengths.lowerBound
            + (Self.strengths.upperBound - Self.strengths.lowerBound) * random.next()
    }

    /// The value shown after a step of `dt` at Swimmers in music `lever`: toward the lever
    /// times the strength; 0 at once at the lever's 0.
    mutating func step(lever: Float, dt: Float) -> Float {
        let lever = min(max(lever, 0), 1)
        let most = Self.easeSpans * max(dt, 0)
        shown = lever > 0 ? shown + min(max(lever * strength - shown, -most), most) : 0
        return shown
    }
}
