import Foundation

/// How much of the body the snare's throw takes on the look the director holds (ADR 0442):
/// the whole body, as before; one side of it; a few pieces of it; or a scattered share of its
/// particles; or, on a soft passage, none, its edges lit in place of a throw. The owner, 2026-12-17, on Traversable Wormhole at 1:24: the snare "could scatter
/// parts, highlights, swimmers away from the scene, little moments and fragments". A new draw
/// comes with each change of look and holds until the next, from a stream of its own, so the
/// spray's, the target's and the director's draws keep their order; it takes one number
/// whatever it decides. How much of the body a part takes follows the passage's level: a
/// little on a soft passage, half on a loud one.
package struct SnareParts {
    package enum Kind: String, Equatable, Sendable, CaseIterable {
        /// Every particle, as before.
        case whole
        /// The particles that lie one way from the body's centre, a side or a lobe of the form,
        /// with a soft, uneven edge; the way new to each snare.
        case side
        /// A few pieces of the body, the high places of a smooth noise through it, new to each
        /// snare.
        case pieces
        /// A share of the particles, picked by their own numbers anew for each snare, as the
        /// tracers pick theirs: a fine scatter out of a body that holds.
        case dust
    }

    /// One look's part: its kind and the share of the body it takes, 0 to 1 (1 for the whole).
    package struct Part: Equatable, Sendable {
        package var kind = Kind.whole
        package var share: Float = 1
        /// The highlights, in place of a throw: the form's edges, the particles at its outline
        /// as the camera sees it, in uneven stretches new to each snare, light up and barely
        /// move, `share` of an even spread of them. Taken in place of the whole body's throw
        /// on a soft passage, the kind left `whole`.
        package var edges = false

        package static let whole = Part()
    }

    /// Each kind's share of the draws at Snare Parts 1; the parts' weights are multiplied by
    /// the lever, so at 0 every look throws the whole body.
    static let weights: [(Kind, Float)] = [
        (.whole, 0.4), (.side, 0.2), (.pieces, 0.2), (.dust, 0.2),
    ]
    /// The stream's salt, apart from the spray's and the target's.
    static let salt: UInt32 = 0x0441_5A4E
    /// The share of the body a part takes, from a soft passage to a loud one: the director's
    /// intensity over `levels`, eased.
    static let shares: ClosedRange<Float> = 0.15...0.5
    static let levels: ClosedRange<Float> = 0.05...0.5
    /// The share of the looks that throw the whole body which light their edges instead, on the
    /// softest passage at Snare Parts 1: none on a loud one, the lever's share between.
    static let highlightShare: Float = 0.5

    /// The look's number, 0 to 1, which picks its kind by the weights at the lever's value.
    private(set) var drawn: Float = 0
    /// Set by a measure to hold one kind whatever the look and the lever, and with `pinnedEdges`
    /// the highlights.
    var pinned: Kind?
    var pinnedEdges = false
    private var random = SeededRandom(seed: 1)
    private var seed: UInt32?
    /// The director's count of changes of look when this last drew.
    private var changes = 0

    /// Follows the director: a new `seed` starts the stream over from it; a new count of
    /// `changes` of look draws again.
    mutating func follow(seed: UInt32, changes: Int) {
        if seed != self.seed {
            self.seed = seed
            random = SeededRandom(seed: seed ^ Self.salt)
        }
        if changes != self.changes { drawn = random.next() }
        self.changes = changes
    }

    /// The kind `number`, 0 to 1, picks at Snare Parts `lever`.
    static func kind(_ number: Float, lever: Float) -> Kind {
        let lever = min(max(lever, 0), 1)
        let scaled = weights.map { ($0.0, $0.0 == .whole ? $0.1 : $0.1 * lever) }
        var pick = number * scaled.reduce(0) { $0 + $1.1 }
        for (kind, weight) in scaled where weight > 0 {
            if pick < weight { return kind }
            pick -= weight
        }
        return .whole
    }

    /// Whether a look whose number, 0 to 1, gives the whole body at Snare Parts `lever` lights
    /// its edges instead at the passage's `level`: the top of the whole's draws, by
    /// `highlightShare` times the lever times how soft the passage is. Each look keeps one
    /// number, so a look lights where the music is soft and throws where it is loud.
    static func highlights(_ number: Float, lever: Float, level: Float) -> Bool {
        let lever = min(max(lever, 0), 1)
        let total = weights.reduce(Float(0)) { $0 + ($1.0 == .whole ? $1.1 : $1.1 * lever) }
        let whole = weights.first { $0.0 == .whole }!.1 / total
        let soft = 1 - TrackCharacter.smooth(level, levels)
        let share = highlightShare * lever * soft
        return share > 0 && number < whole && number >= whole * (1 - share)
    }

    /// The part the snare takes now, at the passage's `level` (the director's intensity) and
    /// Snare Parts `lever`.
    func part(level: Float, lever: Float) -> Part {
        let kind = pinned ?? Self.kind(drawn, lever: lever)
        let edges =
            pinnedEdges
            || (pinned == nil && kind == .whole
                && Self.highlights(drawn, lever: lever, level: level))
        guard kind != .whole || edges else { return .whole }
        let share =
            Self.shares.lowerBound
            + (Self.shares.upperBound - Self.shares.lowerBound)
            * TrackCharacter.smooth(level, Self.levels)
        return edges
            ? Part(kind: .whole, share: share, edges: true) : Part(kind: kind, share: share)
    }
}
