import simd

/// The tunnel and the mirror on music that isn't calm (ADR 0531), as far as
/// Hard Views lets them.
///
/// The tunnel's flock drew a few pieces of its walls and the camera stood across them, so it
/// never read as a tunnel. Its walls hold more of the flock, more evenly, and stream less, and in
/// most showings the camera stands in the tube's mouth and looks down it, a little off its axis.
///
/// The mirror, larger than the frame, is seen whole for about half of each `period`: a slow visit
/// on a clock of the showing's own, which the camera's rest (`CameraCuts.still`) takes over 8 s.
package struct HardFormView {
    /// The calm over which both give way to calm music's own treatment and its journey.
    static let calmRange: ClosedRange<Float> = 0.3...0.5
    /// How long the walls and the view take to come in and go.
    static let seconds: Float = 4

    /// How far a hard tunnel's and mirror's streams narrow (`ShapeOrganic.narrowed`).
    static let wallNarrowing: Float = 0.9
    static let mirrorNarrowing: Float = 0.7
    /// Where the walls' values lean, by `evening` of the way: covered whole, pulled alike all
    /// round and along, and as thick everywhere.
    static let even: [ShapeOrganic.Knob: Float] = [
        .coverage: 0.85, .pullContrast: 0.1, .looseness: 0.05, .thickness: 0.1,
    ]
    static let evening: Float = 0.9
    /// What the stream along the walls is multiplied by: whole, it runs the flock into heaps
    /// where its two ways meet.
    static let stream: Float = 0.3

    /// Where the camera stands, in the form's radii from its center: the walls reach 1.3, and
    /// nearer the center most of them are behind it. And how far off their axis, in radians.
    static let radii: ClosedRange<Float> = 1.25...1.5
    static let angles: ClosedRange<Float> = 0.22...0.42
    /// The share of the cuts' change of distance the view leaves out: a cut slides the camera
    /// along the tube, and whole it would take it past most of the walls.
    static let steadied: Float = 0.7
    /// The tube's axis at its middle, across it in the form's radii for each unit of the
    /// showing's bend (`organicTunnelAxis`, whose second wave starts at 1.9 radians).
    static let middle = SIMD3<Float>(0, 0, 0.7 * 0.9463)

    /// How long the mirror's visits take to come round.
    static let periods: ClosedRange<Float> = 42...60

    /// The tunnel's view and stream as the frame shows them.
    package struct Shown: Equatable, CustomStringConvertible {
        /// How far the camera stands in the tube's mouth, 0 to 1, which end of the axis it looks
        /// from, 1 or -1, and how far off it, in radians.
        package var mouth: Float = 0
        var end: Float = 1
        var angle: Float = 0
        /// What the form's own stream is multiplied by.
        package var stream: Float = 1

        package static let none = Shown()

        package var description: String {
            self == .none ? "no hard view" : "mouth \(mouth) \(end) \(angle) stream \(stream)"
        }
    }

    private var random: SeededRandom
    /// How far the lever and the music ask for these views now, 0 to 1.
    private var hard: Float = 0
    private var drawn = (radii: Float(1.4), angle: Float(0.3), end: Float(1), period: Float(48))
    /// Whether the showing's view of the tunnel is from its mouth; else from outside.
    private var entered = true
    /// How far the walls hold as a hard tunnel's, and how far the camera stands in their mouth,
    /// 0 to 1, eased.
    private(set) var walls: Float = 0
    private(set) var share: Float = 0
    /// Where the view stands and which end of the axis it looks from, eased with a new showing.
    private(set) var stand: Float = 1.4
    private(set) var angle: Float = 0.3
    /// A new showing's end waits until the camera has left the last one's mouth: taken at once it
    /// would swing the camera right round.
    private(set) var end: Float = 1
    /// How far the mirror is to be seen whole now, 0 to 1.
    private(set) var whole: Float = 0

    init(seed: UInt32) {
        random = SeededRandom(seed: seed ^ 0x0531_B03E)
    }

    /// A new track: the stream its showings draw from. What shows keeps its draw.
    mutating func reseed(_ seed: UInt32) {
        random = SeededRandom(seed: seed ^ 0x0531_B03E)
    }

    /// A new showing in `view`.
    mutating func draw(_ view: ShapeOrganic.View) {
        func within(_ range: ClosedRange<Float>) -> Float {
            range.lowerBound + random.next() * (range.upperBound - range.lowerBound)
        }
        drawn = (
            within(Self.radii), within(Self.angles), random.next() < 0.5 ? -1 : 1,
            within(Self.periods)
        )
        entered = view != .oblique
    }

    /// Steps the eases for `kind` at the lever's `share` on music `calm`, `seconds` into its
    /// showing.
    mutating func advance(
        dt: Float, kind: ShapeKind, share lever: Float, calm: Float, seconds: Float
    ) {
        hard = lever * (1 - TrackCharacter.smooth(calm, Self.calmRange))
        let ease = SongCues.share(dt, Self.seconds)
        let aim = kind == .walls ? hard : 0
        walls += (aim - walls) * ease
        share += ((entered ? aim : 0) - share) * ease
        if share < 0.05 { end = drawn.end }
        stand += (drawn.radii - stand) * ease
        angle += (drawn.angle - angle) * ease
        whole =
            kind == .mirror
            ? hard * TrackCharacter.smooth(cos(2 * .pi * seconds / drawn.period), -0.3...0.3) : 0
    }

    /// The view and the stream while the walls are `walls` of the picture and the treatment
    /// frames `framed` of it, both 0 to 1.
    func shown(walls: Float, framed: Float) -> Shown {
        guard self.walls > 0 else { return .none }
        return Shown(
            mouth: framed * share, end: end, angle: angle,
            stream: 1 + (Self.stream - 1) * walls * self.walls)
    }

    /// How far the stream of `kind` narrows for these views, 0 to 1.
    func narrowing(_ kind: ShapeKind) -> Float {
        switch kind {
        case .walls: Self.wallNarrowing * walls
        case .mirror: Self.mirrorNarrowing * hard
        default: 0
        }
    }

    /// `value` of `knob` leaned to the even walls' as far as they hold.
    func evened(_ value: Float, _ knob: ShapeOrganic.Knob) -> Float {
        guard walls > 0, let end = Self.even[knob] else { return value }
        return value + (end - value) * Self.evening * walls
    }
}
