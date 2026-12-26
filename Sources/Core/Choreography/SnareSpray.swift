import Foundation

/// How the snare's throw sprays on the look the director holds (ADR 0430): which way each
/// snare throws, how big the throw is and how wide it spreads. The owner, 2026-12-16: it
/// "usually sprays to one side, then to the opposite", and is "a pretty extreme effect" beside
/// the kick, so it "can spray bigger, and sometimes spray smaller", or "a little bit in all
/// directions". A new draw comes with each change of look and holds until the next, from a
/// stream of its own, so the director's other draws keep their order.
package struct SnareSpray {
    /// How successive snares' ways follow each other.
    enum Scheme: String, CaseIterable, Sendable {
        /// Along the camera's right, each snare the other way: the throw before ADR 0430.
        case sides
        /// Round the circle by `Draw.turn` each snare.
        case steps
        /// A slow turn of `Draw.turn` a snare, with `jitter` either way.
        case drift
        /// A little every way at once: the spread whole, the throw small.
        case around
    }

    /// One look's spray.
    package struct Draw: Equatable, Sendable {
        var scheme = Scheme.sides
        /// The turn in radians from one snare's way to the next, signed: under `.steps` the
        /// step, under `.drift` the mean of the drift; 0 otherwise.
        var turn: Float = 0
        /// The throw's size against the throw before ADR 0430, `sizes`; 1 is that size.
        var size: Float = 1
        /// 0 a spray along its way, 1 a little every way (`around`).
        package var spread: Float = 0

        /// The throw before ADR 0430, which the renderer draws bit for bit as it did.
        package static let sides = Draw()
    }

    /// Each scheme's share of the draws: none more than about a third of looks.
    static let weights: [(Scheme, Float)] = [
        (.sides, 0.3), (.steps, 0.3), (.drift, 0.2), (.around, 0.2),
    ]
    /// The steps round the circle, in degrees: 137.5, the golden angle, never comes back to a
    /// way it has thrown.
    static let stepDegrees: [Float] = [45, 60, 90, 137.5]
    /// The drift's mean turn a snare, in radians (about 9 to 34 degrees), and the most its
    /// jitter turns one snare either way (about 29 degrees).
    static let driftTurns: ClosedRange<Float> = 0.15...0.6
    static let jitter: Float = 0.5
    /// The throw's size against the old one: the old one, which the owner found extreme, is
    /// the top.
    static let sizes: ClosedRange<Float> = 0.4...1
    /// The spread of the schemes that throw one way: from a narrow spray to half of `around`.
    static let spreads: ClosedRange<Float> = 0...0.5
    /// The share of its size the throw loses at the whole spread.
    static let spreadShrink: Float = 0.5

    private(set) var draw = Draw.sides
    /// Set by a measure to hold one draw whatever the look.
    var pinned: Draw?
    private var random = SeededRandom(seed: 1)
    private var seed: UInt32?
    /// The director's count of changes of look when this last drew.
    private var changes = 0
    /// The last snare's way, in radians from the camera's right toward its up.
    private var angle: Float = 0
    /// The throws a loop's snares take again (ADR 0630), of the look on screen.
    private var loop = LoopHits<(way: SIMD2<Float>, sign: Float)>(answer: 2)

    /// Follows the director: a new `seed` starts the stream over from it; a new count of
    /// `changes` of look draws again.
    mutating func follow(seed: UInt32, changes: Int) {
        if seed != self.seed || changes != self.changes { loop.clear() }
        if seed != self.seed {
            self.seed = seed
            random = SeededRandom(seed: seed ^ 0x0430_5A4E)
        }
        if let pinned {
            draw = pinned
        } else if changes != self.changes {
            draw = Self.draw(&random)
            angle = 2 * .pi * random.next()
        }
        self.changes = changes
    }

    /// A draw from `random`.
    static func draw(_ random: inout SeededRandom) -> Draw {
        var pick = random.next() * weights.reduce(0) { $0 + $1.1 }
        var scheme = weights[weights.count - 1].0
        for (each, weight) in weights {
            if pick < weight {
                scheme = each
                break
            }
            pick -= weight
        }
        let sign: Float = random.next() < 0.5 ? -1 : 1
        let size = sizes.lowerBound + (sizes.upperBound - sizes.lowerBound) * random.next()
        let spread = spreads.lowerBound + (spreads.upperBound - spreads.lowerBound) * random.next()
        switch scheme {
        case .sides:
            return Draw(scheme: .sides, turn: 0, size: size, spread: spread)
        case .steps:
            let degrees = stepDegrees[min(Int(random.next() * 4), stepDegrees.count - 1)]
            return Draw(
                scheme: .steps, turn: sign * degrees * .pi / 180, size: size, spread: spread)
        case .drift:
            let turn =
                driftTurns.lowerBound + (driftTurns.upperBound - driftTurns.lowerBound)
                * random.next()
            return Draw(scheme: .drift, turn: sign * turn, size: size, spread: spread)
        case .around:
            return Draw(scheme: .around, turn: 0, size: size, spread: 1)
        }
    }

    /// The way of the snare heard now, `sense` 1 or -1 (`HeardSnare.step`), as x along the
    /// camera's right and y along its up, a unit; and the sign its size takes, which the
    /// renderer turns the way by: `sense` for `.sides` and `.around`, whose way is the
    /// camera's right, else 1. A snare at `hit` that repeats another is thrown as that one was.
    mutating func next(sense: Float, at hit: LoopHit? = nil) -> (way: SIMD2<Float>, sign: Float) {
        loop.take(step(sense: sense), at: hit)
    }

    private mutating func step(sense: Float) -> (way: SIMD2<Float>, sign: Float) {
        switch draw.scheme {
        case .sides, .around:
            return (SIMD2(1, 0), sense)
        case .steps:
            angle += draw.turn
        case .drift:
            angle += draw.turn + Self.jitter * (2 * random.next() - 1)
        }
        angle = angle.truncatingRemainder(dividingBy: 2 * .pi)
        return (SIMD2(cos(angle), sin(angle)), 1)
    }

    /// What the throw's size is multiplied by: the draw's size, less as it spreads.
    var scale: Float { draw.size * (1 - Self.spreadShrink * draw.spread) }
}
