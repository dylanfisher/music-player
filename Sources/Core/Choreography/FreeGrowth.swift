import simd

/// A calm free form's body out of round with no composition up (ADR 0614): the growth a
/// composition gives its body (`BodyGrowth`), drawn wider, so one showing of the same look is
/// long, another flat, bitten into, hollow or leaning far to one side, and most are between.
/// Where the body lies in its field drifts and its long way turns, so it is another body some
/// minutes on. It follows how calm the music is and how free the look is, and Bound Outline
/// scales it; at 0 the flock keeps the bound it had.
///
/// A composition that comes in takes the field over where it is, and so does this from a
/// composition (`adopt`): a field is one place in the noise, and going from one
/// place to another would sweep every shape between them through the body.
///
/// Values in, values out; a track draws from a seed stream of its own.
package struct FreeGrowth {
    /// What the renderer reads.
    package struct Frame: Equatable, Sendable, CustomStringConvertible {
        /// How far the body gives up the bound for the growth, 0 to 1.
        package var share: Float = 0
        package var growth = BodyGrowth()
        /// How the field moves through the body, in the noise's cells a second.
        package var drift = SIMD3<Float>.zero

        package init() {}

        package var description: String {
            share == 0 ? "not grown" : "grown \(share) \(growth) drift \(drift)"
        }

        /// The renderer's copy eased toward the director's `target` by `by`, kept as it is
        /// once the director lets go of it, and gone while something else `holds` the body.
        static func follow(_ shown: Frame, toward target: Frame, holds: Bool, by: Float) -> Frame {
            var followed = target.share > 0 ? target : shown
            followed.share = FreeGrowth.eased(shown.share, to: holds ? 0 : target.share, by: by)
            return followed
        }
    }

    /// The calm, the director's 0 to 1, over which the growth comes in: under the outline's,
    /// since a slow song's quieter parts are its calmest and read 0.3 to 0.5.
    static let calmRange: ClosedRange<Float> = 0.1...0.35
    /// What a showing draws, past what a composition does: how far it gives up the bound, how
    /// far to one side it leans, its noise's cells, its length, and how far it runs along its
    /// way, long over 0 and flat under it. None is drawn near no lean and no run, which is
    /// a ball.
    static let shares: ClosedRange<Float> = 0.75...1
    static let leans: ClosedRange<Float> = 0.25...0.75
    static let scales: ClosedRange<Float> = 0.8...2
    static let lengths: ClosedRange<Float> = 0.9...1.5
    static let longs: ClosedRange<Float> = 0.25...0.65
    static let flats: ClosedRange<Float> = -1.2 ... -0.5
    /// How fast the body's way turns, radians a second.
    static let turns: ClosedRange<Float> = 0.01...0.03
    /// The share under which it is none, so its pass stops.
    static let least: Float = 1e-3
    static let salt: UInt32 = 0x0614_F0E3

    private var random = SeededRandom(seed: 1)
    private var drawn = Frame()
    private var pivot = SIMD3<Float>(0, 1, 0)
    private var turn: Float = 0
    private(set) var shown = Frame()

    init(seed: UInt32 = 1) { reseed(seed) }

    /// A new track's stream. A body that shows goes on from where it is; with none the track
    /// begins at a place of its own.
    mutating func reseed(_ seed: UInt32) {
        random = SeededRandom(seed: seed ^ Self.salt)
        let place = SIMD3(random.next(), random.next(), random.next()) * 200
        let way = FormBody.unit(random.next(), random.next())
        guard shown.share == 0 else { return }
        (shown.growth.place, shown.growth.way) = (place, way)
    }

    /// A new showing of a look.
    mutating func draw() {
        drawn.share = BoundOutline.within(Self.shares, random.next())
        drawn.growth.lean = BoundOutline.within(Self.leans, random.next())
        drawn.growth.scale = BoundOutline.within(Self.scales, random.next())
        drawn.growth.length = BoundOutline.within(Self.lengths, random.next())
        let run = 2 * random.next() - 1
        drawn.growth.run = BoundOutline.within(run < 0 ? Self.flats : Self.longs, abs(run))
        drawn.growth.hollow = random.next()
        pivot = FormBody.unit(random.next(), random.next())
        turn = BoundOutline.within(Self.turns, random.next()) * (random.next() < 0.5 ? -1 : 1)
        drawn.drift =
            FormBody.unit(random.next(), random.next())
            * BoundOutline.within(BodyGrowth.drifts, random.next())
        guard shown.share == 0 else { return }
        (drawn.growth.place, drawn.growth.way) = (shown.growth.place, shown.growth.way)
        shown = drawn
        shown.share = 0
    }

    /// Keeps to the field of a composition that shows, which went on from this one if it showed.
    mutating func adopt(_ growth: BodyGrowth, drift: SIMD3<Float>) {
        (shown.growth.place, shown.drift) = (growth.place, drift)
    }

    /// Steps the ease and the drift `dt` on music `calm`, for a look as far `free` of a
    /// formation, both 0 to 1. A showing that keeps the hard wall (`FormBody`) grows too.
    mutating func advance(dt: Float, calm: Float, free: Float) -> Frame {
        let dt = max(dt, 0)
        let by = SongCues.share(dt, FormBody.showingSeconds)
        let share =
            drawn.share * TrackCharacter.smooth(calm, Self.calmRange) * min(max(free, 0), 1)
        shown.share = Self.eased(shown.share, to: share, by: by)
        shown.growth = shown.growth.mixed(with: drawn.growth, by, moving: false)
        shown.drift += (drawn.drift - shown.drift) * by
        shown.growth.way = BoundOutline.turned(shown.growth.way, about: pivot, by: turn * dt)
        shown.growth.place += shown.drift * dt
        return shown
    }

    /// `share` eased to `target`, and 0 once it is next to nothing on its way there.
    static func eased(_ share: Float, to target: Float, by: Float) -> Float {
        let eased = share + (target - share) * by
        return target == 0 && eased < least ? 0 : eased
    }
}

extension BodyGrowth {
    /// The growth taken `share` of the way to `other`'s numbers, and `moving` its place and way
    /// too.
    func mixed(with other: BodyGrowth, _ share: Float, moving: Bool) -> BodyGrowth {
        var mixed = self
        mixed.lean += (other.lean - lean) * share
        mixed.scale += (other.scale - scale) * share
        mixed.length += (other.length - length) * share
        mixed.droop += (other.droop - droop) * share
        mixed.hollow += (other.hollow - hollow) * share
        mixed.run += (other.run - run) * share
        guard moving else { return mixed }
        mixed.place += (other.place - place) * share
        let way = way + (other.way - way) * share
        mixed.way = simd_length(way) > 1e-3 ? simd_normalize(way) : other.way
        return mixed
    }
}

extension Ikebana.Placement {
    /// The placement with a free body's growth under it: all the free body's where the
    /// composition isn't in, all the composition's once it is.
    package func over(_ free: FreeGrowth.Frame) -> Ikebana.Placement {
        guard free.share > 0 else { return self }
        var placed = self
        guard share > 0 else {
            (placed.share, placed.growth) = (free.share, free.growth)
            return placed
        }
        let (own, under) = (share * growth.share, free.share * (1 - share))
        placed.growth = free.growth.mixed(
            with: growth, own / max(own + under, 1e-6), moving: true)
        placed.growth.second = growth.second
        placed.growth.share = (own + under) / share
        return placed
    }
}
