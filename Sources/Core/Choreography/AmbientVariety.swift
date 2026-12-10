import Foundation

/// How one calm track differs from the next (ADR 0257): its push and pull balance, its spread,
/// its pace and how loose its formations are, each drawn from the track's seed so calm pieces
/// don't share one look, and eased over a change of track. Ambient Variety scales how far each
/// moves from the neutral value; at 0 they are all neutral. Values in, values out.
package struct AmbientVariety {
    package struct Values: Equatable {
        /// What the haze's steer and the sphere's widening are multiplied by.
        package var push: Float = 1
        /// What the formations' pull and the banks are multiplied by.
        package var pull: Float = 1
        /// Added to the spread of a calm track.
        package var spread: Float = 0
        /// What a calm track's pace is multiplied by.
        package var pace: Float = 1
        /// How loose its formations are, 0 tight to 1 loose; 0.5 weighs them as before.
        var looseness: Float = 0.5

        /// These values `share` of the way to `other`'s.
        package func mixed(with other: Values, _ share: Float) -> Values {
            func mix(_ a: Float, _ b: Float) -> Float { a + (b - a) * share }
            return Values(
                push: mix(push, other.push), pull: mix(pull, other.pull),
                spread: mix(spread, other.spread), pace: mix(pace, other.pace),
                looseness: mix(looseness, other.looseness))
        }
    }

    /// The octaves push, pull and pace swing either way, and the spread's range.
    static let pushOctaves: Float = 0.6
    static let pullOctaves: Float = 0.6
    static let paceOctaves: Float = 0.6
    static let spreadRange: ClosedRange<Float> = -0.1...0.3
    /// The formations a loose track leans to, and the tight ones it leans from.
    package static let loose: Set<Formation> = [.ribbons, .field, .sheets, .shells]
    package static let seconds: Float = 20

    private var target = Values()
    package private(set) var shown = Values()

    package init(seed: UInt32) {
        target = Self.draw(seed)
        shown = target
    }

    /// The values the track's seed gives, at full variety.
    package static func draw(_ seed: UInt32) -> Values {
        var random = SeededRandom(seed: seed ^ 0x0257_AB1E)
        func octaves(_ reach: Float) -> Float { exp2(reach * (2 * random.next() - 1)) }
        return Values(
            push: octaves(pushOctaves), pull: octaves(pullOctaves),
            spread: spreadRange.lowerBound
                + (spreadRange.upperBound - spreadRange.lowerBound) * random.next(),
            pace: octaves(paceOctaves), looseness: random.next())
    }

    mutating func reseed(_ seed: UInt32) { target = Self.draw(seed) }

    /// Eases toward the track's values scaled by `amount`, Ambient Variety.
    package mutating func step(dt: Float, amount: Float) {
        let aim = Values().mixed(with: target, amount)
        shown = shown.mixed(with: aim, SongCues.share(dt, Self.seconds))
    }

    /// What a calm track's weight for `formation` is multiplied by, 1 for music that isn't calm.
    package func weight(_ formation: Formation, calm: Float) -> Float {
        let gate = TrackCharacter.smooth(calm, Ambience.calmRange)
        let multiple =
            Self.loose.contains(formation)
            ? 0.4 + 1.2 * shown.looseness : 1.6 - 1.2 * shown.looseness
        return 1 + gate * (multiple - 1)
    }
}
