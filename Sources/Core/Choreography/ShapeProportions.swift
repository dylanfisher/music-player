import simd

/// A showing's proportions (ADR 0302, 0304, 0332): the torus knot's core radius and tube, the
/// Möbius strip's ring and width, cymatics' wavenumbers and their third's, and the sub-flocks'
/// loop and balls (ADR 0333), the mirror's planes' lean and bow (ADR 0351), the tunnel's bend
/// and radius (ADR 0352), the columns' pillars' scatter and girth (ADR 0353), and the rings'
/// hoops' tilts and radii (ADR 0354), each a value on a range drawn from the track's seed as the showing comes in, not a constant. The music moves
/// them within the showing: the girth breathes with the bass and opens with the intensity on
/// hard music, a looser hold, and the ring wanders slowly. Every value eases, so nothing snaps.
/// The organic treatment owns one and puts what it shows in its frame
/// (`ShapeOrganic.Frame.form`), as offsets from the old constants, so all 0 is the old shape.
package struct ShapeProportions {
    /// A showing's values, each over the old constant.
    struct Draw: Equatable {
        /// The core's radius: the torus knot's torus, the strip's center circle; cymatics'
        /// wavenumbers; the sub-flocks' loop; the mirror's planes' lean; the tunnel's bend; the pillars' scatter; the hoops' tilts.
        var ring: Float
        /// The knot's tube about the core, the strip's half width; cymatics' third wavenumber,
        /// at half; each sub-flock's ball; the mirror's planes' bow; the tunnel's radius; the pillars' girth; the hoops' radii.
        var girth: Float

        /// The old proportions.
        static let rest = Draw(ring: 1, girth: 1)
    }

    /// The kinds that draw proportions.
    static let kinds: Set<ShapeKind> = [
        .torusKnot, .mobius, .cymatics, .subFlocks, .mirror, .walls, .pillars, .hoops,
    ]

    /// Cymatics' wavenumbers may fall further: fewer nodal surfaces, each larger in the frame.
    static func rings(_ kind: ShapeKind) -> ClosedRange<Float> {
        switch kind {
        case .cymatics: 0.7...1.2
        // The mirror's planes' lean from its axis (ADR 0351).
        case .mirror: 0.75...1.15
        // The tunnel's axis's bend (ADR 0352).
        case .walls: 0.4...1.6
        // The pillars' scatter and bend (ADR 0353).
        case .pillars: 0.4...1.6
        // The hoops' tilts (ADR 0354).
        case .hoops: 0.7...1.3
        default: 0.8...1.2
        }
    }
    /// The strip widens further than the tube: a narrow strip is too thin to shade near and far
    /// (ADR 0260's Möbius known issue).
    static func girths(_ kind: ShapeKind) -> ClosedRange<Float> {
        switch kind {
        case .mobius: 0.7...1.8
        case .subFlocks: 0.8...1.6
        // The mirror's planes' bow.
        case .mirror: 0.6...1.6
        // The tunnel's radius.
        case .walls: 0.8...1.4
        // The hoops' radii.
        case .hoops: 0.8...1.3
        default: 0.7...1.5
        }
    }
    /// The farthest the knot's tube or the strip's edge reaches from the axis, in the shape's
    /// radii, whatever the draw and the music: the tube and the width give way past it, so
    /// the figure the camera frames whole (`ShapeOrganic.View.wholeRadii`) never outgrows the
    /// frame or the flock's ball. The old proportions reach 0.72 and 0.75.
    package static let reach: Float = 0.85
    /// The most the bass's breath and the hard music's opening add to the girth, as shares.
    static let breath: Float = 0.3
    static let opening: Float = 0.35
    /// The ring's slow wander: its depth each way, as a share, and its period in seconds.
    static let wanderDepth: Float = 0.08
    static let wanderPeriods: ClosedRange<Float> = 12...40
    /// How long the values take to ease to their aims, and the bass's breath to its.
    static let easeSeconds: Float = 2.5
    static let breathSeconds: Float = 0.4

    private var random: SeededRandom
    /// A draw every showing takes in place of its own, the music and the wander left out.
    var pinned: Draw?
    private(set) var drawn = Draw.rest
    private(set) var shown = Draw.rest
    /// The ring's wander: its period in seconds and its phase; the showing's clock; the
    /// girth's breath and opening, eased.
    private var wander = SIMD2<Float>(20, 0)
    private var seconds: Float = 0
    private var breathing: Float = 0

    init(seed: UInt32 = 1) {
        random = SeededRandom(seed: seed ^ 0x0302_C0DE)
    }

    /// A new track: the stream its showings draw from, of its own so the treatment's other
    /// draws keep their order. What shows keeps its draw.
    mutating func reseed(_ seed: UInt32) {
        random = SeededRandom(seed: seed ^ 0x0302_C0DE)
    }

    /// A new showing of `kind`; another kind takes the old proportions back.
    mutating func draw(for kind: ShapeKind) {
        guard Self.kinds.contains(kind) else {
            drawn = .rest
            return
        }
        func within(_ range: ClosedRange<Float>) -> Float {
            range.lowerBound + random.next() * (range.upperBound - range.lowerBound)
        }
        drawn = Draw(ring: within(Self.rings(kind)), girth: within(Self.girths(kind)))
        wander = SIMD2(within(Self.wanderPeriods), within(0...(2 * .pi)))
        seconds = 0
    }

    /// Steps the values a frame: `intensity`, `calm` and `bass` 0 to 1.
    mutating func advance(dt: Float, intensity: Float, calm: Float, bass: Float) {
        guard dt > 0 else { return }
        seconds += dt
        let target = pinned ?? drawn
        var ring = target.ring
        if pinned == nil {
            ring *= 1 + Self.wanderDepth * sin(2 * .pi * seconds / wander.x + wander.y)
        }
        let share = SongCues.share(dt, Self.easeSeconds)
        shown.ring += (ring - shown.ring) * share
        shown.girth += (target.girth - shown.girth) * share
        let breath =
            pinned == nil ? Self.breath * bass + Self.opening * intensity * (1 - calm) : 0
        breathing += (breath - breathing) * SongCues.share(dt, Self.breathSeconds)
    }

    /// For the shader: x the ring and y the girth less 1, the girth with its breath; zw 0.
    var offsets: SIMD4<Float> {
        SIMD4(shown.ring - 1, shown.girth * (1 + breathing) - 1, 0, 0)
    }
}
