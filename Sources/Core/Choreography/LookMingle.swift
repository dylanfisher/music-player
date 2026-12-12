import simd

/// A long change of look where the two looks run in one flock (ADR 0281). Each particle
/// steers by one look's own forces, its pace, its orbs' spin and attraction, its flow and its
/// formation's pulls, and changes side on a clock of its own, so the share on the new side
/// follows the blend while particles keep crossing both ways. The flocking itself, alignment
/// and cohesion, reads the one density grid every particle is in, so the two looks shear
/// through each other as one flock rather than drawing two figures. The values are ratios to
/// the blended look the uniforms already carry: 1 changes nothing.
package struct LookMingle: Equatable {
    /// One look's forces against the blend: x pace, y spin, z flow, w attraction; its
    /// formations' pulls, x sheets, y lattice, z rings, w columns; and its shapes' weight.
    package struct Side: Equatable {
        package var forces = SIMD4<Float>(repeating: 1)
        package var form = SIMD4<Float>(repeating: 1)
        package var shapes: Float = 1
    }

    /// The values a mingle runs by. `bars` is read once, as a mingle starts; the others are
    /// read each frame, so the director can move them while one runs.
    package struct Values: Equatable {
        /// How long a mingle takes, in bars; 0 for none.
        package var bars: Float
        /// The bars in which a particle changes side twice.
        var sideBars: Float
        /// How far the formations' and shapes' pulls give at the blend's middle.
        var loosest: Float
        /// How long a particle's change of side takes, as a share of its side's cycle.
        package var edge: Float

        /// The panel's values.
        package static func panel(_ base: TuningValues) -> Values {
            Values(
                bars: base.float(.mingleBars), sideBars: base.float(.mingleChurn),
                loosest: base.float(.mingleLoose), edge: base.float(.mingleEdge))
        }
    }

    /// A running mingle, by value: the look it leaves, the look it goes to, and its seconds
    /// so far and in all.
    struct State: Equatable {
        var from: Look
        var to: Look
        var elapsed: Float
        var length: Float
    }

    /// How far the blend has gone to the new look, eased, 0 to 1.
    package var share: Float = 0
    /// Whether a mingle runs; with none, the shaders skip it.
    package var isActive = false
    /// The particles' clock of sides, in turns: each particle changes side twice a turn.
    package var turns: Float = 0
    /// The new look's shape as the shader codes it (`ShapeMix.code`), -1 for none: with two
    /// shapes up, a particle's side says which it takes a place on.
    package var toShape: Float = -1
    package var from = Side()
    package var to = Side()
    /// How far the formations' and shapes' pulls give now.
    package var looseness: Float = 0
    /// How long a particle's change of side takes, as a share of its side's cycle.
    package var edge: Float = 0.12

    package static let none = LookMingle()

    /// The largest ratio to the blend: a look nearly gone has few particles on its side, and
    /// they needn't pull harder than this.
    static let mostRatio: Float = 4

    /// The mingle between `from` and `to` at `share`, with the particles' clock at `turns`.
    /// A loud part takes `loud` of each look's forces toward none, as the director's blend
    /// does (`Director.loudMoodShare`); the formations' pulls stay whole.
    static func between(
        _ from: LookShape, _ to: LookShape, share: Float, loud: Float, turns: Float,
        values: Values
    ) -> LookMingle {
        var mingle = LookMingle()
        mingle.isActive = true
        mingle.share = share
        mingle.turns = turns
        mingle.toShape = to.shapes.first.weight > 0 ? to.shapes.first.code : -1
        // The ratios are to the two looks mixed at the share of particles on the new side,
        // which the switch's ease moves off the blend's share, so the flock's mean force is
        // the blend's.
        let sides = from.mixed(with: to, newSide(share, edge: values.edge))
        mingle.from = side(from, sides, loud: loud)
        mingle.to = side(to, sides, loud: loud)
        mingle.looseness = values.loosest * 4 * share * (1 - share)
        mingle.edge = values.edge
        return mingle
    }

    /// The share of the flock on the new side at the blend's `share`, the mean of the shader's
    /// `mingleSide` over particles whose phases are even over 0 to 1: each is on the new side
    /// while its triangle wave is under `share * (1 + 2 edge) - edge`, crossing over `2 edge`
    /// of the wave with a smoothstep.
    static func newSide(_ share: Float, edge: Float) -> Float {
        let middle = share * (1 + 2 * edge) - edge
        let (low, high) = (max(middle - edge, 0), min(middle + edge, 1))
        let whole = min(max(middle - edge, 0), 1)
        guard high > low else { return whole }
        // The smoothstep's integral, t³ - t⁴/2, from where the ramp is cut.
        func integral(_ t: Float) -> Float { t * t * t - t * t * t * t / 2 }
        func t(_ wave: Float) -> Float { (middle + edge - wave) / (2 * edge) }
        return whole + 2 * edge * (integral(t(low)) - integral(t(high)))
    }

    /// Takes the new look's shape as `shapes` draws it: the director draws each shape's
    /// variant (`Director.driveShapes`), which the look alone doesn't know, and the shader
    /// finds the new look's slot by its kind and variant.
    mutating func drawn(_ shapes: ShapeMix) {
        guard toShape >= 0 else { return }
        let kind = (toShape / 16).rounded(.down)
        if let entry = [shapes.first, shapes.second].first(where: {
            $0.weight > 0 && Float($0.kind.rawValue) == kind
        }) {
            toShape = entry.code
        }
    }

    /// `look`'s forces against `sides`'.
    static func side(_ look: LookShape, _ sides: LookShape, loud: Float) -> Side {
        let (own, all) = (look.mixed(with: LookShape(), loud), sides.mixed(with: LookShape(), loud))
        return Side(
            forces: SIMD4(
                ratio(own.pace, all.pace), ratio(own.spin, all.spin),
                ratio(own.flow, all.flow), ratio(own.attraction, all.attraction)),
            form: SIMD4(
                ratio(look.sheets, sides.sheets), ratio(look.lattice, sides.lattice),
                ratio(look.rings, sides.rings), ratio(look.columns, sides.columns)),
            shapes: ratio(look.shapes.weights.sum(), sides.shapes.weights.sum()))
    }

    /// `value` over `blend`, up to `mostRatio`; 1 where the blend has none, which leaves
    /// nothing to scale.
    static func ratio(_ value: Float, _ blend: Float) -> Float {
        blend > 1e-4 ? min(value / blend, mostRatio) : 1
    }
}

extension ShapeMix.Entry {
    /// The entry's kind and variant as one number, as the shader compares them.
    package var code: Float { Float(kind.rawValue) * 16 + variant }
}

/// The director's mingles (ADR 0281), apart so its step stays short.
extension Director {
    /// The mingle running now, by value; nil with none.
    var mingleState: LookMingle.State? { looks.mingleState }

    /// The values the mingles run by now: the panel's.
    func mingleValues(_ base: TuningValues) -> LookMingle.Values { .panel(base) }

    /// How long a phrase's change of look that marks no boundary mingles its two looks: the
    /// values' bars on a track neither calm nor cutting on phrases; nil on others, or with
    /// no bars, for a plain change.
    func mingleSeconds(
        traits: TrackCharacter.Traits, hardCut: Float, beat: Float, base: TuningValues
    )
        -> Float?
    {
        let bars = mingleValues(base).bars
        guard bars > 0, traits.calm <= LookDirector.calmLooks, hardCut <= 0.5 else { return nil }
        return bars * Float(Self.barBeats) * beat
    }

    /// Turns the particles' clock of sides by `dt`.
    mutating func turnSides(dt: Float, beat: Float, base: TuningValues) {
        mingleTurns += dt / (mingleValues(base).sideBars * Float(Self.barBeats) * beat)
        mingleTurns -= mingleTurns.rounded(.down)
    }

    /// The frame's mingle, with `loud` of each look's forces taken toward none; `.none`
    /// while no mingle runs.
    func mingleFrame(loud: Float, base: TuningValues) -> LookMingle {
        guard let mingle = looks.mingle else { return .none }
        return .between(
            mingle.from, mingle.to, share: mingle.share, loud: loud, turns: mingleTurns,
            values: mingleValues(base))
    }
}
