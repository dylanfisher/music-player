import simd

/// The fountain's jets as a family (ADR 0283): each showing draws its own forces from the
/// track's seed, so one showing is an extreme long thin jet and another a weak, wide or lopsided
/// one, and the same track gives the same jets. The music moves the power within a showing in
/// the shader (`FlockFountainShaders`), from the drive and the level. Each showing also draws
/// a body (ADR 0290) on a stream of its own, so the jets' draws keep their order.
struct FountainJets {
    /// A showing's forces, each 0 to 1 but the power and the balance.
    struct Draw: Equatable {
        /// What the music's power is multiplied by: the launch speed, and so the length.
        var power: Float
        /// How narrow the jets are near the core and how slowly they widen.
        var collimation: Float
        /// The lobes' size and churn.
        var lobe: Float
        /// The disc's size and the speed it spirals in.
        var disc: Float
        /// The weaker side's share of the stronger's power, 0.25 to 1; negative where the
        /// side down the axis is the weaker.
        var balance: Float

        /// What the shader reads: the power, collimation, lobe and disc.
        var shape: SIMD4<Float> { SIMD4(power, collimation, lobe, disc) }

        /// The middle of every range, both sides alike: the jets before any draw.
        static let middle = Draw(
            power: 0.85, collimation: 0.5, lobe: 0.5, disc: 0.5, balance: 1)
    }

    /// The power's range, and the weaker side's least share. A third of the showings have
    /// their two sides alike (`balance` 1).
    static let powers: ClosedRange<Float> = 0.3...1.4
    static let weakest: Float = 0.25

    /// A showing's body (ADR 0290): how the jets entrain the flock and how their column
    /// swells, churns, kinks and bends, and their lobes billow. Each wanders while it shows.
    struct Body: Equatable {
        /// How far round the jets the flock is drawn into their flow, 0 to 1: at 1 a
        /// recirculating cell the size of the form on each side.
        var entrain: Float
        /// What the channel's width is multiplied by, 0.6 to 2.5.
        var girth: Float
        /// The turbulence at the column's edge and its swelling along its length, 0 to 1.
        var churn: Float
        /// The corkscrew's size, 0 to 1, and its waves a shape radius along the axis.
        var kink: Float
        var waves: Float
        /// The axis's bend at a jet's head in shape radii, -0.4 to 0.4, and its way across
        /// the axis in radians.
        var bend: Float
        var bendWay: Float
        /// How much the lobes grow and spread, 0 to 1.
        var billow: Float

        /// None of it: the jets of ADR 0283.
        static let none = Body(
            entrain: 0, girth: 1, churn: 0, kink: 0, waves: 6, bend: 0, bendWay: 0, billow: 0)
    }

    /// The body's ranges. The bend's way turns at up to `bendTurn` radians a second, either way.
    static let entrains: ClosedRange<Float> = 0.35...1
    static let girths: ClosedRange<Float> = 0.6...2.5
    static let kinkWaves: ClosedRange<Float> = 4...9
    static let bends: ClosedRange<Float> = -0.4...0.4
    static let bendTurn: Float = 0.05
    /// The body's wander: each value moves a share of its range each way over 12 to 40 s.
    static let wanderDepth: Float = 0.25
    static let wanderSeconds: ClosedRange<Float> = 12...40

    private var random = SeededRandom(seed: 1)
    private var bodyRandom = SeededRandom(seed: 1)
    private(set) var drawn = Draw.middle
    private var bodyDrawn = Body.none
    /// The wander of the entrainment, girth, churn, kink, bend and billow: depth, period and
    /// phase each; the bend's way's turn; and the seconds the showing has run.
    private var wander = [SIMD3<Float>](repeating: .zero, count: 6)
    private var bendTurning: Float = 0
    private var seconds: Float = 0

    init(seed: UInt32 = 1) {
        reseed(seed)
    }

    /// A new track: the stream its showings draw from, of its own so other draws keep their
    /// order. What shows keeps its draw.
    mutating func reseed(_ seed: UInt32) {
        random = SeededRandom(seed: seed ^ 0x0283_1E75)
        bodyRandom = SeededRandom(seed: seed ^ 0x0290_B0D7)
    }

    /// A new showing of the fountain.
    mutating func draw() {
        let power =
            Self.powers.lowerBound
            + (Self.powers.upperBound - Self.powers.lowerBound) * random.next()
        let collimation = random.next()
        let lobe = random.next()
        let disc = random.next()
        let alike = min(Self.weakest + 1.1 * random.next(), 1)
        let side: Float = random.next() < 0.5 ? -1 : 1
        drawn = Draw(
            power: power, collimation: collimation, lobe: lobe, disc: disc,
            balance: side * alike)
        drawBody()
    }

    private mutating func drawBody() {
        func within(_ range: ClosedRange<Float>) -> Float {
            range.lowerBound + (range.upperBound - range.lowerBound) * bodyRandom.next()
        }
        bodyDrawn = Body(
            entrain: within(Self.entrains), girth: within(Self.girths),
            churn: bodyRandom.next(), kink: bodyRandom.next(), waves: within(Self.kinkWaves),
            bend: within(Self.bends), bendWay: 2 * .pi * bodyRandom.next(),
            billow: bodyRandom.next())
        for index in wander.indices {
            wander[index] = SIMD3(
                Self.wanderDepth * bodyRandom.next(), within(Self.wanderSeconds),
                2 * .pi * bodyRandom.next())
        }
        bendTurning = Self.bendTurn * (2 * bodyRandom.next() - 1)
        seconds = 0
    }

    /// Steps the showing's clock, which the body's wander follows.
    mutating func advance(dt: Float) {
        seconds += dt
    }

    /// The showing's body now: its draw, wandered within each range, the bend's way turned.
    var body: Body {
        func wandered(_ index: Int, _ value: Float, _ range: ClosedRange<Float>) -> Float {
            let w = wander[index]
            let span = range.upperBound - range.lowerBound
            let moved = value + w.x * span * sin(2 * .pi * seconds / w.y + w.z)
            return min(max(moved, range.lowerBound), range.upperBound)
        }
        // A body never drawn keeps `none`: its wander's periods are 0.
        guard wander[0].y > 0 else { return bodyDrawn }
        var body = bodyDrawn
        body.entrain = wandered(0, body.entrain, Self.entrains)
        body.girth = wandered(1, body.girth, Self.girths)
        body.churn = wandered(2, body.churn, 0...1)
        body.kink = wandered(3, body.kink, 0...1)
        body.bend = wandered(4, body.bend, Self.bends)
        body.billow = wandered(5, body.billow, 0...1)
        body.bendWay = (body.bendWay + bendTurning * seconds)
            .truncatingRemainder(dividingBy: 2 * .pi)
        return body
    }
}
