import simd

/// The flock as a body in the frame (ADR 0276's body amendment): where it sits, how much of it
/// the camera frames from outside, and how hard its edge is. The camera floor stood the camera
/// back until the flock's reach spanned 0.9 of the frame's half height, and the camera looks at
/// the flock's center, so most frames outside the flock were one hard-edged ball centered on
/// black; the owner finds that fine sometimes and too common.
///
/// - The aim shifts the whole frame, every particle alike, so no part moves apart from the
///   rest: it drifts slowly within `reach`, through the center now and then, and keeps the
///   form mostly in the frame.
/// - Each showing of a look draws how much of the frame's half height the flock's reach takes
///   at the floor, `fill`: at its least the whole ball, more often the flock running past the
///   frame's top and bottom.
/// - Each showing draws how soft the flock's bound is, `softness`: hard is the rarer.
///
/// Values in, values out; a track draws from a seed stream of its own.
package struct FormBody {
    /// What the renderer reads.
    package struct Frame: Equatable {
        /// Where the flock's center is shifted on the frame, in frame halves: x to the right, y
        /// up.
        package var aim = SIMD2<Float>.zero
        /// The share of the frame's half height the flock's reach takes at the camera floor.
        package var fill: Float = CameraFloor.fill
        /// How soft the flock's bound is, 0 for its hard wall to 1.
        package var softness: Float = 0

        package static let neutral = Frame()
    }

    /// The farthest the aim takes the center, in frame halves, across and up. A ball framed
    /// whole spans 0.9 of the frame's half height (`CameraFloor.fill`): across a 16:9 frame it
    /// stays whole at 0.4 of the half width, and 0.2 of the half height up or down leaves a
    /// tenth of its radius past the top or bottom.
    package static let reach = SIMD2<Float>(0.4, 0.2)
    /// The drift's periods, in seconds, across and up, drawn once a track: two slow waves that
    /// don't repeat together, so the center is passed through, not rested in.
    static let periods: ClosedRange<Float> = 40...75
    /// The fill a showing draws from, evenly. From about 1.15 the reach runs past the frame's
    /// top and bottom, and the ball no longer reads whole; on calm music the owner preferred the
    /// ambience floor's stills at 1.3 to 2.2 to the whole ball at 0.9 (2026-12-10).
    package static let fills: ClosedRange<Float> = CameraFloor.fill...2
    /// A showing's bound is hard under this softness; softnesses are drawn evenly, so this is
    /// the share of showings with a hard edge.
    static let hardUnder: Float = 0.3

    /// How long the aim takes to ease to the drift, so a new track's drift, which starts
    /// elsewhere, doesn't jump the frame; and how long a showing's fill and softness take, so
    /// the camera glides to its distance and the bound changes as the flock can follow.
    static let easeSeconds: Float = 3
    static let showingSeconds: Float = 4

    private var random = SeededRandom(seed: 1)
    private var period = SIMD2<Float>(53, 67)
    private var phase = SIMD2<Float>.zero
    private var seconds: Float = 0
    /// The showing's draws, and the frame shown, eased to them; the aim's from the center and
    /// the fill's from the whole ball before the first track.
    private var drawn = Frame.neutral
    private var shown = Frame.neutral

    init(seed: UInt32 = 1) {
        reseed(seed)
    }

    /// A new track: its drift's periods and where it starts, and the stream its showings draw
    /// from.
    mutating func reseed(_ seed: UInt32) {
        random = SeededRandom(seed: seed ^ 0x0276_B0D7)
        let span = Self.periods.upperBound - Self.periods.lowerBound
        period = SIMD2(
            Self.periods.lowerBound + span * random.next(),
            Self.periods.lowerBound + span * random.next())
        phase = 2 * .pi * SIMD2(random.next(), random.next())
        seconds = 0
    }

    /// A new showing of a look: its fill and its bound's softness.
    package mutating func draw() {
        let fills = Self.fills
        drawn.fill = fills.lowerBound + random.next() * (fills.upperBound - fills.lowerBound)
        drawn.softness = random.next()
    }

    /// The aim at `seconds` into the track.
    func aim(at seconds: Float) -> SIMD2<Float> {
        let turn = 2 * .pi * SIMD2(repeating: seconds) / period + phase
        return Self.reach * SIMD2(sin(turn.x), sin(turn.y))
    }

    /// Steps the drift and the eases `dt` and returns the frame.
    package mutating func advance(dt: Float) -> Frame {
        let dt = max(dt, 0)
        seconds += dt
        shown.aim += (aim(at: seconds) - shown.aim) * SongCues.share(dt, Self.easeSeconds)
        let showing = SongCues.share(dt, Self.showingSeconds)
        shown.fill += (drawn.fill - shown.fill) * showing
        shown.softness += (drawn.softness - shown.softness) * showing
        return shown
    }
}
