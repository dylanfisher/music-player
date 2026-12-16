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
    /// How firmly the lattice and the columns keep their lines, 0 to 1 (ADR 0291): 0 the loose
    /// haze they had, 1 crisp lines. The panel's formation has 0.
    package var structure: Float = 0
    /// How fast motion across a line of the lattice or a column dies away by the structure,
    /// per second.
    var drag: Float = 3
    /// How far the lattice's lines bend off straight (ADR 0388), in spacings: a slow wave a few
    /// spacings long, other on each line, larger than the unevenness's. The panel's formation
    /// has 0.
    var bend: Float = 0
    /// How fast that bend drifts, in radians a second of its slowest wave.
    var drift: Float = 0

    package init() {}

    static let splits: ClosedRange<Float> = 0.15...0.52
    /// Today's value is even (0), which no range can be centred on: from a break just seen to
    /// a full one.
    static let unevens: ClosedRange<Float> = 0.3...1
    static let stiffnesses: ClosedRange<Float> = 0.6...1.4
    static let circulations: ClosedRange<Float> = 0.05...0.25
    static let spins: ClosedRange<Float> = -0.12...0.12
    static let drags: ClosedRange<Float> = 2...4
    /// A showing's bend of the lattice's lines and its drift (ADR 0388), chosen by stills of
    /// hard music: under 0.3 the lines still read as a ruled grid; past 0.5 neighbouring lines
    /// run together.
    static let bends: ClosedRange<Float> = 0.3...0.5
    static let drifts: ClosedRange<Float> = 0.2...0.4
    /// A showing's structure: from 0.6, the least at which 02's lattice and columns show lines
    /// at 12 s and not streaks, to crisp lines.
    static let structures: ClosedRange<Float> = 0.6...1
    /// The structure's and the drag's own stream, apart from the other measures', so drawing
    /// them moves none of theirs.
    static let structureSeed: UInt32 = 0x0291_5C1D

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
        var own = SeededRandom(seed: UInt32(measures.seed * 16_777_216) ^ Self.structureSeed)
        // Even across its range: every showing has lines, and loose ones come round as often
        // as crisp ones.
        measures.structure =
            structures.lowerBound + own.next() * (structures.upperBound - structures.lowerBound)
        measures.drag = drags.lowerBound + own.next() * (drags.upperBound - drags.lowerBound)
        // Drawn last from the structure's stream, so the structure and the drag stay as they
        // were drawn.
        measures.bend = bends.lowerBound + own.next() * (bends.upperBound - bends.lowerBound)
        measures.drift = drifts.lowerBound + own.next() * (drifts.upperBound - drifts.lowerBound)
        return measures
    }

    /// The measures as the music moves them, eased, and how far the spin has turned the
    /// formations. The renderer keeps one and steps it every frame.
    package struct Eased {
        /// The music's level, eased over `Self.seconds`.
        package private(set) var level: Float = 0
        /// The formations' turn about their axis, in radians.
        package private(set) var turned: Float = 0
        /// A structure every showing takes in place of its draw, for stills of one.
        var heldStructure: Float?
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

        /// The showing's structure under the panel's `lever`, `hardGive` of it given back as
        /// the track's shown `hardness` crosses the director's hard cuts.
        package func structure(
            _ measures: FormationMeasures, lever: Float, hardness: Float
        ) -> Float {
            let hard = TrackCharacter.smooth(hardness, LookDirector.hardCuts)
            return (heldStructure ?? measures.structure) * lever * (1 - Self.hardGive * hard)
        }
        /// The share of a showing's structure hard music gives back: whole, its lattice read
        /// as a drawn grid and its flock fell out of order.
        static let hardGive: Float = 0.5

        /// For the shader (ADR 0291): x how firm the lattice and the columns are, `firm`; y and
        /// z the drag across the lattice's lines and across the columns, per second, by it, the
        /// music's level and each one's weight in the look; w the share of the flock's pull
        /// toward and away from its density given up, all of it from a third of the full
        /// firmness, by their share of the look. All 0 at no firmness.
        package func firmness(
            _ measures: FormationMeasures, firm: Float, lattice: Float, columns: Float
        ) -> SIMD4<Float> {
            let drag = measures.drag * (0.7 + 0.6 * level) * firm
            let alone = min(Self.firmAlone * firm, 1) * min(lattice + columns, 1)
            return SIMD4(firm, drag * lattice, drag * columns, alone)
        }

        /// For the shader (ADR 0388): x how far the lattice's lines bend, in spacings, the
        /// showing's bend under the panel's `lever`, and y how fast the bend drifts. All 0 at
        /// the lever's 0 or for the panel's formation, which leaves the lines as they were.
        package func bend(_ measures: FormationMeasures, lever: Float) -> SIMD4<Float> {
            let bend = measures.bend * lever
            return bend > 0 ? SIMD4(bend, measures.drift, 0, 0) : .zero
        }

        /// How many times the firmness the share of the flock's density pull given up is: even
        /// a third of it left gathered a firm line into beads.
        static let firmAlone: Float = 3
    }
}
