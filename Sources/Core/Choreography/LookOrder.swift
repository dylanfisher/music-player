import Foundation

/// An ordered flock outside a build (plan entry 4q, leaning 6, ADR 0502's amendment). At Lover's
/// Acid 3:05, which the owner praised in round 9, the flock held a build's order round hard
/// columns: low noise, high alignment. So about one hard look in seven, drawn per change of look
/// from a stream of the track's seed, holds that order while it shows, without a build. It
/// eases in and out over two bars, and a breakdown, a build and calm music keep their own
/// physics (`SwarmPhysics.step`). Values in, values out.
struct LookOrder {
    /// The chance a hard look holds the order.
    static let chance: Float = 0.15
    /// The bars it eases in and out over.
    static let easeBars: Float = 2
    /// The stream's salt, apart from the director's own.
    static let salt: UInt32 = 0x0502_0DE4

    /// How far the order is held now, 0 to 1.
    private(set) var share: Float = 0
    /// Whether the last change of look drew it.
    private(set) var drawn = false
    private var changes: Int?
    private var random = SeededRandom(seed: 1)
    private var seed: UInt32?

    /// Follows the director for `dt` at a beat `beat` long: a new count of `changes` of look
    /// draws again, one number whether or not the look `leans` toward it, so each look's draw
    /// is its own.
    mutating func step(changes: Int, seed: UInt32, leans: Bool, beat: Float, dt: Float) {
        if seed != self.seed {
            self.seed = seed
            random = SeededRandom(seed: seed ^ Self.salt)
        }
        if changes != self.changes {
            self.changes = changes
            drawn = random.next() < Self.chance
        }
        let aim: Float = drawn && leans ? 1 : 0
        share +=
            (aim - share) * SongCues.share(dt, Self.easeBars * Float(Director.barBeats) * beat)
        if aim == 0, share < 0.002 { share = 0 }
    }
}

extension SwarmPhysics.Frame {
    /// This frame `share` of the way to the build's order: its noise, its alignment, its dense
    /// cells, which push an ordered stream apart, and Local Order `localOrder`. 0 is this frame,
    /// bit for bit.
    func ordered(_ share: Float, localOrder: Float) -> Self {
        guard share > 0 else { return self }
        let build = SwarmPhysics.Mood.build.target
        var frame = self
        frame.noise += (build.noise - noise) * share
        frame.alignment += (build.alignment - alignment) * share
        frame.cells += (build.cells - cells) * share
        frame.localOrder += (localOrder - self.localOrder) * share
        return frame
    }
}
