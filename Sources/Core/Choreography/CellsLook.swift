import simd

/// The cells look's conditions (ADR 0275): what the flock's own escaping cells (ADR 0259) come
/// from, set while the cells look is up instead of drawn as a shape. Each showing draws where
/// it starts in each range from the director's seed and wanders through them, eased at
/// `pace`, so the cells are sometimes few and large, sometimes many and small, sometimes
/// barely forming. Values in, values out: the director gives it the look's weight and the
/// time, and lays what it holds over the frame's values.
package struct CellsLook {
    /// The values, in the order of `low` and `high`: what the settling density is multiplied
    /// by, the swarm's escaping cells, its alignment and its noise, in the swarm frame's units,
    /// what the Speed Spread is multiplied by, what the streaks' frames are, and what the
    /// spread and the cohesion are multiplied by.
    package enum Value: Int, CaseIterable {
        case settle, escape, alignment, jitter, speedSpread, trail, gather, cohesion
    }

    /// Each value's range. A cell forms where the flock is denser than it settles at and
    /// streams off with its tail (ADR 0259), so the look gathers the flock and lowers the
    /// settling density: a spread flock under it, as before, was an even haze at any noise.
    /// A higher settling density and a gathered flock make few large cells, a lower one and a
    /// looser flock many small; the escape, the alignment, the cohesion and a low noise and
    /// speed spread keep a cell streaming with its tail, and the opposite end of each leaves
    /// the flock barely forming any.
    package static let low = SIMD8<Float>(0.35, 1, 1.8, 0.05, 0.2, 1, 0.15, 2)
    package static let high = SIMD8<Float>(0.8, 2, 4, 0.3, 0.5, 1.8, 0.4, 4)
    /// The most of its range a value moves in a second.
    package static let pace: Float = 0.1
    /// The two axes' wander within a showing, as a share of their whole span, and its periods
    /// in seconds.
    static let wander: Float = 0.25
    static let wanderSeconds: SIMD2<Float> = SIMD2(29, 41)

    /// Where the showing sits on its two axes, 0 to 1: size (many small to few large) and
    /// form (barely forming to streaming), and the wanders' phases.
    private var axes = SIMD2<Float>(0.5, 0.5)
    private var phases = SIMD2<Float>.zero
    private var seconds: Float = 0
    /// The values shown, eased toward the aim.
    package private(set) var shown = Self.aim(SIMD2(0.5, 0.5))
    /// How much the look shows, 0 to 1, eased toward its share of the look at `pace` a second,
    /// so what it lays over the frame comes in no faster than its values move.
    private(set) var presence: Float = 0

    package init() {}

    /// The values at `axes`, each axis 0 to 1.
    static func aim(_ axes: SIMD2<Float>) -> SIMD8<Float> {
        let size = axes.x
        let form = axes.y
        // 0 at the range's low end, 1 at its high: the settle and the trail grow with the
        // size and the spread falls; the escape, the alignment and the cohesion grow with the
        // form, the noise and speed spread fall.
        let at = SIMD8<Float>(size, form, form, 1 - form, 1 - form, size, 1 - size, form)
        return low + (high - low) * at
    }

    /// A new showing: where it starts on each axis, from `random`. With `jump`, when no cells
    /// show yet, the values start there; otherwise they ease from where they were.
    package mutating func draw(_ random: inout SeededRandom, jump: Bool) {
        axes = SIMD2(random.next(), random.next())
        phases = SIMD2(random.next(), random.next()) * 2 * .pi
        seconds = 0
        if jump { shown = Self.aim(axes) }
    }

    /// Steps the wander by `dt` and eases the values toward it, and the presence toward
    /// `share`, the cells look's share of the look.
    package mutating func step(dt: Float, toward share: Float) {
        guard dt > 0 else { return }
        presence += min(max(share - presence, -Self.pace * dt), Self.pace * dt)
        seconds += dt
        let turn = 2 * Float.pi * seconds / Self.wanderSeconds
        let wandered = SIMD2(
            axes.x + Self.wander * sin(turn.x + phases.x),
            axes.y + Self.wander * sin(turn.y + phases.y))
        let aim = Self.aim(simd_clamp(wandered, .zero, .one))
        let most = Self.pace * (Self.high - Self.low) * dt
        shown += simd_clamp(aim - shown, -most, most)
    }

    subscript(_ value: Value) -> Float { shown[value.rawValue] }

    /// Lays the values over `direction`'s at the presence: the swarm's shares in place of the
    /// part's, the rest as multipliers. Density Drag gives way to the look by the presence: its
    /// slowing in dense cells clumps the other looks as much as this one, and held this one's
    /// own cells back (ADR 0275).
    package func apply(to direction: inout Direction) {
        let weight = presence
        guard weight > 0 else { return }
        func mix(_ value: Float, _ to: Float) -> Float { value + (to - value) * weight }
        func scaled(_ tune: Tune, _ value: Float, _ by: Float) -> Float {
            min(
                max(value * mix(1, by), Float(tune.range.lowerBound)),
                Float(tune.range.upperBound))
        }
        direction.orchestrated.crowdDensity = scaled(
            .crowdDensity, direction.orchestrated.crowdDensity, self[.settle])
        direction.orchestrated.spreadDensity = scaled(
            .spreadDensity, direction.orchestrated.spreadDensity, self[.settle])
        direction.swarm.cells = mix(direction.swarm.cells, self[.escape])
        direction.swarm.alignment = mix(direction.swarm.alignment, self[.alignment])
        direction.swarm.noise = mix(direction.swarm.noise, self[.jitter])
        direction.speedSpread = scaled(.speedSpread, direction.speedSpread, self[.speedSpread])
        direction.streakFrames = scaled(.streakFrames, direction.streakFrames, self[.trail])
        direction.spread = scaled(.spread, direction.spread, self[.gather])
        direction.orchestrated.cohesion = scaled(
            .cohesion, direction.orchestrated.cohesion, self[.cohesion])
        direction.orchestrated.densityDrag *= 1 - weight
    }
}
