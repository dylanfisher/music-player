import Foundation

/// Who the snare's throw takes on a look with swimmers (ADR 0440): the body alone, as before;
/// the swimmers alone, which shoot off along their own ways and come back while the body
/// holds; or both. The owner, 2026-12-17, on Traversable Wormhole at 1:24: the snare "could
/// scatter parts, highlights, swimmers away from the scene, little moments and fragments". A
/// new draw comes with each change of look and holds until the next, from a stream of its own,
/// so the spray's draws and the director's keep their order; it takes one number whatever it
/// decides.
package struct SnareTarget {
    package enum Who: String, Equatable, Sendable, CaseIterable {
        case body, swimmers, both
    }

    /// Each one's share of the draws on a look with swimmers.
    static let weights: [(Who, Float)] = [(.body, 0.4), (.swimmers, 0.3), (.both, 0.3)]
    /// The stream's salt, apart from the spray's and the swimmers'.
    static let salt: UInt32 = 0x0439_5A4E

    private(set) var drawn = Who.body
    /// Set by a measure to hold one draw whatever the look.
    var pinned: Who?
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
        if changes != self.changes { drawn = Self.draw(&random) }
        self.changes = changes
        if let pinned { drawn = pinned }
    }

    /// A draw from `random`.
    static func draw(_ random: inout SeededRandom) -> Who {
        var pick = random.next() * weights.reduce(0) { $0 + $1.1 }
        for (who, weight) in weights {
            if pick < weight { return who }
            pick -= weight
        }
        return weights[weights.count - 1].0
    }

    /// Who the snare takes now: the draw while swimmers are out and they feel the body
    /// (`Swimmers.Frame.feel`), else the body.
    func who(_ swimmers: Swimmers.Frame) -> Who {
        swimmers.share > 0 && swimmers.feel > 0 ? drawn : .body
    }
}
