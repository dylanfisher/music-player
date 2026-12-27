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
    /// `toShape` where both looks have the one shape, which then holds both sides: given its
    /// code, the side still on the old look was let go of it, most of the flock early in a blend.
    static let keeps: Float = -2
    package var from = Side()
    package var to = Side()
    /// How far the formations' and shapes' pulls give now.
    package var looseness: Float = 0
    /// How long a particle's change of side takes, as a share of its side's cycle.
    package var edge: Float = 0.12
    /// How the share runs over the body (ADR 0495), last, so a mingle without patches prints
    /// as it did.
    package var patch = Patch()

    package static let none = LookMingle()

    /// The mingle in patches (ADR 0495): how far the share runs unevenly over the body, the
    /// noise's scale in 1/u and where it has drifted to. A weight of 0 runs one share.
    package struct Patch: Equatable, CustomStringConvertible {
        package var weight: Float = 0
        package var scale: Float = 1
        package var drift = SIMD3<Float>.zero
        /// How far the dense places go first and the sparse last, and how far the noise runs
        /// strand by strand along the look's own lines (ADR 0553), each 0 to 1.
        package var dense: Float = 0
        package var strands: Float = 0
        /// How far the share runs by `FormSpreadField`'s order in place of the noise (ADR 0639), and
        /// the change it is, by which the field starts again.
        package var spread: Float = 0
        package var change = 0

        /// The noise's scale, drawn for each mingle, in 1/u: about two to three patches across
        /// the body.
        static let scales: ClosedRange<Float> = 0.9...1.5
        /// How fast the noise drifts, in its own units a second, so the front wanders.
        static let driftSpeed: Float = 0.03
        private static let salt: UInt32 = 0x0495_9A7C
        /// The least of `dense` and `strands` a mingle draws, and the most.
        static let leans: ClosedRange<Float> = 0.55...1

        package var description: String {
            (weight > 0 ? "weight \(weight) scale \(scale) drift \(drift)" : "no patches")
                + (spread > 0 ? " spreading \(spread)" : "")
        }

        /// The patches at Mingle in Patches `lever` for the mingle the change after `change`
        /// changes of the track seeded `seed` started, `seconds` into it; none at 0.
        static func drawn(lever: Float, seed: UInt32, change: Int, seconds: Float) -> Patch {
            guard lever > 0 else { return Patch() }
            var random = SeededRandom(
                seed: seed ^ salt ^ (UInt32(truncatingIfNeeded: change) &* 0x27D4_EB2F))
            let scale = scales.lowerBound + random.next() * (scales.upperBound - scales.lowerBound)
            let start = SIMD3(random.next(), random.next(), random.next()) * 64
            let way = SIMD3(random.next(), random.next(), random.next()) * 2 - 1
            let unit = simd_length(way) > 1e-3 ? simd_normalize(way) : SIMD3<Float>(1, 0, 0)
            func lean() -> Float {
                lever
                    * (leans.lowerBound
                        + random.next() * (leans.upperBound - leans.lowerBound))
            }
            return Patch(
                weight: lever, scale: scale, drift: start + unit * driftSpeed * seconds,
                dense: lean(), strands: lean())
        }
    }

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
        let (old, new) = (from.shapes.first, to.shapes.first)
        mingle.toShape =
            new.weight <= 0 ? -1 : old.weight > 0 && old.code == new.code ? keeps : new.code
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

    /// Takes the new look's shape in the variant the director drew for it, `variant`, or
    /// with none drawn the look's own (`Director.driveShapes`), and the shader finds the new
    /// look's slot by that code. With no slot of `shapes` showing it, as when the old
    /// look's variant of the same kind still shows alone, it has none, and the shapes wipe.
    mutating func drawn(_ shapes: ShapeMix, variant: Float?) {
        guard toShape >= 0 else { return }
        let code =
            (toShape / 16).rounded(.down) * 16
            + (variant ?? toShape.truncatingRemainder(dividingBy: 16))
        let showing = [shapes.first, shapes.second].contains { $0.weight > 0 && $0.code == code }
        toShape = showing ? code : -1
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

    /// The values the mingles run by now: the orchestrator's (ADR 0267), the panel's values
    /// their centres; with the panel's length at 0, none.
    func mingleValues(_ base: TuningValues) -> LookMingle.Values {
        // The orchestrator eases a value the panel zeroes down to it; a mingle stops at once.
        guard base.float(.mingleBars) > 0 else { return .panel(base) }
        let now = orchestrator.current(base: base)
        return LookMingle.Values(
            bars: now.mingleBars, sideBars: now.mingleChurn, loosest: now.mingleLoose,
            edge: now.mingleEdge)
    }

    /// How long a phrase's change of look that marks no boundary mingles its two looks, over
    /// the values' bars: every such change on a track that doesn't cut on phrases, calm or
    /// neutral; on one that does, the change in `hardPhrase` where its index is odd, so a
    /// mingle takes the place of a cut and adds none, and over a beat less than the phrase at
    /// most, so the next phrase's cut still finds it ended. The index is the phrase's place on
    /// the track's grid, so a seek gives the same answer as playing through. Longer Mingles
    /// stretches it by a draw for the next change (`MingleLength`, ADR 0495). Nil for a
    /// plain change, with no bars, or on a hard track with no phrase given.
    func mingleSeconds(
        hardCut: Float, beat: Float, base: TuningValues,
        hardPhrase: (index: Int, seconds: Float)? = nil
    ) -> Float? {
        let bars = mingleValues(base).bars
        let seconds = MingleLength.stretched(
            bars * Float(Self.barBeats) * beat * (1 - QuickFeel.shorter * quick),
            lever: base.float(.mingleLength),
            traits: part.mixed(character.traits), seed: trackSeed, change: looks.changes, beat: beat
        )
        guard bars > 0 else { return nil }
        if hardCut <= 0.5 { return seconds }
        guard let hardPhrase, hardPhrase.index % 2 == 1 else { return nil }
        return min(seconds, hardPhrase.seconds - beat)
    }

    /// The phrase a beat is in, by its place on the track's grid: the deep map's phrases where
    /// its bars are sure and `position` is known, else the clock's count.
    func phraseIndex(at position: Double?, sure: Bool) -> Int {
        if sure, let position, let index = plan?.phrases(at: position)?.index(at: position) {
            return index
        }
        return clock.beats / phraseBeats
    }

    /// How long a calm track's drift changes the look, and whether it mingles: a mingle over
    /// the values' bars, or where none may, the panel's crossfade; and how far ahead a
    /// section's start holds it off: the length before Longer Mingles stretched it (ADR 0495),
    /// since a section's change ends a running mingle at once.
    func drift(beat: Float, base: TuningValues) -> (seconds: Float, mingles: Bool, window: Float) {
        let mingle = mingleSeconds(hardCut: 0, beat: beat, base: base)
        let seconds = mingle ?? base.float(.ambientFade)
        let plain = mingleValues(base).bars * Float(Self.barBeats) * beat
        return (seconds, mingle != nil, mingle == nil ? seconds : min(seconds, plain))
    }

    /// The share of each look's forces a loud part takes toward none, at `loud` from -1
    /// at the quietest to 1 at the most intense.
    static func loudShare(_ loud: Float) -> Float { loudMoodShare * max(loud, 0) }

    /// Turns the particles' clock of sides by `dt` and writes the frame's mingle to
    /// `direction`, `.none` while no mingle runs, its new shape the one in `shapes`, which
    /// has the variants the director drew. The panel's length at 0 ends a running mingle,
    /// its rest a quick change over a beat, as N's.
    mutating func mingle(
        _ direction: inout Direction, _ shapes: ShapeMix, dt: Float, beat: Float, loud: Float,
        base: TuningValues
    ) {
        let values = mingleValues(base)
        if values.bars <= 0 { looks.unmingle(over: beat) }
        looks.mingleSideBars = values.sideBars
        looks.mingleTurns += dt / (values.sideBars * Float(Self.barBeats) * beat)
        looks.mingleTurns -= looks.mingleTurns.rounded(.down)
        guard let mingle = looks.mingle else {
            direction.mingle = .none
            return
        }
        direction.mingle = .between(
            mingle.from, mingle.to, share: mingle.share, loud: Self.loudShare(loud),
            turns: looks.mingleTurns, values: values)
        let kind = mingle.to.shapes.first.kind
        direction.mingle.drawn(shapes, variant: self.shapes.variant(of: kind))
        direction.mingle.patch = .drawn(
            lever: base.float(.minglePatches), seed: trackSeed, change: looks.changes,
            seconds: mingleState?.elapsed ?? 0)
        guard looks.spread != nil else { return }
        (direction.mingle.patch.spread, direction.mingle.patch.change) = (
            min(max(base.float(.formSpread), 0), 1), looks.changes
        )
    }
}
