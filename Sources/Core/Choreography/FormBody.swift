import simd

/// The flock as a body in the frame (ADR 0276's body amendment): where it sits, how much of it
/// the camera frames from outside, and how hard its edge is. The camera floor stood the camera
/// back until the flock's reach spanned 0.9 of the frame's half height, and the camera looks at
/// the flock's center, so most frames outside the flock were one hard-edged ball centered on
/// black; the owner finds that fine sometimes and too common.
///
/// - The aim shifts the whole frame, every particle alike, so no part moves apart from the
///   rest: it drifts slowly within `reach`, through the center now and then, and keeps the
///   form mostly in the frame. A new track's drift starts where the last one was, moving the
///   same way, so the frame never jumps.
/// - Each showing of a look draws how much nearer than the whole ball the floor frames the
///   flock on calm music, `nearer`, 0 to 1; on music that isn't calm the floor frames it
///   nearer by how hard the showing's edge is. The camera floor turns them into a fill by how
///   calm the music is and the fog it counts (`CameraFloor.fill(nearer:calm:hardness:)`).
/// - Each showing draws how soft the flock's bound is, `softness`: hard is the rarer.
/// - Each showing draws whether the bound bleeds off outward speed over a band past its wall,
///   `band`, so fast music doesn't throw the flock onto the grid's guard; one in ten keeps
///   the hard wall.
/// - Each showing with a band draws an outline for the bound that leaves the sphere on calm
///   music (`BoundOutline`), elongated and lobed.
/// - Each showing draws whether the flock splits into two or three parts, each particle
///   bound to its own by its number, that drift apart and merge again, so it isn't always
///   one round object; the parts' bounds keep the whole one's volume.
///
/// Values in, values out; a track draws from a seed stream of its own.
package struct FormBody {
    /// What the renderer reads.
    package struct Frame: Equatable {
        /// Where the flock's center is shifted on the frame, in frame halves: x to the right, y
        /// up.
        package var aim = SIMD2<Float>.zero
        /// How much nearer than the whole ball the camera floor frames the flock, 0 to 1.
        package var nearer: Float = 0
        /// How far a swimmer showing (ADR 0488) takes the floor's fill toward
        /// `SwimmerShowing.wideFill`, wider than the whole ball, 0 to 1.
        package var wider: Float = 0
        /// How soft the flock's bound is, 0 for its hard wall to 1.
        package var softness: Float = 0
        /// How hard a showing's edge is, one less its drawn `softness`, for the camera floor's
        /// fill on music that isn't calm; 0 with no showing, so the floor keeps the whole ball.
        package var hardness: Float = 0
        /// How the music pushes the edge from the showing's softness (ADR 0330): 1 for a quiet
        /// stretch, which softens it, to -1 for a loud one, which hardens it; 0 with no
        /// director. Edge Swing scales it (`swung`).
        package var swing: Float = 0
        /// How much of the bound's band a showing has (ADR 0346), 0 for the hard wall to 1;
        /// 0 with no showing, so the director off keeps the wall.
        package var band: Float = 0
        /// The bound's outline (`BoundOutline`): the sphere with no showing.
        package var outline = BoundOutline.Frame.neutral
        /// How the body grows out of round with no composition up (`FreeGrowth`).
        package var free = FreeGrowth.Frame()
        /// How far apart the flock's parts are, 0 for one bound to 1 for its parts apart
        /// (`centers`), and how many parts, 2 to 3, eased, so the particles move between
        /// parts a few at a time.
        package var apart: Float = 0
        package var parts: Float = 2
        /// How far a lead voice holds the aim (`LeadChannels`), 0 to 1: a view from inside
        /// the flock, which the drift doesn't move, turns to the lead's aim by
        /// `insideLook` of it.
        package var held: Float = 0
        /// The plane the parts lie in: two ways square to each other.
        package var way = SIMD3<Float>(1, 0, 0)
        var across = SIMD3<Float>(0, 1, 0)

        /// Where a composition holds the body in place of the aim (`Ikebana`, ADR 0523).
        package var place = Ikebana.Placement()

        package static let neutral = Frame()
    }

    /// The renderer's own copy of the frame, eased to the director's or, with the director off,
    /// to the neutral frame, so turning the director on or off doesn't jump the picture: the
    /// aim by a critically damped spring, which starts from rest, and the rest as a showing's.
    package struct Follow: Equatable {
        /// The spring's rate, a second: the aim's farthest, 0.45 frame halves, comes back to
        /// the center at 0.17 frame halves a second at most, from rest, and settles within
        /// 5 s; the drift, at 0.063 a second at most, is followed within 3%.
        static let rate: Float = 1

        package private(set) var shown: Frame
        private var velocity = SIMD2<Float>.zero

        package init(shown: Frame = .neutral) {
            self.shown = shown
        }

        /// `facing` is the camera's right, up and back, for a composition's second mass, and
        /// `canvas` whether a wide canvas gives the body a growth of its own.
        package mutating func step(
            toward target: Frame, dt: Float, facing: simd_float3x3 = matrix_identity_float3x3,
            canvas: Bool = false
        ) -> Frame {
            let dt = max(dt, 0)
            // In steps no longer than a tenth of a second, so a long frame stays stable.
            var left = dt
            while left > 0 {
                let h = min(left, 0.1)
                let pull =
                    Self.rate * Self.rate * (target.aim - shown.aim) - 2 * Self.rate * velocity
                velocity += pull * h
                shown.aim += velocity * h
                left -= h
            }
            let showing = SongCues.share(dt, FormBody.showingSeconds)
            shown.nearer += (target.nearer - shown.nearer) * showing
            shown.wider += (target.wider - shown.wider) * showing
            shown.softness += (target.softness - shown.softness) * showing
            shown.hardness += (target.hardness - shown.hardness) * showing
            shown.swing += (target.swing - shown.swing) * SongCues.share(dt, 1 / Self.rate)
            shown.band += (target.band - shown.band) * showing
            shown.outline = BoundOutline.follow(shown.outline, toward: target.outline, by: showing)
            shown.free = .follow(shown.free, toward: target.free, holds: canvas, by: showing)
            shown.held += (target.held - shown.held) * SongCues.share(dt, 1 / Self.rate)
            shown.place = Ikebana.Placement.follow(
                shown.place, toward: target.place, by: SongCues.share(dt, 1 / Self.rate),
                facing: facing)
            FormBody.ease(&shown, toward: target, by: showing)
            return shown
        }
    }

    /// The farthest the aim takes the center, in frame halves, across and up. A ball framed
    /// whole spans 0.9 of the frame's half height (`CameraFloor.fill`): across a 16:9 frame it
    /// stays whole at 0.4 of the half width, and 0.2 of the half height up or down leaves a
    /// tenth of its radius past the top or bottom.
    package static let reach = SIMD2<Float>(0.4, 0.2)
    /// The share of a lead's aim a view from inside the flock takes, as a turn of the camera's
    /// look: the drift doesn't move such a view, so the lead's aim would show nowhere.
    static let insideLook: Float = 0.5
    /// The drift's periods, in seconds, across and up, drawn once a track: two slow waves that
    /// don't repeat together, so the center is passed through, not rested in.
    static let periods: ClosedRange<Float> = 40...75
    /// A showing's bound is hard under this softness; softnesses are drawn evenly, so this is
    /// the share of showings with a hard edge.
    static let hardUnder: Float = 0.3
    /// How much of a showing's softness the bound takes on music that isn't calm, rising to
    /// all of it on calm music: a soft edge is a halo of thinning light, which on music that
    /// isn't calm turned the frame to fog (frames of it over 0.2 on five corpus tracks: 86
    /// before the body, 79 with the hard wall, 124 with the whole softness, 96 with this).
    static let notCalmSoftness: Float = 0.4

    /// The softness the bound takes of a showing's `softness` on music `calm`, 0 to 1.
    package static func softness(_ softness: Float, calm: Float) -> Float {
        softness * (notCalmSoftness + (1 - notCalmSoftness) * min(max(calm, 0), 1))
    }

    /// The most Edge Swing at 1 moves a showing's softness either way (ADR 0330), and how long
    /// the music's push on it takes to ease: a stretch, not a beat.
    static let swingReach: Float = 0.5
    static let swingSeconds: Float = 2

    /// The music's push on the edge at the director's `intensity`, 0 to 1 within the track:
    /// softer under the middle, harder over it, as far as the music isn't `calm` (the
    /// director's, 0 to 1, through the ambience's calm gate, ADR 0374). A steady calm track's
    /// intensity sits low, and an absolute push there softened its edge all the time, which
    /// thinned the cells look's clumps; calm music keeps the drawn edge.
    static func swing(intensity: Float, calm: Float) -> Float {
        min(max(1 - 2 * intensity, -1), 1) * (1 - TrackCharacter.smooth(calm, Ambience.calmRange))
    }

    /// A showing's `softness` moved by the music's `swing` as far as Edge Swing, `by`, 0 to 1,
    /// lets it; at 0 the softness itself.
    package static func swung(_ softness: Float, swing: Float, by edgeSwing: Float) -> Float {
        guard edgeSwing != 0 else { return softness }
        return min(max(softness + edgeSwing * swingReach * swing, 0), 1)
    }
    /// The share of showings that keep the bound's hard wall, with no band (ADR 0346).
    static let wallShare: Float = 0.1

    /// How long a showing's nearness and softness take, so the camera glides to its distance
    /// and the bound changes as the flock can follow.
    static let showingSeconds: Float = 4

    /// The parts' centers at apart 1, from the flock's center, in its reaches: two parts of
    /// `scale` 0.79 just touch, so the flock thins at the waist but stays one body.
    static let partsApart: Float = 0.8
    /// The share of showings whose flock stays one body.
    static let wholeShare: Float = 0.4
    /// How long a split showing's parts take to drift apart and merge again, drawn a showing.
    static let splitPeriods: ClosedRange<Float> = 30...60

    /// The centers of the parts of `frame`, in the flock's reaches from its center: round the
    /// plane of its ways, a part's turn apart.
    package static func centers(_ frame: Frame) -> [SIMD3<Float>] {
        (0..<3).map { part in
            let angle = 2 * Float.pi * Float(part) / max(frame.parts, 1)
            return frame.apart * partsApart * (cos(angle) * frame.way + sin(angle) * frame.across)
        }
    }

    /// The radius of each part's bound in the whole flock's: its volume conserved, from 1 for
    /// one bound to the parts' share of it, `parts` to the minus a third, apart.
    package static func scale(_ frame: Frame) -> Float {
        1 - frame.apart + frame.apart * pow(max(frame.parts, 1), -1.0 / 3)
    }

    /// Eases the parts of `shown` toward `target`'s by `share`, the ways kept square.
    static func ease(_ shown: inout Frame, toward target: Frame, by share: Float) {
        shown.apart += (target.apart - shown.apart) * share
        shown.parts += (target.parts - shown.parts) * share
        let way = shown.way + (target.way - shown.way) * share
        shown.way = simd_length(way) > 1e-4 ? simd_normalize(way) : target.way
        let across = shown.across + (target.across - shown.across) * share
        let square = across - simd_dot(across, shown.way) * shown.way
        shown.across = simd_length(square) > 1e-4 ? simd_normalize(square) : target.across
    }

    private var random = SeededRandom(seed: 1)
    /// The parts' draws, from a stream of their own, so the others keep their order.
    private var splitting = SeededRandom(seed: 1)
    /// The band's draws, from a stream of their own too.
    private var banding = SeededRandom(seed: 1)
    /// The outline's draws, in a stream of their own as well.
    private var outline = BoundOutline()
    var free = FreeGrowth()
    private var split = Split()
    /// A showing's split: how far apart at most, how many parts, the period its parts drift
    /// apart and merge again over, its plane, and the seconds since it began.
    private struct Split {
        var apart: Float = 0
        var parts: Float = 2
        var period: Float = 45
        var way = SIMD3<Float>(1, 0, 0)
        var across = SIMD3<Float>(0, 1, 0)
        var seconds: Float = 0
    }
    private var period = SIMD2<Float>(53, 67)
    private var phase = SIMD2<Float>.zero
    private var seconds: Float = 0
    /// The showing's draws, and the frame shown: the aim on the drift, the rest eased to the
    /// draws.
    private var drawn = Frame.neutral
    private var shown = Frame.neutral

    init(seed: UInt32 = 1) {
        reseed(seed)
    }

    /// A new track: its drift's periods, and the stream its showings draw from. The new waves
    /// start where the aim is, each moving the way it was, so the frame doesn't jump.
    mutating func reseed(_ seed: UInt32) {
        let turn = 2 * .pi * SIMD2(repeating: seconds) / period + phase
        let moving = SIMD2(cos(turn.x), cos(turn.y))
        random = SeededRandom(seed: seed ^ 0x0276_B0D7)
        splitting = SeededRandom(seed: seed ^ 0x0276_5B17)
        banding = SeededRandom(seed: seed ^ 0x0346_BA4D)
        outline.reseed(seed)
        free.reseed(seed)
        let span = Self.periods.upperBound - Self.periods.lowerBound
        period = SIMD2(
            Self.periods.lowerBound + span * random.next(),
            Self.periods.lowerBound + span * random.next())
        let at = simd_clamp(shown.aim / Self.reach, SIMD2(repeating: -1), SIMD2(repeating: 1))
        func start(_ at: Float, _ moving: Float) -> Float {
            moving >= 0 ? asin(at) : .pi - asin(at)
        }
        phase = SIMD2(start(at.x, moving.x), start(at.y, moving.y))
        seconds = 0
    }

    /// A new showing of a look: how much nearer the floor frames it and its bound's softness.
    package mutating func draw() {
        drawn.nearer = random.next()
        drawn.softness = random.next()
        drawn.hardness = 1 - drawn.softness
        drawn.band = banding.next() < Self.wallShare ? 0 : 1
        outline.draw()
        free.draw()
        let whole = splitting.next() < Self.wholeShare
        let parts: Float = splitting.next() < 0.5 ? 2 : 3
        let span = Self.splitPeriods.upperBound - Self.splitPeriods.lowerBound
        let period = Self.splitPeriods.lowerBound + span * splitting.next()
        let way = Self.unit(splitting.next(), splitting.next())
        let other = Self.unit(splitting.next(), splitting.next())
        var across = simd_cross(way, other)
        across = simd_length(across) > 1e-3 ? simd_normalize(across) : Self.square(to: way)
        split = Split(
            apart: whole ? 0 : 1, parts: parts, period: period, way: way, across: across,
            seconds: 0)
    }

    /// A way on the unit sphere from two numbers in [0, 1).
    package static func unit(_ a: Float, _ b: Float) -> SIMD3<Float> {
        let z = 2 * a - 1
        let r = (max(1 - z * z, 0)).squareRoot()
        return SIMD3(r * cos(2 * .pi * b), r * sin(2 * .pi * b), z)
    }

    package static func square(to way: SIMD3<Float>) -> SIMD3<Float> {
        simd_normalize(simd_cross(way, abs(way.x) < 0.9 ? SIMD3(1, 0, 0) : SIMD3(0, 1, 0)))
    }

    /// The parts of the showing at its `seconds`: apart and merged again once a period, their
    /// plane turning half a turn a period.
    func parts(at seconds: Float) -> Frame {
        var frame = Frame.neutral
        let turn = 2 * Float.pi * seconds / split.period
        frame.apart = split.apart * (0.5 - 0.5 * cos(turn))
        frame.parts = split.parts
        let angle = turn / 2
        frame.way = cos(angle) * split.way + sin(angle) * split.across
        frame.across = cos(angle) * split.across - sin(angle) * split.way
        return frame
    }

    /// The aim at `seconds` into the track.
    func aim(at seconds: Float) -> SIMD2<Float> {
        let turn = 2 * .pi * SIMD2(repeating: seconds) / period + phase
        return Self.reach * SIMD2(sin(turn.x), sin(turn.y))
    }

    /// Steps the drift and the eases `dt`, the music's push on the edge toward the director's
    /// `intensity` on music `calm`, and returns the frame. Under Slow Body `calm` is the
    /// body's, and `swinging` the music's own, which the push reads.
    /// While the tunnel's `walls` show, the flock stays one body, whose bound the outline draws
    /// out along them (ADR 0513). `free` is how far the look has no formation of its own.
    package mutating func advance(dt: Float, intensity: Float = 0.5, calm: Float = 0) -> Frame {
        advance(
            dt: dt, intensity: intensity, calm: calm, swinging: calm, free: 1,
            walls: BoundOutline.Walls())
    }

    mutating func advance(
        dt: Float, intensity: Float, calm: Float, swinging: Float, free: Float,
        walls: BoundOutline.Walls
    ) -> Frame {
        let dt = max(dt, 0)
        seconds += dt
        shown.swing +=
            (Self.swing(intensity: intensity, calm: swinging) - shown.swing)
            * SongCues.share(dt, Self.swingSeconds)
        shown.aim = aim(at: seconds)
        let showing = SongCues.share(dt, Self.showingSeconds)
        shown.nearer += (drawn.nearer - shown.nearer) * showing
        shown.softness += (drawn.softness - shown.softness) * showing
        shown.hardness += (drawn.hardness - shown.hardness) * showing
        shown.band += (drawn.band - shown.band) * showing
        shown.outline = outline.advance(dt: dt, calm: calm, band: drawn.band, walls: walls)
        shown.free = self.free.advance(dt: dt, calm: calm, free: free)
        split.seconds += dt
        var parts = parts(at: split.seconds)
        parts.apart *= 1 - walls.share
        Self.ease(&shown, toward: parts, by: showing)
        return shown
    }
}
