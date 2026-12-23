import simd

/// The shape the 99u formations pull to, as GPU codes; 0 is none (ADR 0260).
package enum ShapeKind: Int, CaseIterable {
    case none = 0
    case helix, torusKnot, galaxy, sphere, torus, mobius, tunnel
    case cymatics, waveTerrain, landscape, attractor, nova, fountain, subFlocks
    /// The mirror's planes (ADR 0351), a field form only: it has no places.
    case mirror
    /// The tunnel's walls (ADR 0352), the tunnel's field form, which the renderer shows in its
    /// place under the treatment (`asField`): it has no places.
    case walls
    /// The older columns and rings, which draw nothing here: their pull is the look's own
    /// (`LookShape.columns`, `.rings`). Each only holds a slot of a `ShapeMix`, which times a
    /// change between them and a shape: the mix's fade, a mingle's ratios, and a shape's retie,
    /// which draws from the seed (ADR 0353's amendment).
    case columns, rings

    /// The share of the flock's disc, the bounding sphere seen from the camera, that the shape's
    /// places cover from its framing camera, measured at 1920 by 1080 (99u's Legibility). The
    /// tunnel's walls pass the camera and fill the frame, so it counts as covering it all.
    var cover: Float {
        switch self {
        case .none, .columns, .rings: 1
        case .helix: 0.025
        case .torusKnot: 0.044
        case .galaxy: 0.039
        case .sphere: 0.109
        case .torus: 0.098
        case .mobius: 0.074
        case .tunnel: 1
        case .cymatics: 0.1
        case .waveTerrain: 0.2
        case .landscape: 0.2
        case .attractor: 0.06
        case .nova: 0.36
        case .fountain: 0.1
        case .subFlocks: 0.08
        case .mirror: 0.3
        case .walls: 1
        }
    }

    /// Whether the shape has places to fall back on without the organic treatment: all but the
    /// mirror's planes, a field form only (ADR 0351), whose look without the treatment is the
    /// old fold, the tunnel's walls (ADR 0352), whose is the tunnel's rings, and the older
    /// columns and rings, which are no shape of the library.
    var hasPlaces: Bool { ![.mirror, .walls, .columns, .rings].contains(self) }

    /// The kind this shape is shown as under the treatment: the tunnel's walls for its rings
    /// (ADR 0352), none for the older columns and rings, every other kind itself.
    var asField: ShapeKind {
        switch self {
        case .tunnel: .walls
        case .columns, .rings: .none
        default: self
        }
    }

    /// The kind this shape shows as, with the organic treatment in (`fields`) or not: under it
    /// its field form (`asField`); without it itself if it has places, and nothing if not
    /// (ADR 0351, 0352); nothing either way for the older columns and rings. The one place the
    /// renderer's mix (`ShapeMix.shown`) and the kernels the director waits for
    /// (`SteerKernel.needed`) both take it from.
    func shown(fields: Bool) -> ShapeKind? {
        if self == .columns || self == .rings { return nil }
        return fields ? asField : hasPlaces ? self : nil
    }

    /// The shapes' radius R as a share of the flock's bounding sphere.
    package static let radiusShare: Float = 0.6

    /// The share of the flock's disc the held particles may crowd into before their light is
    /// divided down (99u's Legibility): a shape stays brighter than the free flock around it,
    /// whose light spreads over a few times that, but a thin one doesn't stack to white.
    static let crowdedCover: Float = 0.12

    /// The nova's shell radius, in the shapes' radius, at rest and at full.
    package static let novaRadii: (rest: Float, full: Float) = (0.12, 1)
    /// The sphere's radius, in the shapes' radius, with no pump, and what a full pump adds.
    package static let sphereRadii: (rest: Float, pump: Float) = (0.55, 0.3)

    /// The nova's shell radius at `shell`, 0 to 1 (`ShapeMusic`'s).
    static func novaRadius(_ shell: Float) -> Float {
        novaRadii.rest + (novaRadii.full - novaRadii.rest) * shell
    }

    /// What the light of a particle held to this shape is multiplied by, with `share` of the
    /// flock held: 1 until the share's light over the shape's cover passes `crowdedCover`'s.
    /// A nova's cover follows its shell, `nova` 0 to 1, as a sphere's would; as a field
    /// (`field`, ADR 0350) its core is a body of the sphere's size and takes the sphere's cover.
    package func light(share: Float, nova: Float, field: Bool = false) -> Float {
        let radius = Self.novaRadius(nova) * Self.radiusShare
        let covered = self == .nova ? (field ? Self.sphere.cover : radius * radius) : cover
        return min(1, covered / (max(share, 1e-3) * Self.crowdedCover))
    }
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

    /// This mix `share` of the way to `other`. A change that starts while another still eases
    /// can bring more shapes than the shader's two slots, and keeping the two strongest would
    /// drop the weakest from its weight to 0 in a frame. Instead the weakest old ones not in
    /// `other` fade as a whole shape does, their weight less the share, and the new ones wait,
    /// weighing nothing, until they have, then rise to their full weight by the change's end.
    package func mixed(with other: ShapeMix, _ share: Float) -> ShapeMix {
        func shown(_ mix: ShapeMix) -> [Entry] {
            [mix.first, mix.second].filter { $0.kind != .none && $0.weight > 0 }
        }
        func among(_ entries: [Entry]) -> (Entry) -> Bool {
            { entry in entries.contains { $0.kind == entry.kind && $0.variant == entry.variant } }
        }
        let (old, new) = (shown(self), shown(other))
        let incoming = new.filter { !among(old)($0) }
        let excess = old.count + incoming.count - 2
        let leaving = Array(
            old.filter { !among(new)($0) }.sorted { $0.weight < $1.weight }.prefix(max(excess, 0)))
        // With none leaving, `gone` is 0 and the new ones rise with the share.
        let gone = leaving.map(\.weight).max() ?? 0
        let rise = max(share - gone, 0) / max(1 - gone, 1e-3)
        func scaled(_ entry: Entry, _ weight: Float) -> Entry {
            Entry(kind: entry.kind, variant: entry.variant, weight: weight)
        }
        let fading = old.map {
            scaled($0, among(leaving)($0) ? max($0.weight - share, 0) : $0.weight * (1 - share))
        }
        let rising = new.map { scaled($0, $0.weight * (among(incoming)($0) ? rise : share)) }
        return ShapeMix(strongestOf: fading + rising)
    }

    /// For the shader: the first's kind and variant, then the second's.
    package var kinds: SIMD4<Float> {
        SIMD4(
            Float(first.kind.rawValue), first.variant, Float(second.kind.rawValue),
            second.variant)
    }

    /// The first's weight, then the second's.
    package var weights: SIMD2<Float> { SIMD2(first.weight, second.weight) }

    /// This mix as it shows: with the organic treatment in (`fields`), each kind as its field
    /// form (`ShapeKind.asField`, ADR 0352); elsewhere the kinds that have no places dropped
    /// (`ShapeKind.hasPlaces`), so a look of such a kind is as it was before the kind had a
    /// field (ADR 0351); the older columns and rings dropped either way.
    package func shown(fields: Bool = true) -> ShapeMix {
        let entries = [first, second].compactMap { entry -> Entry? in
            entry.kind.shown(fields: fields).map {
                Entry(kind: $0, variant: entry.variant, weight: entry.weight)
            }
        }
        guard entries != [first, second] else { return self }
        return ShapeMix(strongestOf: entries)
    }

    /// The weight of `kind` in the mix, 0 to 1.
    package func weight(of kind: ShapeKind) -> Float {
        min([first, second].reduce(0) { $0 + ($1.kind == kind ? $1.weight : 0) }, 1)
    }
}

extension Formation {
    /// Whether this is one of the shape library's formations (ADR 0260), a shape with places.
    /// The mirror is an older formation whose planes are a field under the treatment alone
    /// (ADR 0351).
    package var isLibraryShape: Bool { shapeKind != .none && shapeKind.hasPlaces }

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
        case .cymatics: .cymatics
        case .waveTerrain: .waveTerrain
        case .landscape: .landscape
        case .attractor: .attractor
        case .nova: .nova
        case .fountain: .fountain
        case .subFlocks: .subFlocks
        // Its planes, under the organic treatment alone (ADR 0351).
        case .mirror: .mirror
        // A slot in the mix alone, which draws nothing.
        case .columns: .columns
        case .rings: .rings
        case .director, .ribbons, .field, .vortex, .shells, .sheets, .lattice, .takeover,
            .cells:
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
