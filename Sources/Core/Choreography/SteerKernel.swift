import simd

/// A kernel the steer pass may run (ADR 0251, 0281, 0284): a variant of `steerParticles`
/// specialized by function constants, plain or with a mingle's code. The renderer compiles the
/// plain variant first and the others alongside it, and tells the director which are ready
/// (`LookDirector.steerReady`), so a pick never needs one still compiling.
package struct SteerKernel: Hashable, Sendable {
    /// Which specialization: without the shape library's code, for a frame with no shape up,
    /// and with it, wave 1's shapes alone or the audio-reactive ones too, each without the
    /// field forms' code and with it, and with the field forms' code alone, without the
    /// places', and that with the helix's guide alone, the sphere's or the torus knot's; the
    /// audio-reactive one with the landscape's code alone; and with every shape's code and the
    /// guides of the forms rebuilt as fields, the mirror's planes and the tunnel's walls, which
    /// no other kernel has (ADR 0351, 0352).
    package enum Variant: Int, CaseIterable, Sendable {
        case plain, shapes, music, field, musicField, fieldOnly, helix, sphere, knot, landscape,
            rebuilt
    }

    package var variant: Variant
    /// With a mingle's code (ADR 0281), the variant's twin.
    package var mingle = false
    /// The one form of `pinnedForms` it is compiled for: a field form, with its guide alone and
    /// without the audio-reactive kinds' and the places' code (ADR 0363, 0526), or an
    /// audio-reactive kind with no field, with its code alone (ADR 0530); nil for the variant's
    /// kernel with all it has.
    package var pinned: ShapeKind?

    package init(_ variant: Variant, mingle: Bool = false, pinned: ShapeKind? = nil) {
        self.variant = variant
        self.mingle = mingle
        self.pinned = pinned
    }

    /// The forms with a kernel of their own, and the variant with every form's code it is
    /// pinned from: the forms rebuilt as fields (ADR 0363), the audio-reactive ones drawn as
    /// fields (ADR 0526), and the fountain and the wave terrain, which have no field (ADR 0530).
    /// A form shown alone steps on its own; beside another form, or one not here, on its
    /// variant's.
    static let pinnedForms: [(variant: Variant, form: ShapeKind)] = [
        (.rebuilt, .mirror), (.rebuilt, .walls), (.fieldOnly, .cymatics), (.fieldOnly, .nova),
        (.fieldOnly, .subFlocks), (.music, .fountain), (.music, .waveTerrain),
    ]

    /// The kernel pinned to `form`, or nil for a form without one.
    package static func pinned(to form: ShapeKind, mingle: Bool = false) -> SteerKernel? {
        pinnedForms.first { $0.form == form }
            .map { SteerKernel($0.variant, mingle: mingle, pinned: form) }
    }

    /// Every kernel, in the order the renderer compiles them: the plain one, then the twin
    /// of the plain one, which a mingle between two free looks needs, then each class of
    /// formation's kernels from a free look's, with its twin: wave 1's shapes of places, the
    /// field forms alone, a field form beside a shape of places, the audio-reactive shapes,
    /// those beside a field form, the rebuilt forms, and each form pinned to its guide.
    package static let ordered: [SteerKernel] =
        [SteerKernel(.plain), SteerKernel(.plain, mingle: true)]
        + [
            Variant.shapes, .fieldOnly, .helix, .sphere, .knot, .field, .music, .landscape,
            .musicField, .rebuilt,
        ]
        .flatMap { [SteerKernel($0), SteerKernel($0, mingle: true)] }
        + pinnedForms.flatMap {
            [
                SteerKernel($0.variant, pinned: $0.form),
                SteerKernel($0.variant, mingle: true, pinned: $0.form),
            ]
        }
    package static let all = Set(ordered)

    /// The variant for the shader's shape kinds and weights, as the uniforms carry them, with
    /// the field forms' prominence over 0 or not: with no shape up, the plain one, whose lack
    /// of the shape library's registers spares every particle; with an audio-reactive kind in
    /// either slot that isn't up as a field, the one with theirs, or with the landscape's alone
    /// where no other kind is in either slot; with a field form in either slot and the prominence
    /// over 0, as `shapeHold` reads them, the one with the fields'; and with fields and no
    /// shape of places up, the one with the fields' code alone, or with no field form but the
    /// helix up, the helix's, or but the sphere, the sphere's, or but the torus knot, the
    /// knot's; with a rebuilt form up as a field, the mirror's planes or the tunnel's walls,
    /// the rebuilt forms', whatever is beside them.
    package static func variant(kinds: SIMD4<Float>, weights: SIMD2<Float>, field prominent: Bool)
        -> Variant
    {
        guard weights.x > 0 || weights.y > 0 else { return .plain }
        let field = prominent && (isField(kinds.x) || isField(kinds.z))
        if field && (isRebuilt(kinds.x) || isRebuilt(kinds.z)) { return .rebuilt }
        if runsMusic(kinds.x, field: field) || runsMusic(kinds.z, field: field) {
            if field { return .musicField }
            return isOrNone(kinds.x, .landscape) && isOrNone(kinds.z, .landscape)
                ? .landscape : .music
        }
        guard field else { return .shapes }
        let places =
            holdsPlaces(kinds.x, weight: weights.x) || holdsPlaces(kinds.z, weight: weights.y)
        guard !places else { return .field }
        func alone(_ form: ShapeKind) -> Bool {
            !isField(kinds.x, other: form) && !isField(kinds.z, other: form)
        }
        if alone(.helix) { return .helix }
        if alone(.sphere) { return .sphere }
        return alone(.torusKnot) ? .knot : .fieldOnly
    }

    /// The kernel for the uniforms' shapes, as `variant` reads them, with a mingle's code or
    /// not: the one pinned to a form of `pinnedForms` where that form is the only field form in
    /// either slot, no audio-reactive kind but it is in either and no shape of places is up, or
    /// where the fountain or the wave terrain is the only kind in either, so the code it leaves
    /// out never runs (ADR 0363, 0530).
    package static func kernel(
        kinds: SIMD4<Float>, weights: SIMD2<Float>, field: Bool, mingle: Bool
    ) -> SteerKernel {
        let variant = variant(kinds: kinds, weights: weights, field: field)
        if variant == .music {
            // Whatever a slot's weight, as the landscape's.
            let alone = pinnedForms.first {
                $0.variant == .music && isOrNone(kinds.x, $0.form) && isOrNone(kinds.z, $0.form)
            }
            return SteerKernel(.music, mingle: mingle, pinned: alone?.form)
        }
        guard variant == .rebuilt || variant == .fieldOnly,
            !runsMusic(kinds.x, field: field), !runsMusic(kinds.z, field: field),
            !holdsPlaces(kinds.x, weight: weights.x), !holdsPlaces(kinds.z, weight: weights.y)
        else { return SteerKernel(variant, mingle: mingle) }
        let pinned = pinnedForms.first {
            $0.variant == variant && !isField(kinds.x, other: $0.form)
                && !isField(kinds.z, other: $0.form)
        }
        return SteerKernel(variant, mingle: mingle, pinned: pinned?.form)
    }

    /// Every kernel a flock may step with while its shapes are among `kinds`, in either slot
    /// at any weight, with the field forms' prominence over 0 or not, each kind as it shows
    /// then (`ShapeKind.shown`, the tunnel as its walls under the treatment), and with `mingle`,
    /// their twins too: what a change among those shapes may need, whatever the blend and the
    /// organic treatment do while it eases.
    static func needed(_ kinds: Set<ShapeKind>, mingle: Bool) -> Set<SteerKernel> {
        let slots = Array(kinds.union([.none]))
        var needed: Set<SteerKernel> = []
        for x in slots {
            for z in slots {
                for weights in [SIMD2<Float>(1, 0), SIMD2(0, 1), SIMD2(1, 1), SIMD2(0, 0)] {
                    // A slot of no kind is never up: `ShapeMix` drops its entries.
                    if weights.x > 0 && x == .none || weights.y > 0 && z == .none { continue }
                    for field in [false, true] {
                        // A kind that doesn't show is no slot.
                        let (shownX, shownZ) = (x.shown(fields: field), z.shown(fields: field))
                        let up = SIMD2<Float>(shownX == nil ? 0 : 1, shownZ == nil ? 0 : 1)
                        let kinds = SIMD4(
                            Float((shownX ?? .none).rawValue), 0, Float((shownZ ?? .none).rawValue),
                            0)
                        for twin in mingle ? [false, true] : [false] {
                            needed.insert(
                                kernel(
                                    kinds: kinds, weights: weights * up, field: field,
                                    mingle: twin))
                        }
                    }
                }
            }
        }
        return needed
    }

    /// Whether the uniforms' `kind` is one of the audio-reactive kinds, cymatics and up, short
    /// of the forms rebuilt as fields (ADR 0351, 0352), which have no places for their code
    /// to hold.
    private static func isMusic(_ kind: Float) -> Bool {
        kind > Float(ShapeKind.cymatics.rawValue) - 0.5
            && kind < Float(ShapeKind.mirror.rawValue) - 0.5
    }

    /// Whether the uniforms' `kind` runs the audio-reactive kinds' code: one of them, but for
    /// one drawn as a field, with the field forms' prominence over 0 (`field`), which runs its
    /// guide's alone (ADR 0526).
    private static func runsMusic(_ kind: Float, field: Bool) -> Bool {
        isMusic(kind) && !(field && isField(kind))
    }

    /// Whether the uniforms' `kind` is a form rebuilt as a field whose guide only the rebuilt
    /// forms' kernel has: the mirror's planes or the tunnel's walls (ADR 0351, 0352).
    private static func isRebuilt(_ kind: Float) -> Bool {
        [ShapeKind.mirror, .walls].contains { Float($0.rawValue) == kind }
    }

    /// Whether each kind, by its raw value, is drawn as a field (`ShapeKind.organicField`).
    private static let fieldKinds = ShapeKind.allCases.map(\.organicField)

    /// Whether the uniforms' `kind` is drawn as a field, taken to the nearest kind as the
    /// kernel's `organicHasField(uint(kind + 0.5))` does; a kind out of range, or not a number,
    /// isn't.
    private static func isField(_ kind: Float) -> Bool {
        guard kind >= 0, kind + 0.5 < Float(fieldKinds.count) else { return false }
        return fieldKinds[Int(kind + 0.5)]
    }

    /// Whether the uniforms' `kind` is a field form other than `form`. The helix, the sphere
    /// and the torus knot have kernels of their own: the galaxy's and the torus's guides
    /// compiled alone round a step's velocities up to 7e-7 and 1e-5 from the fields' kernel's.
    private static func isField(_ kind: Float, other form: ShapeKind) -> Bool {
        isField(kind) && Int(kind + 0.5) != form.rawValue
    }

    /// Whether the uniforms' `kind`, taken to the nearest kind, is `form` or none; not a number
    /// isn't. The landscape, the fountain and the wave terrain have kernels of their own, picked
    /// whatever a slot's weight, so a slot at weight 0 of another kind keeps the general kernel
    /// through a fade.
    private static func isOrNone(_ kind: Float, _ form: ShapeKind) -> Bool {
        abs(kind) < 0.5 || abs(kind - Float(form.rawValue)) < 0.5
    }

    /// Whether a slot of kind `kind` at weight `weight` holds a shape of places, with the
    /// fields' code running: a kind up that is neither a field nor none, whose places
    /// `shapeDelta` has nothing for. A slot at weight 0 gives every particle a share of 0.
    private static func holdsPlaces(_ kind: Float, weight: Float) -> Bool {
        weight > 0 && !isField(kind) && !(kind > -0.5 && kind < 0.5)
    }
}
