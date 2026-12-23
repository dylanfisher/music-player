import Foundation
import simd

/// The organic treatment of the formations (ADR 0276): a form is sensed, not drawn. A minority
/// of its particles sit tight on its filaments and the rest follow loosely, flowing along it
/// and shedding from it; the form covers part of itself at a time, its guide bent by slow
/// noise. Each showing draws its own parameters from the track's seed within wide ranges, so
/// two showings of a form differ, and the music, a slow wander and fresh draws during a long
/// hold move them within the showing, eased and paced as the director's drifted values are.
///
/// Its ranges follow the form's character: an object (a helix, a sphere) is never shown clean
/// and whole, so it has a floor of looseness and stands off the center; a field (sheets, rings,
/// a tunnel) may still be crisp, so its ranges reach the treatment's absence.
///
/// The shader reads `Frame`'s vectors; a prominence of 0 (`Frame.legacy`) leaves the forms as
/// they were before the treatment.
package struct ShapeOrganic {
    /// What a form is to the eye, which sets its ranges.
    enum Character: Equatable {
        /// A nameable thing in space, which reads as a drawing when shown whole and centered.
        case object
        /// Structure across the frame, which may stay crisp.
        case field
    }

    /// Where a showing puts the camera.
    enum View: CaseIterable {
        /// Outside, at the framing's oblique angle.
        case oblique
        /// Outside, the form at its largest and farthest off-center, crossing the frame.
        case crossing
        /// Down the form's axis, near its end, the form running away from the camera.
        case along
        /// Inside the form, among its strands, looking along its axis.
        case among
        /// Inside a field form, near its center, orbiting: a sphere's or a torus's surface
        /// round the camera, a galaxy's arms passing it.
        case inside

        /// What the camera's distance is multiplied by, and how far it turns to the form's
        /// axis, 0 to 1.
        var camera: (distance: Float, axis: Float) {
            switch self {
            case .oblique, .crossing: (1, 0)
            case .along: (0.7, 1)
            case .among: (0.42, 1)
            case .inside: (0.3, 0)
            }
        }

        /// The camera's distance from the flock's center in the field form's radii, which a
        /// field form's views follow in place of `camera`'s distance
        /// (`CameraFraming.formDistance`). Outside, the form still runs past the frame's top
        /// and bottom: none frames it whole on black.
        var radii: Float {
            switch self {
            case .oblique: 1.5
            case .crossing: 1.3
            case .along: 1.1
            case .among: 0.6
            case .inside: 0.35
            }
        }

        /// The camera's distance from a figure read whole (`ShapeKind.organicWhole`), in its
        /// radii, on any music: its loops, at most `ShapeProportions.reach` out and their
        /// flesh round them, fill about three quarters of the frame's height at the default
        /// field of view, so the whole knot or strip is in the frame, near enough that its near
        /// and far loops part in depth (ADR 0302).
        static let wholeRadii: Float = 1.9

        /// `radii` with the music `calm` of the way to calm, 0 to 1: inside and among the
        /// strands only as calm comes in. On music that isn't calm they stand at the view along
        /// the form, since from inside most of the form is behind and beside the camera and
        /// the frame is black. A `kind` that reaches past that view stands at the oblique
        /// view's instead (`standsPastAlong`).
        func radii(calm: Float, kind: ShapeKind = .none) -> Float {
            let outside = kind.standsPastAlong ? View.oblique.radii : View.along.radii
            switch self {
            case .among, .inside: return outside + (radii - outside) * calm
            case .oblique, .crossing, .along: return radii
            }
        }

        /// The chance of each view for a form of `character` and `kind`: an object is shown
        /// from inside, among its strands or crossing the frame more often than whole; a
        /// field, from inside or as it was. A terrain is never seen down its axis, where it is
        /// a flat map, and a jet is now and then seen end-on, its disc swirling round the core
        /// (ADR 0287). A figure read whole, the torus knot or the Möbius strip, is seen from
        /// outside at `wholeRadii` (ADR 0302).
        static func odds(_ character: Character, kind: ShapeKind) -> [(View, Float)] {
            switch kind {
            case _ where kind.organicWhole: [(.oblique, 1)]
            case .waveTerrain, .landscape: [(.oblique, 0.2), (.crossing, 0.35), (.inside, 0.45)]
            case .fountain: [(.oblique, 0.25), (.crossing, 0.3), (.along, 0.15), (.inside, 0.3)]
            // Never down its axis, where its walls are rings round a hole (ADR 0352).
            case .walls: [(.oblique, 0.3), (.crossing, 0.35), (.inside, 0.35)]
            default:
                character == .object
                    ? [
                        (.oblique, 0.1), (.crossing, 0.2), (.along, 0.15), (.among, 0.3),
                        (.inside, 0.25),
                    ]
                    : [(.oblique, 0.6), (.among, 0.4)]
            }
        }
    }

    /// How far in a camera at `distance` times its own stands, 0 outside to 1 among the
    /// strands.
    static func inward(_ distance: Float) -> Float {
        min(max((1 - distance) / (1 - View.among.camera.distance), 0), 1)
    }

    /// How far in a camera `radii` of a field form's radii from the flock's center stands: 0
    /// from `outsideRadii` out, 1 among the strands and nearer.
    static func inward(radii: Float) -> Float {
        min(max((outsideRadii - radii) / (outsideRadii - View.among.radii), 0), 1)
    }
    static let outsideRadii: Float = 1.7

    /// How far a figure read whole stands off the center, as a share of the drawn off-center:
    /// enough that it isn't pinned to the frame's middle, little enough that the camera at
    /// `View.wholeRadii` keeps all of it in the frame (ADR 0302).
    static let wholeStand: Float = 0.3
    /// The cover of a figure read whole: an object's drawn and moved coverage, 0.45 to 0.85,
    /// carried onto 0.92 to 1, where the cover's waves dim stretches of the figure but leave
    /// none. A stretch the cover leaves is let go and dark, which suits a helix seen in part;
    /// a knot or a strip with stretches gone is no longer the figure, and its loose particles
    /// spread as fur where its loops were (ADR 0302).
    static func wholeCover(_ coverage: Float) -> Float {
        let object = range(.coverage, .object)
        let share = (coverage - object.lowerBound) / (object.upperBound - object.lowerBound)
        return wholeCovers.lowerBound
            + min(max(share, 0), 1) * (wholeCovers.upperBound - wholeCovers.lowerBound)
    }
    static let wholeCovers: ClosedRange<Float> = 0.92...1
    /// What a figure read whole's thickness is multiplied by: at the object's 0.8 a stretch
    /// billows to four times the mean and thins to a quarter, and a billowed loop spreads to a
    /// dim haze the figure is lost in; at half, under twice (ADR 0302).
    static let wholeThickness: Float = 0.5

    /// A figure read whole's size, in shape radii: with `ShapeProportions.reach` and its
    /// stand, its flesh stays inside the flock's ball.
    static let wholeSize: Float = 1.5

    /// The calm over which a knot's, a strip's or the tunnel's stream narrows (ADR 0513), and how
    /// far each value then goes toward its narrow end. Calm music holds little of the flock on
    /// the form, its prominence and its pull both low, and leaves the rest as wide flesh the
    /// crossing or the twist is lost in. Short of the ranges' ends and of the whole way, so
    /// showings still differ and loose particles stay round the stream.
    static let narrowCalm: ClosedRange<Float> = 0.1...0.35
    static let narrowing: Float = 0.8
    static let narrow: [Knob: Float] = [
        .prominence: 0.9, .tightShare: 0.37, .looseness: 0.06, .tendril: 0.12, .thickness: 0.1,
    ]
    /// How long the narrowing takes to come in and go, and how firm it makes the pull a calm
    /// haze's push takes most of (`Ambience.Frame.formationPull(firm:)`).
    static let narrowSeconds: Float = 4
    static let narrowFirm: Float = 0.25

    /// `value` of `knob` moved toward its narrow end as far as the stream is `narrowed`.
    func narrowed(_ value: Float, _ knob: Knob) -> Float {
        guard narrowed > 0, let end = Self.narrow[knob] else { return value }
        let leaned = value + (end - value) * Self.narrowing * narrowed
        // A draw already past its narrow end keeps its place.
        return knob == .prominence || knob == .tightShare ? max(value, leaned) : min(value, leaned)
    }

    /// The cover's travel, in radians, at which the stream along the strip runs one way all round
    /// it: its way is the sign of a wave the travel rolls (`organicField`'s `way`), all of one
    /// sign over the band from 0.15 to 1.3. At most other travels it runs both ways, and the
    /// flock piles up in seconds where the two meet and leaves the rest of the band empty.
    static let roundTravel: Float = 0.72
    /// How far the travel rocks about it while a calm strip is held there, which keeps the band's
    /// thickness and cover moving; how long it takes to come to it; and the most it moves, in
    /// radians a second, the drawn travel's own top.
    static let roundRock: Float = 0.15
    static let roundSeconds: Float = 4
    static let roundFastest: Float = 0.2

    /// How fast the travel moves to `roundTravel` and rocks there, in radians a second.
    private var roundPace: Float {
        // The warp's travel is wrapped at 2π, so a whole multiple of it rocks with no jump.
        let gap =
            (Self.roundTravel - Float(travel)).remainder(dividingBy: 2 * .pi)
            + Self.roundRock * sin(6 * Float(warp))
        return min(max(gap / Self.roundSeconds, -Self.roundFastest), Self.roundFastest)
    }

    /// How much farther out the camera stands from the mirror on a hard track's quiet stretch,
    /// in its radii (ADR 0513): its planes, 1.1 across, run past the frame from the oblique view.
    static let restRadii: Float = 0.45

    /// How long the calm share the camera's journey follows takes to ease to the music's.
    static let calmSeconds: Float = 8
    /// How fast the calm camera turns about the form's axis with its flow, in radians a
    /// second: the least, and what each unit of the flow's speed adds. Slower than a
    /// particle's flow, so the form still passes the camera.
    static let leastTurn: Float = 0.03
    static let turnPerFlow: Float = 1
    /// How long the turn takes to ease to a new rate.
    static let turnSeconds: Float = 4

    /// How long the camera takes to ease to a new showing's view.
    static let viewSeconds: Float = 2

    /// The treatment's parameters, each with a range a showing draws from.
    enum Knob: Int, CaseIterable {
        /// How present the form is: from a few percent of the particles leaning toward it to
        /// all of its own held and much of the free flock gathered.
        case prominence
        /// The share of the form's particles that sit tight on its filaments.
        case tightShare
        /// How far the loose particles spread from the form, in shape radii, at the loosest.
        case looseness
        /// How far the tendrils the loose particles hang along reach, in shape radii.
        case tendril
        /// How fast the particles flow along the form, in its lengths a second.
        case flow
        /// How far a kick throws the loose particles off the form, as a multiple of their
        /// reach.
        case shed
        /// How far the slow noise bends the form's guide, in shape radii, and its waves a
        /// shape radius.
        case warpDepth, warpScale
        /// The share of the form covered at a time, where along its axis the cover leans, -1
        /// to 1, and how fast the cover travels, in radians a second.
        case coverage, lean, travel
        /// How much the form's thickness varies along it, 0 to 1.
        case thickness
        /// How much the pull varies over the form, 0 to 1: some parts hold, others let go.
        case pullContrast
        /// How much the bass strengthens the pull on the form's low half.
        case bassPull
        /// Where the focus plane sits from the shape's center toward the camera, in shape
        /// radii, and how much the light falls away from it.
        case focus, dimming
        /// What the shape's radius is multiplied by: an object large enough to cross the
        /// frame, the camera where it was, so the form fills the frame and not the grain.
        case size
        /// How far an object stands off the flock's center, in shape radii, so the camera,
        /// which looks at the center, shows it off-center and partly out of the frame.
        case offCenter
        /// How many strands a helix has, continuous: past a whole number the next strand
        /// peels out of the first and drifts away with the fraction; going back, it merges in
        /// again.
        case strands
        /// A coil's radius in shape radii and its turns along its length, signed by the hand:
        /// through 0 the strands run straight and the coil turns the other way. The helix
        /// reads these four and the clumping as the coil family (ADR 0335).
        case coilRadius, coilTurns
        /// The loop each strand winds round itself, its radius in shape radii and its loops
        /// along the length: a coil of coils.
        case loopRadius, loops
        /// How strongly the particles gather into beads traveling along each strand, 0 to 1.
        case clumping
    }

    /// The range of `knob` a showing of a form of `character` draws from and the music and the
    /// wander keep it in.
    static func range(_ knob: Knob, _ character: Character) -> ClosedRange<Float> {
        let object = character == .object
        switch knob {
        case .prominence: return 0.05...1
        case .tightShare: return 0.1...0.4
        case .looseness: return object ? 0.05...0.15 : 0...0.12
        case .tendril: return object ? 0.1...0.35 : 0...0.3
        case .flow: return 0.01...0.12
        case .shed: return 0...1
        case .warpDepth: return object ? 0.02...0.25 : 0...0.2
        case .warpScale: return 0.5...1.2
        case .coverage: return object ? 0.45...0.85 : 0.6...1
        case .lean: return -1...1
        case .travel: return 0.03...0.2
        case .thickness: return 0...0.8
        case .pullContrast: return object ? 0.1...0.9 : 0...0.8
        case .bassPull: return 0...0.8
        case .focus: return -0.5...0.4
        case .dimming: return 0...0.8
        // Only a field form reads these, whatever the look's character, and one fading out
        // under a look of another character keeps its own.
        case .size: return 1.15...1.6
        case .offCenter: return 0.25...0.5
        case .strands: return 1...Self.mostStrands
        case .coilRadius: return 0.12...0.45
        case .coilTurns: return -3...3
        case .loopRadius: return 0...0.14
        case .loops: return 3...14
        case .clumping: return 0...1
        }
    }

    /// The most strands a helix has: more stop reading as separate strands with black
    /// between them.
    static let mostStrands: Float = 6

    /// How long a value takes to ease to its aim, and the most it moves a second as a share of
    /// its range (`Director.Paced.eased`'s knee and pace).
    static let easeSeconds: Float = 1.5
    static let spansPerSecond: Float = 0.5
    /// The least prominence a field form shows on a hard track's quiet stretch, the hardness
    /// over which the hold comes in and the intensity over which it gives way (`hardHold`,
    /// ADR 0359). There the intensity barely lifts the prominence, and at the half it wanders
    /// down to, the flock keeps half its own steering, which on hard music is fast and
    /// turbulent: the form is a dim haze. A calm track's gentle steering holds a form at that
    /// prominence, so calm music keeps its own; and intense hard music lifts the prominence
    /// itself, where a hold would only pack the flock tighter.
    static let hardProminence: Float = 0.8
    static let hardHardness: ClosedRange<Float> = 0.3...0.45
    static let hardQuiet: ClosedRange<Float> = 0.2...0.6

    /// How far hard music holds a field form present at `hardness` and `intensity`: 0 below
    /// `hardHardness` or above `hardQuiet`, 1 on a hard track's quiet stretch.
    static func hardHold(hardness: Float, intensity: Float) -> Float {
        TrackCharacter.smooth(hardness, hardHardness)
            * (1 - TrackCharacter.smooth(intensity, hardQuiet))
    }

    /// How long the shedding a kick starts takes to fall to 1/e.
    static let shedSeconds: Float = 0.4
    /// How long a showing holds one draw before drawing its values again, at the least and the
    /// most, so a long hold travels through the ranges.
    static let redraw: ClosedRange<Float> = 45...90
    /// The wander's depth, as a share of a range each way: a field's wanders further, since a
    /// field look is often held for minutes.
    static func wanderDepth(_ character: Character) -> ClosedRange<Float> {
        character == .object ? 0.12...0.25 : 0.25...0.45
    }

    /// What the shader reads (`organicA` to `organicF`, ADR 0276).
    package struct Frame: Equatable {
        /// x prominence, y tight share, z looseness, w tendril reach.
        package var a = SIMD4<Float>.zero
        /// x pull contrast, y the bass's pull on the low half, z warp depth, w warp scale.
        package var b = SIMD4<Float>.zero
        /// x coverage, y its lean, z thickness, w shedding now.
        package var c = SIMD4<Float>.zero
        /// x the flow's speed along the form, signed, in shape radii a second over 4; y the
        /// cover's and z the warp's travel in radians, wrapped at 2π; w the field's share,
        /// which the renderer sets (`FlockOrganicMotion`).
        package var d = SIMD4<Float>.zero
        /// x the focus plane's offset toward the camera in shape radii, y the depth dimming, z how far in
        /// the camera has come, 0 outside to 1 among the strands; w a helix's strand count.
        package var e = SIMD4<Float>.zero
        /// xyz where the form stands from the flock's center, in shape radii; w the clumping
        /// of a coiled helix's beads (ADR 0335).
        package var f = SIMD4<Float>.zero
        /// A coil's windings: x the coil's radius in shape radii, y its turns along the
        /// length, signed by the hand; z each strand's loop radius, w its loops along the
        /// length: the helix's coil family (ADR 0335).
        package var g = SIMD4<Float>.zero
        /// A terrain's plate bent in 3D (ADR 0289, `TerrainBend.bend`): x the bend, y its way
        /// across the plate, z the saddle, w the twist; 0 is the flat plate.
        package var bend = SIMD4<Float>.zero
        /// The wave terrain's waves (`TerrainBend.waves`), the old fixed ones untreated.
        package var waves = TerrainBend.restWaves
        /// A showing's proportions (ADR 0302, `ShapeProportions.offsets`): x the ring and y
        /// the girth less 1; 0 is the old shape.
        package var form = SIMD4<Float>.zero
        /// What the shape's radius is multiplied by.
        package var size: Float = 1
        /// The size the camera's distance stands in, eased: a form read whole that gives way
        /// shrinks in a beat, and the camera follows its radius out over `viewSeconds`
        /// instead of closing in with it (ADR 0332).
        var formSize: Float = 1
        /// What the camera's distance is multiplied by, and how far its framing turns to look
        /// down the form's axis, 0 to 1 (`View`).
        package var distance: Float = 1
        var alongAxis: Float = 0
        /// Where a field form's view puts the camera, in the form's radii from the flock's
        /// center, and how much the camera's distance follows it, 0 to 1, in place of the
        /// look's and the camera floor's (`CameraFraming.formDistance`).
        var formRadii: Float = 1
        package var follow: Float = 0
        /// How fast the camera turns about the form's axis with its flow, in radians a
        /// second, signed (`CameraFraming.turned`).
        package var turn: Float = 0

        /// What the particles' light is multiplied by for a camera nearer a field form than
        /// the oblique view: the light is set for a camera that far, and nearer, each strand
        /// spreads over more pixels by the square of the distance. Capped, so the near haze
        /// doesn't turn white, and by how much the camera follows the form.
        package var nearLight: Float {
            let gain = min(pow(View.oblique.radii / max(formRadii, 1e-3), 2), Self.mostNearLight)
            return 1 + (max(gain, 1) - 1) * min(max(follow, 0), 1)
        }
        static let mostNearLight: Float = 2.5

        /// The field form's radius in world units in a flock of `sphereRadius`.
        func formRadius(sphereRadius: Float) -> Float {
            ShapeKind.radiusShare * sphereRadius * formSize
        }

        /// How far hard music holds a field form present, 0 to 1 (ADR 0359), which keeps its
        /// light as a spread flock's (`FlockRenderer.heldOccupancy`).
        package var hardHold: Float = 0

        /// The kinds whose treatment awaits the owner's stills this frame
        /// (`ShapeOrganic.awaitingStills`), which the renderer shows untreated.
        package var held: Set<ShapeKind> = []

        /// No treatment: the forms as before ADR 0276.
        package static let legacy = Frame()
    }

    /// What it hears in a frame.
    package struct Moment {
        var dt: Float
        var intensity: Float = 0
        var calm: Float = 0
        /// How hard the track is, 0 to 1.
        var hardness: Float = 0
        var kicked = false
        /// The low bands' mean, 0 to 1.
        var bass: Float = 0
        /// How far a build has risen, 0 to 1.
        var build: Float = 0
        /// The cover's lean a lead voice gives, -1 to 1, and how far it takes the lean in
        /// place of the draw and the wander, 0 to 1 (`LeadChannels`).
        var lean: Float = 0
        var leanPull: Float = 0
        /// How far a calm figure's stream is narrowed, 0 to 1 (`narrowed`).
        var clarity: Float = 0
        /// How far the camera rests on a hard track's quiet stretch, 0 to 1, eased
        /// (`CameraCuts.still`).
        var still: Float = 0
    }

    /// Off, every frame is `Frame.legacy`: for tests of what the treatment would loosen, such as
    /// how close a shape holds its particles to their places.
    var isOn = true
    /// The field forms that await the owner's stills (ADR 0351): a look the director already
    /// picks keeps its pick and shows as it was, its field form held back, until the owner
    /// passes the stills and the kind leaves this set. The one place they wait.
    static let awaitingStills: Set<ShapeKind> = [.pillars, .hoops]
    /// Shows the forms awaiting their stills: the stills harness and the tests pin it on.
    var showsAwaiting = false
    /// The kinds shown untreated for now: those awaiting their stills, unless `showsAwaiting`.
    var held: Set<ShapeKind> { showsAwaiting ? [] : Self.awaitingStills }

    /// The kind the treatment draws and frames `formation` as: its field form (`asField`), or
    /// while that awaits its stills, what it was before it had one, its own kind if it has
    /// places and none if not (ADR 0353), so a formation with an older treatment keeps it.
    func shownKind(_ formation: Formation) -> ShapeKind {
        let kind = formation.shapeKind
        guard held.contains(kind) else { return kind.asField }
        return kind.hasPlaces ? kind : .none
    }
    /// A view every showing takes in place of its draw, for stills of one view.
    var heldView: View?
    private var random: SeededRandom
    private(set) var character = Character.object
    /// The showing's drawn values, the wander's depth, period and phase for each, and the
    /// values shown.
    private(set) var drawn = [Float](repeating: 0, count: Knob.allCases.count)
    private var wander = [SIMD3<Float>](repeating: .zero, count: Knob.allCases.count)
    private(set) var shown = [Float](repeating: 0, count: Knob.allCases.count)
    private var away = SIMD3<Float>(1, 0, 0)
    /// Where the form stands, eased to `away` at the off-center, as the camera is.
    private var stand = SIMD3<Float>.zero
    private var started = false
    private(set) var view = View.oblique
    /// The camera's eased distance and turn to the axis.
    private var camera = SIMD2<Float>(1, 0)
    /// The camera's eased distance in a field form's radii, the field forms' eased weight in
    /// the mix, which the distance follows the form by, and the eased calm share.
    private var formRadii: Float = View.oblique.radii
    private var fieldShare: Float = 0
    /// How far the shown kind is framed as a figure read whole (`organicWhole`), eased: a
    /// change of look changes the kind in a frame, and the whole figure's cover and thickness
    /// moved a third of their range with it (ADR 0439).
    private var wholeShare: Float = 0
    /// How far a calm knot's or strip's stream is narrowed now, 0 to 1, eased.
    private(set) var narrowed: Float = 0
    /// The flow's way along the form, eased to `flowSign`, which each draw picks again: the
    /// flow turned round in a frame at a new showing (ADR 0439).
    private var flowWay: Float = 1
    private var framedSize: Float = 1
    private var calmness: Float = 0
    /// The calm camera's journey for the track and how far into it the showing is: the
    /// clock starts at each showing of a field form and runs by the calm share, so the
    /// journey opens outside whenever calm comes to a new showing.
    private var journey = CameraFraming.Journey(seed: 1)
    private var journeySeconds: Float = 0
    /// The camera's eased turn with the flow, in radians a second.
    private var turn: Float = 0
    /// How much of the treatment is in, 0 to 1.
    private var amount: Float = 0
    private var seconds: Float = 0
    private var nextDraw: Float = .infinity
    private var flowSign: Float = 1
    /// Whether a showing has drawn its values yet.
    private var drawnOnce = false
    private var travel = 0.0
    private var warp = 0.0
    private var shed: Float = 0
    /// A terrain's bend, drawn per showing from a stream of its own (ADR 0289).
    var terrain: TerrainBend
    /// A torus knot's or a Möbius strip's proportions, drawn per showing from a stream of their own (ADR 0302).
    var proportions: ShapeProportions

    init(seed: UInt32 = 1) {
        random = SeededRandom(seed: seed ^ 0x0274_0C61)
        journey = CameraFraming.Journey(seed: seed)
        terrain = TerrainBend(seed: seed)
        proportions = ShapeProportions(seed: seed)
    }

    /// A new track: the next showing draws from `seed`.
    mutating func reseed(_ seed: UInt32) {
        random = SeededRandom(seed: seed ^ 0x0274_0C61)
        journey = CameraFraming.Journey(seed: seed)
        terrain.reseed(seed)
        proportions.reseed(seed)
    }

    /// Draws a showing's values for `formation` from the seed; the values shown ease to them.
    mutating func draw(for formation: Formation) {
        guard let character = formation.organicCharacter else { return }
        self.character = character
        let kind = shownKind(formation)
        var pick = random.next()
        view =
            heldView
            ?? View.odds(character, kind: kind).first { odds in
                pick -= odds.1
                return pick < 0
            }?.0 ?? .oblique
        // Among the strands only of a curve; inside only a form framed as a field form, whose
        // distance follows its radius: another shape of places has no inside to stand in.
        let field = kind.organicFramed
        if view == .among, !kind.organicAmong { view = field ? .inside : .crossing }
        if view == .inside, !field { view = .crossing }
        if field { journeySeconds = 0 }
        seconds = 0
        drawnOnce = true
        // Where the form stands, once a showing: a redraw within it moving it would jump the
        // form across the frame in one frame.
        let turn = 2 * Float.pi * random.next()
        let height = 2 * random.next() - 1
        let across = (1 - height * height).squareRoot()
        away = SIMD3(across * cos(turn), across * sin(turn), height)
        drawValues(for: kind)
        if [.waveTerrain, .landscape].contains(kind) { terrain.draw() }
        proportions.draw(for: kind)
    }

    private mutating func drawValues(for kind: ShapeKind) {
        let scale = kind.organicScale
        let depth = Self.wanderDepth(character)
        for knob in Knob.allCases {
            let range = Self.range(knob, character)
            var value = range.lowerBound + random.next() * (range.upperBound - range.lowerBound)
            switch knob {
            case .looseness: value *= scale.x
            case .warpDepth: value *= scale.y
            case .tendril: value *= scale.z
            default: break
            }
            drawn[knob.rawValue] = value
            // A slow wander of each value over 12 to 40 s.
            wander[knob.rawValue] = SIMD3(
                depth.lowerBound + (depth.upperBound - depth.lowerBound) * random.next(),
                12 + 28 * random.next(), 2 * .pi * random.next())
        }
        // A figure read whole fills the flock's ball, so the ball's free flock doesn't show
        // round it as a shell.
        if kind.organicWhole { drawn[Knob.size.rawValue] = Self.wholeSize }
        // Crossing the frame is the largest and farthest off-center an object stands.
        if view == .crossing {
            drawn[Knob.size.rawValue] = Self.range(.size, character).upperBound
            drawn[Knob.offCenter.rawValue] = Self.range(.offCenter, character).upperBound
        }
        flowSign = random.next() < 0.5 ? -1 : 1
        nextDraw =
            seconds + Self.redraw.lowerBound
            + random.next() * (Self.redraw.upperBound - Self.redraw.lowerBound)
    }

    /// Where `knob` aims now, from its drawn value, the music and the wander, within its range.
    func aim(_ knob: Knob, _ moment: Moment) -> Float {
        let range = Self.range(knob, character)
        let span = range.upperBound - range.lowerBound
        let w = wander[knob.rawValue]
        let wandered = w.x * span * sin(2 * .pi * seconds / w.y + w.z)
        let base = drawn[knob.rawValue]
        let calm = moment.calm
        let value: Float =
            switch knob {
            // The intensity brings a form forward; the wander lets it swell and recede.
            case .prominence: base * (0.55 + 0.7 * moment.intensity) + wandered
            // Calm lets the filaments settle: more of the form sits tight.
            case .tightShare: base + 0.1 * calm
            case .flow, .travel: base * (1 - 0.6 * calm)
            case .shed: base * (1 - 0.7 * calm)
            case .coverage: base + 0.25 * (moment.intensity - 0.5) + wandered
            case .bassPull: base * moment.bass
            // The bass opens a coil's loops; the intensity clumps its beads (ADR 0335).
            case .loopRadius: base * (0.6 + 0.8 * moment.bass) + wandered
            case .clumping: base * (0.5 + moment.intensity) + wandered
            case .size, .offCenter: base
            // A lead voice leans the cover toward its note and holds it from wandering.
            case .lean: base + wandered + (moment.lean - (base + wandered)) * moment.leanPull
            default: base + wandered
            }
        return min(max(value, range.lowerBound), range.upperBound)
    }

    /// Steps the values a frame of `moment` and returns what the shader reads. `mix` is the
    /// shapes shown, by default `formation`'s alone: while a field form is still in it the
    /// treatment stays, so a field form fading out never falls back to its places, and the
    /// form's size and place follow its weight.
    mutating func advance(
        _ moment: Moment, formation: Formation, mix: ShapeMix? = nil
    ) -> Frame {
        let kind = shownKind(formation)
        let field = (mix ?? ShapeMix(formation.shapeKind)).shown(held).organicFramedWeight
        let holding = field > 0
        let dt = max(moment.dt, 0)
        // Untreated until a showing has drawn its values.
        guard drawnOnce else { return .legacy }
        // In over a second as a treated look comes, out as another goes, so a shape fading out
        // doesn't snap crisp and a look the treatment leaves alone ends with none of it.
        let treated: Float =
            isOn
                && (formation.organicCharacter != nil || holding)
            ? 1 : 0
        let wasShown = started && amount > 0
        amount = started ? amount + max(min(treated - amount, dt), -dt) : treated
        seconds += dt
        if seconds >= nextDraw, formation.organicCharacter != nil { drawValues(for: kind) }
        // How far hard music holds the field forms in the mix present (ADR 0359).
        let hardHold =
            (mix ?? ShapeMix(formation.shapeKind)).shown(held).organicFieldWeight
            * Self.hardHold(hardness: moment.hardness, intensity: moment.intensity)
        let narrowAim =
            kind.organicNarrowing * moment.clarity
            * TrackCharacter.smooth(moment.calm, Self.narrowCalm)
        narrowed += (narrowAim - narrowed) * SongCues.share(dt, Self.narrowSeconds)
        for knob in Knob.allCases {
            let target = narrowed(aim(knob, moment), knob)
            guard started else {
                shown[knob.rawValue] = target
                continue
            }
            // A step of no time moves nothing; paced over none, the ease would divide by 0.
            guard dt > 0 else { continue }
            let range = Self.range(knob, character)
            // A range of one value has nothing to pace, and a pace of 0 divides by 0.
            guard range.upperBound > range.lowerBound else {
                shown[knob.rawValue] = target
                continue
            }
            let most = Self.spansPerSecond * (range.upperBound - range.lowerBound) * dt
            let gap = (target - shown[knob.rawValue]) * SongCues.share(dt, Self.easeSeconds)
            shown[knob.rawValue] += Director.Paced.eased(gap, most: most)
        }
        started = true
        // Held as it is shown, not eased to: the hold eases in with the mix and the hardness.
        let prominence = Knob.prominence.rawValue
        shown[prominence] = max(shown[prominence], Self.hardProminence * hardHold)
        func value(_ knob: Knob) -> Float { shown[knob.rawValue] }
        // The cover's travel and the warp's turn whole multiples of 2π in the shader's waves.
        var pace = value(.travel)
        if kind == .mobius { pace += (roundPace - pace) * narrowed }
        travel = (travel + Double(pace * dt)).truncatingRemainder(dividingBy: 2 * .pi)
        warp = (warp + Double(0.5 * value(.travel) * (1 - 0.6 * moment.calm) * dt))
            .truncatingRemainder(dividingBy: 2 * .pi)
        shed = moment.kicked ? 1 : shed * exp(-dt / Self.shedSeconds)
        terrain.advance(
            dt: dt, intensity: moment.intensity, build: moment.build, bass: moment.bass)
        proportions.advance(
            dt: dt, intensity: moment.intensity, calm: moment.calm, bass: moment.bass)
        let aimed = view.camera
        let aim = SIMD2(aimed.distance, aimed.axis)
        camera = started ? camera + (aim - camera) * SongCues.share(dt, Self.viewSeconds) : aim
        // A field form's camera: the view's distance in its radii, and on calm music the
        // journey through it, turning with its flow.
        let calmAim = min(max((moment.calm - 0.4) / 0.4, 0), 1)
        // A figure read whole keeps its distance: the journey would take the camera into it.
        let whole = kind.organicWhole
        let viewRadii =
            (whole ? View.wholeRadii : view.radii(calm: calmness, kind: kind))
            + (kind == .mirror ? Self.restRadii * moment.still : 0)
        let radiiAim =
            whole
            ? viewRadii : viewRadii + (journey.radii(at: journeySeconds) - viewRadii) * calmness
        journeySeconds += dt * calmness
        calmness += (calmAim - calmness) * SongCues.share(dt, Self.calmSeconds)
        formRadii += (radiiAim - formRadii) * SongCues.share(dt, Self.viewSeconds)
        fieldShare += (field - fieldShare) * SongCues.share(dt, Self.viewSeconds)
        // With none of the treatment shown before there is nothing to ease from.
        let wholeAim: Float = whole ? 1 : 0
        wholeShare =
            wasShown
            ? wholeShare + (wholeAim - wholeShare) * SongCues.share(dt, Self.viewSeconds)
            : wholeAim
        flowWay =
            wasShown
            ? flowWay + (flowSign - flowWay) * SongCues.share(dt, Self.easeSeconds)
            : flowSign
        let sizeAim = 1 + field * amount * (value(.size) - 1)
        framedSize += (sizeAim - framedSize) * SongCues.share(dt, Self.viewSeconds)
        let turnAim =
            flowSign * (Self.leastTurn + Self.turnPerFlow * value(.flow)) * calmness * fieldShare
        turn += (turnAim - turn) * SongCues.share(dt, Self.turnSeconds)
        // A new showing stands elsewhere: the form moves there as the camera turns, not in a
        // frame.
        let stood = away * value(.offCenter) * (kind.organicWhole ? Self.wholeStand : 1)
        stand = started ? stand + (stood - stand) * SongCues.share(dt, Self.viewSeconds) : stood
        guard amount > 0 else { return .legacy }
        // The camera takes the treatment's share eased, not on the straight ramp it comes in on:
        // a ramp starts at full speed, and a look that mingles in (its form still a thousandth of
        // the picture) dived the camera toward the form from the first frame of the change.
        let framing = amount * amount * (3 - 2 * amount)
        // Only a form framed as a field form grows and stands off center, past the frame's
        // edges, by its weight in the mix: its strands keep black between them, where another
        // shape of places would fill the frame.
        return Frame(
            a: SIMD4(
                amount * value(.prominence), value(.tightShare), value(.looseness),
                value(.tendril)),
            b: SIMD4(value(.pullContrast), value(.bassPull), value(.warpDepth), value(.warpScale)),
            c: SIMD4(
                value(.coverage)
                    + (Self.wholeCover(value(.coverage)) - value(.coverage)) * wholeShare,
                value(.lean),
                value(.thickness) * (1 + (Self.wholeThickness - 1) * wholeShare),
                value(.shed) * shed),
            d: SIMD4(flowWay * value(.flow), Float(travel), Float(warp), 0),
            e: SIMD4(
                value(.focus), value(.dimming),
                amount
                    * (Self.inward(camera.x)
                        + (Self.inward(radii: formRadii) - Self.inward(camera.x)) * fieldShare),
                value(.strands)),
            f: SIMD4(field * amount * stand, value(.clumping)),
            g: SIMD4(value(.coilRadius), value(.coilTurns), value(.loopRadius), value(.loops)),
            bend: amount * terrain.bend,
            waves: TerrainBend.restWaves + amount * (terrain.waves - TerrainBend.restWaves),
            form: amount * proportions.offsets,
            size: sizeAim, formSize: framedSize,
            distance: 1 + framing * (camera.x - 1), alongAxis: framing * camera.y,
            formRadii: formRadii, follow: framing * fieldShare, turn: framing * turn,
            hardHold: amount * hardHold, held: held)
    }
}

extension Formation {
    /// The organic treatment's character for this formation (ADR 0276), nil for one it leaves
    /// alone: the flock's own looks and the takeover, which read crisp.
    var organicCharacter: ShapeOrganic.Character? {
        switch self {
        // The jet and the terrains take the field forms' frame and light, their forces their
        // own (ADR 0287).
        case .helix, .torusKnot, .galaxy, .sphere, .torus, .mobius, .columns, .fountain,
            .waveTerrain, .landscape, .cymatics, .subFlocks, .nova, .mirror, .tunnel:
            .object
        case .sheets, .lattice, .rings: .field
        // The shapes held by places, whose places the treatment would only loosen or empty,
        // until each has a field of its own.
        case .attractor: nil
        case .director, .ribbons, .field, .vortex, .shells, .cells, .takeover: nil
        }
    }
}

extension ShapeMix {
    /// The weight of the field forms in the mix, 0 to 1.
    var organicFieldWeight: Float {
        min([first, second].reduce(0) { $0 + ($1.kind.organicField ? $1.weight : 0) }, 1)
    }

    /// The weight in the mix of the shapes framed as field forms, 0 to 1
    /// (`ShapeKind.organicFramed`).
    package var organicFramedWeight: Float {
        min([first, second].reduce(0) { $0 + ($1.kind.organicFramed ? $1.weight : 0) }, 1)
    }
}

extension ShapeKind {
    /// What a showing's looseness, warp depth and tendril reach are multiplied by for this
    /// shape (ADR 0276): a surface spreads less than a curve before it reads as a blob, and a
    /// tunnel seen from inside barely bends. The older formations, of no kind, take them
    /// whole; the audio-reactive kinds take half until they are tuned.
    var organicScale: SIMD3<Float> {
        switch self {
        case .none, .helix: SIMD3(1, 1, 1)
        case .torusKnot: SIMD3(0.8, 0.8, 1)
        case .galaxy: SIMD3(0.6, 0.6, 0.8)
        case .sphere: SIMD3(0.5, 1, 0.6)
        case .torus: SIMD3(0.5, 0.9, 0.8)
        case .mobius: SIMD3(0.5, 0.8, 0.8)
        // The nova's core bends as a sphere's surface does, its lumps its own (ADR 0350).
        case .nova: SIMD3(0.5, 1, 0.6)
        // The mirror's planes are surfaces, bent by their own bow (ADR 0351).
        case .mirror: SIMD3(0.5, 0.6, 0.6)
        case .tunnel, .walls, .pillars, .hoops, .cymatics, .waveTerrain, .landscape, .attractor,
            .fountain,
            .subFlocks:
            SIMD3(0.5, 0.5, 0.5)
        }
    }

    /// Whether the organic treatment draws this shape as a force field the flock moves
    /// through, with no places: the kinds whose guide's nearest point is cheap to find.
    package var organicField: Bool {
        switch self {
        case .helix, .torusKnot, .galaxy, .sphere, .torus, .mobius, .cymatics, .subFlocks,
            .nova, .mirror, .walls, .pillars, .hoops:
            true
        default: false
        }
    }

    /// Whether the organic treatment frames this shape as it frames a field form (ADR 0287):
    /// the camera in the form's radii with the floor given way, the form grown and off the
    /// center, the flock's steering eased to the panel's. The field forms, and the fountain's
    /// jet and the terrains, which keep their own forces: `organicField` alone takes the
    /// shader's field path.
    var organicFramed: Bool {
        switch self {
        case .helix, .torusKnot, .galaxy, .sphere, .torus, .mobius, .fountain, .waveTerrain,
            .landscape, .cymatics, .subFlocks, .nova, .mirror, .walls, .pillars, .hoops:
            true
        default: false
        }
    }

    /// Whether the treatment frames this field form whole, from outside, near the center
    /// (ADR 0302): a figure that is named by its whole, the knot's loops crossing, the
    /// strip's one twist, cymatics' nodal surfaces curving through each other (ADR 0332) or
    /// the sub-flocks chasing round their loop (ADR 0333), the columns' pillars standing
    /// apart in depth (ADR 0353) or the rings' hoops tilted through each other (ADR 0354), and
    /// reads as none of them from inside or in part.
    var organicWhole: Bool {
        switch self {
        case .torusKnot, .mobius, .cymatics, .subFlocks, .pillars, .hoops: true
        default: false
        }
    }

    /// How far calm music narrows this figure's stream (ADR 0513): the knot's crossing and the
    /// strip's twist are lost in a wide one, and the tunnel's bore fills with flock its walls
    /// don't hold. The walls less far: held whole they leave a camera among them an empty frame.
    var organicNarrowing: Float {
        switch self {
        case .torusKnot, .mobius: 1
        case .walls: 0.6
        default: 0
        }
    }

    /// Whether this field form reaches past the view along it (`View.along.radii`, 1.1 of its
    /// radii), so a camera there on music that isn't calm stands inside it and sees a stretch
    /// of it cut by the frame: the mirror's planes, discs 1.1 radii across, and the tunnel's
    /// walls, 1.3 radii along their axis each way (ADR 0382).
    var standsPastAlong: Bool {
        switch self {
        case .mirror, .walls: true
        default: false
        }
    }

    /// Whether a showing may put the camera among this shape's strands: a curve's, with black
    /// between them, and the older formations'; inside a surface the lens sees only its
    /// loose particles, a fog, so a surface crosses the frame instead.
    var organicAmong: Bool {
        switch self {
        case .none, .helix: true
        default: false
        }
    }
}
