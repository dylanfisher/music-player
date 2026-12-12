import simd

/// The fountain's jets as a family (ADR 0283): each showing draws its own forces from the
/// track's seed, so one showing is an extreme long thin jet and another a weak, wide or lopsided
/// one, and the same track gives the same jets. The music moves the power within a showing in
/// the shader (`FlockFountainShaders`), from the drive and the level.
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

    private var random = SeededRandom(seed: 1)
    private(set) var drawn = Draw.middle

    init(seed: UInt32 = 1) {
        reseed(seed)
    }

    /// A new track: the stream its showings draw from, of its own so other draws keep their
    /// order. What shows keeps its draw.
    mutating func reseed(_ seed: UInt32) {
        random = SeededRandom(seed: seed ^ 0x0283_1E75)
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
    }
}
