import simd

/// The shape the 99u formations pull to, as GPU codes; 0 is none (ADR 0260).
package enum ShapeKind: Int {
    case none = 0
    case helix, torusKnot, galaxy, sphere, torus, mobius, tunnel
}

/// Up to two shapes the generic pull in `FlockFormationShaders` takes the flock to, each with a
/// variant (the strands of a helix, the knot's (p, q), the arms of a galaxy, the lobes of a
/// sphere) and a weight, so one look eases into the next and a variant crossfades into another.
package struct ShapeMix: Equatable {
    package struct Entry: Equatable {
        package var kind: ShapeKind
        package var variant: Float
        package var weight: Float
    }

    package var first = Entry(kind: .none, variant: 0, weight: 0)
    package var second = Entry(kind: .none, variant: 0, weight: 0)

    package init() {}

    /// `kind` alone at weight 1, or nothing for `.none`.
    package init(_ kind: ShapeKind, variant: Float = 0) {
        if kind != .none { first = Entry(kind: kind, variant: variant, weight: 1) }
    }

    /// The two strongest of `entries`, strongest first, those of one kind and variant summed
    /// and those of no kind or no weight dropped.
    package init(strongestOf entries: [Entry]) {
        var merged: [Entry] = []
        for entry in entries where entry.kind != .none && entry.weight > 0 {
            if let index = merged.firstIndex(where: {
                $0.kind == entry.kind && $0.variant == entry.variant
            }) {
                merged[index].weight += entry.weight
            } else {
                merged.append(entry)
            }
        }
        // A stable sort, so a tie keeps the order it came in.
        let ranked = merged.enumerated().sorted {
            $0.element.weight != $1.element.weight
                ? $0.element.weight > $1.element.weight : $0.offset < $1.offset
        }.map(\.element)
        if ranked.count > 0 { first = ranked[0] }
        if ranked.count > 1 { second = ranked[1] }
    }

    /// This mix `share` of the way to `other`.
    package func mixed(with other: ShapeMix, _ share: Float) -> ShapeMix {
        func scaled(_ entry: Entry, _ by: Float) -> Entry {
            Entry(kind: entry.kind, variant: entry.variant, weight: entry.weight * by)
        }
        return ShapeMix(
            strongestOf: [
                scaled(first, 1 - share), scaled(second, 1 - share),
                scaled(other.first, share), scaled(other.second, share),
            ])
    }

    /// For the shader: the first's kind and variant, then the second's.
    package var kinds: SIMD4<Float> {
        SIMD4(
            Float(first.kind.rawValue), first.variant, Float(second.kind.rawValue),
            second.variant)
    }

    /// The first's weight, then the second's.
    package var weights: SIMD2<Float> { SIMD2(first.weight, second.weight) }
}

extension Formation {
    /// The shape this formation pulls to through `ShapeMix`, none for the older ones.
    var shapeKind: ShapeKind {
        switch self {
        case .helix: .helix
        case .torusKnot: .torusKnot
        case .galaxy: .galaxy
        case .sphere: .sphere
        case .torus: .torus
        case .mobius: .mobius
        case .tunnel: .tunnel
        case .director, .ribbons, .field, .vortex, .shells, .sheets, .lattice, .mirror, .rings,
            .columns, .takeover:
            .none
        }
    }

    /// The variant a look starts with before `ShapeDrive` draws one: two strands, the first knot,
    /// three arms, a plain sphere.
    var defaultVariant: Float {
        switch self {
        case .helix: 2
        case .galaxy: 3
        default: 0
        }
    }
}
