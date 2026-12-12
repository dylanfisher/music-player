/// The older formations' measures for one showing (ADR 0282): the lattice's split between its
/// three axes, how uneven the sheets', lines' and rings' spacing and strength are, how hard
/// they pull, the rings' circulation and the turn of the formations about their axis. Each is
/// drawn from the track's seed when the formations' geometry is, over a range whose middle is
/// the value the formation had as a constant, and the music moves them within the showing
/// (`Eased`). What a formation is stays: sheets are parallel planes, a lattice lines on three
/// axes, rings concentric, columns parallel lines. Only the Form and Field lever's code reads
/// them.
package struct FormationMeasures: Equatable {
    /// The share of the lattice's particles on lines along its first axis; the other two
    /// split the rest evenly.
    package var split: Float = 1.0 / 3
    /// How far the elements' spacing and strength break from even, 0 even to 1.
    var uneven: Float = 0
    /// What the elements' pull is multiplied by: under 1 they are thicker and softer.
    var stiffness: Float = 1
    /// How hard the rings drive the flock round them, against the pull.
    var circulation: Float = 0.15
    /// How fast the formations turn about their axis, in radians a second, either way.
    package var spin: Float = 0
    /// The showing's own number, 0 to 1, which places its waves, its tilt and the side it is
    /// strongest on; 0 for a formation no showing drew, the panel's, which has none of them.
    package var seed: Float = 0

    package init() {}

    static let splits: ClosedRange<Float> = 0.15...0.52
    /// Today's value is even (0), which no range can be centred on: from a break just seen to
    /// a full one.
    static let unevens: ClosedRange<Float> = 0.3...1
    static let stiffnesses: ClosedRange<Float> = 0.6...1.4
    static let circulations: ClosedRange<Float> = 0.05...0.25
    static let spins: ClosedRange<Float> = -0.12...0.12

    /// A showing's measures, from `random`.
    package static func drawn(_ random: inout SeededRandom) -> FormationMeasures {
        func within(_ range: ClosedRange<Float>) -> Float {
            range.lowerBound + random.next() * (range.upperBound - range.lowerBound)
        }
        var measures = FormationMeasures()
        measures.split = within(splits)
        measures.uneven = within(unevens)
        measures.stiffness = within(stiffnesses)
        measures.circulation = within(circulations)
        measures.spin = within(spins)
        // Never 0, which is the panel's formation.
        measures.seed = within(0.001...1)
        return measures
    }

    /// The measures as the music moves them, eased, and how far the spin has turned the
    /// formations. The renderer keeps one and steps it every frame.
    package struct Eased {
        /// The music's level, eased over `Self.seconds`.
        package private(set) var level: Float = 0
        /// The formations' turn about their axis, in radians.
        package private(set) var turned: Float = 0
        static let seconds: Float = 2

        package init() {}

        /// Steps the level toward `level` and the turn by `measures`' spin, which the music
        /// speeds.
        package mutating func step(_ measures: FormationMeasures, level target: Float, dt: Float) {
            guard dt > 0 else { return }
            level += (target - level) * min(dt / Self.seconds, 1)
            turned = (turned + measures.spin * (1 + level) * dt)
                .truncatingRemainder(dividingBy: 2 * .pi)
        }

        /// For the shader: x the lattice's split, y the unevenness, z the stiffness and w the
        /// circulation, the last three moved by the music. At the level's 0 the stiffness and
        /// the circulation are as drawn and the unevenness three quarters of it, so a
        /// formation no showing drew is as it was.
        package func shown(_ measures: FormationMeasures) -> SIMD4<Float> {
            SIMD4(
                measures.split, measures.uneven * (0.75 + 0.5 * level),
                measures.stiffness * (1 + 0.3 * level), measures.circulation * (1 + level))
        }
    }
}
