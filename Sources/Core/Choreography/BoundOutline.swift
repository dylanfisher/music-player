import simd

/// The bound's outline (the owner, 2026-12-17: a form "mostly trapped inside the sphere, like a
/// fish bowl"; plan item 23): each showing with a band (`FormBody.Frame.band`) draws how far
/// the bound leaves the sphere, elongated along an axis that turns slowly and gently lobed by
/// three low waves round it whose phases drift, so the outline changes shape without turning
/// as one. How far it leaves the sphere follows the music: all of it on calm music, none on
/// hard music, which keeps today's bound, and none on a showing that keeps the hard wall.
/// On calm music the band's softening also holds for a slow flock (`calmBand`), so its wall is
/// a falloff the particles thin out over, not a surface they pile on.
///
/// While the tunnel's walls show it is drawn out along their axis on any music (`Walls`), since
/// their guide runs past the sphere at both ends (ADR 0513).
///
/// Values in, values out; a track draws from a seed stream of its own.
package struct BoundOutline {
    /// What the renderer reads.
    package struct Frame: Equatable {
        /// The outline's long axis, a unit way.
        package var axis = SIMD3<Float>(0, 0, 1)
        /// How far the outline leaves the sphere, 0 for the sphere to 1.
        package var amount: Float = 0
        /// How much longer the long axis is than the sphere's radius at an amount of 1; the
        /// two short axes shrink so the volume is kept.
        package var stretch: Float = 0
        /// How far the lobes move the outline in or out, a share of its radius, at 1.
        package var lobes: Float = 0
        /// The three lobe waves' phases, in radians.
        package var phases = SIMD3<Float>.zero
        /// How far the outline is drawn out along the tunnel's walls, 0 to 1: that far its short
        /// axes keep the sphere's radius, so the walls aren't squeezed.
        package var walls: Float = 0

        package static let neutral = Frame()
    }

    /// The tunnel's walls: the formation's axis they run along and how far they show, 0 to 1.
    struct Walls {
        var axis = SIMD3<Float>(0, 1, 0)
        var share: Float = 0
    }

    /// The stretch while the walls show: past their guide's 1.3 radii each way and where the
    /// form stands, and short of the grid's guard.
    static let wallStretch: Float = 0.42
    /// How long the long axis takes to come round to the walls'.
    static let wallTurnSeconds: Float = 2

    /// The long axis's stretch and the lobes' depth a showing draws from.
    static let stretches: ClosedRange<Float> = 0.2...0.5
    static let lobeDepths: ClosedRange<Float> = 0.08...0.18
    /// How fast the long axis turns, radians a second: a quarter turn in half a minute at most.
    static let turnRates: ClosedRange<Float> = 0.02...0.05
    /// How fast the lobes' phases drift, radians a second, each at its own share of it.
    static let phaseRate: Float = 0.08
    static let phaseShares = SIMD3<Float>(1, -0.7, 0.55)
    /// The calm, the director's 0 to 1, over which the outline comes in: none under it, all of
    /// it above.
    static let calmRange: ClosedRange<Float> = 0.25...0.65
    /// The band's softening a slow flock gets at an amount of 1: the whole of it.
    package static let calmBand: Float = 1

    private var random = SeededRandom(seed: 1)
    private var pivot = SIMD3<Float>(1, 0, 0)
    private var turnRate: Float = 0
    private var drawn = Frame.neutral
    private var shown = Frame.neutral

    init(seed: UInt32 = 1) {
        reseed(seed)
    }

    /// A new track's stream. The outline goes on from where it was, so the frame doesn't jump.
    mutating func reseed(_ seed: UInt32) {
        random = SeededRandom(seed: seed ^ 0x0460_B0D1)
    }

    /// A new showing: its stretch, its lobes' depth and the way its axis turns. The axis and
    /// the phases go on from where they are.
    mutating func draw() {
        drawn.stretch = Self.within(Self.stretches, random.next())
        drawn.lobes = Self.within(Self.lobeDepths, random.next())
        pivot = FormBody.unit(random.next(), random.next())
        turnRate =
            Self.within(Self.turnRates, random.next()) * (random.next() < 0.5 ? -1 : 1)
    }

    static func within(_ range: ClosedRange<Float>, _ share: Float) -> Float {
        range.lowerBound + (range.upperBound - range.lowerBound) * share
    }

    /// The amount the music `calm`, 0 to 1, gives a showing with the band `band`, 0 or 1.
    package static func amount(calm: Float, band: Float) -> Float {
        band * TrackCharacter.smooth(calm, calmRange)
    }

    /// The long axis `axis` turned by `angle` radians about `pivot`, kept a unit way.
    static func turned(
        _ axis: SIMD3<Float>, about pivot: SIMD3<Float>, by angle: Float
    ) -> SIMD3<Float> {
        let turned =
            axis * cos(angle) + simd_cross(pivot, axis) * sin(angle)
            + pivot * simd_dot(pivot, axis) * (1 - cos(angle))
        return simd_length(turned) > 1e-4 ? simd_normalize(turned) : axis
    }

    /// Steps the turn, the drift and the eases `dt` on music `calm` for a showing with the
    /// band `band`, drawn out along `walls` as far as they show, and returns the outline.
    mutating func advance(
        dt: Float, calm: Float, band: Float, walls: Walls = Walls()
    ) -> Frame {
        let dt = max(dt, 0)
        let showing = SongCues.share(dt, FormBody.showingSeconds)
        let amount = max(Self.amount(calm: calm, band: band), walls.share)
        shown.amount += (amount - shown.amount) * showing
        let stretch = drawn.stretch + (Self.wallStretch - drawn.stretch) * walls.share
        shown.stretch += (stretch - shown.stretch) * showing
        shown.walls += (walls.share - shown.walls) * showing
        shown.lobes += (drawn.lobes - shown.lobes) * showing
        shown.axis = Self.turned(shown.axis, about: pivot, by: turnRate * dt)
        if walls.share > 0 {
            // Either end of the axis is the same ellipsoid, so it turns to the nearer one.
            let along = simd_dot(shown.axis, walls.axis) < 0 ? -walls.axis : walls.axis
            let turn = SongCues.share(dt, Self.wallTurnSeconds) * walls.share
            shown.axis = simd_normalize(shown.axis + (along - shown.axis) * turn)
        }
        shown.phases += Self.phaseRate * dt * Self.phaseShares
        shown.phases = shown.phases - 2 * .pi * (shown.phases / (2 * .pi)).rounded(.down)
        return shown
    }

    /// The renderer's copy eased toward the director's `target` by `share`, so the director
    /// turned on or off doesn't jump the bound: the amount, stretch and lobes eased, the axis
    /// and phases followed, and kept where they were once the director lets go of the outline.
    static func follow(_ shown: Frame, toward target: Frame, by share: Float) -> Frame {
        var followed = shown
        followed.amount += (target.amount - shown.amount) * share
        followed.stretch += (target.stretch - shown.stretch) * share
        followed.lobes += (target.lobes - shown.lobes) * share
        followed.walls += (target.walls - shown.walls) * share
        if target.amount > 0 {
            followed.axis = target.axis
            followed.phases = target.phases
        }
        return followed
    }
}
