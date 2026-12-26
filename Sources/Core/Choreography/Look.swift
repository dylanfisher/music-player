import simd

/// The shape the flock takes (ADR 0248): the four moods of ADR 0246, which only move the panel's
/// values, and formations that add forces of their own in the steer pass behind weights, so
/// two mix while one eases into the next. `director` in the panel leaves the pick to the
/// director.
package enum Formation: String, TuneChoice {
    case director, ribbons, field, vortex, shells, sheets, lattice, mirror, rings, columns
    case takeover
    /// The shape library's geometric formations (ADR 0260), each through `ShapeMix`.
    case helix, torusKnot, galaxy, sphere, torus, mobius, tunnel
    /// Its audio-reactive ones (ADR 0260, wave 2), each through `ShapeMix` too.
    case cymatics, waveTerrain, landscape, attractor, nova, fountain, subFlocks
    /// The free flock's own dense cells streaming off with tails, from the conditions its
    /// shape sets (ADR 0275).
    case cells

    package var label: String {
        switch self {
        case .torusKnot: "Torus knot"
        case .waveTerrain: "Wave terrain"
        case .landscape: "Spectrum landscape"
        case .fountain: "Rain or fountain"
        case .subFlocks: "Sub-flocks"
        default: axisLabel(rawValue)
        }
    }

    /// The ones the director picks from, and that fill the frame, for the end of a takeover.
    static let picks = allCases.filter { $0 != .director }
    static let framing: [Formation] = [
        .field, .sheets, .lattice, .mirror, .rings, .shells, .sphere, .galaxy, .torus,
    ]
    /// The tight, geometric ones a calm track never gets.
    static let hard: Set<Formation> = [
        .lattice, .columns, .torusKnot, .tunnel, .nova, .subFlocks,
    ]
    /// The slow ones a hard track never gets, and the fountain, whose free flock hard music
    /// spreads into a fog between its jets (ADR 0260, wave 2).
    package static let calm: Set<Formation> = [.mobius, .waveTerrain, .fountain]
    /// The ones the director doesn't pick until the owner has seen them: the spectrum
    /// landscape is a plain spectrum display, the owner's call (99u's wave 2 amendment).
    static let awaitingOwner: Set<Formation> = [.landscape]
    /// The ones the director doesn't pick until the organic pass (ADR 0260, wave 2): the
    /// attractor, whose flow doesn't fill its figure. The nova waited until it was a thrown
    /// body (ADR 0350).
    static let awaitingOrganicPass: Set<Formation> = [.attractor]
    /// The ones that are a flat figure, a thin disc whose arms a hit's light would trace as a
    /// drawing: a burst, which cuts in a beat and at its brightest, never brings one in (ADR
    /// 0514). Every other form has depth of its own.
    static let flat: Set<Formation> = [.galaxy]
    /// The free ones: no shape and no force of their own (ADR 0275).
    package static let free: Set<Formation> = [.ribbons, .field, .vortex, .shells, .cells]
}

/// How the particles are colored (ADR 0248).
package enum Palette: String, TuneChoice {
    /// The orbs' related hues, as before.
    case director, hues
    /// Black and white, with a few particles in one saturated hue.
    case mono
    /// Dark, the fast particles hot and saturated.
    case tracer
    /// Two hues, by how crowded a particle is.
    case duotone
    /// A black-body ramp by speed, dark red to yellow-white.
    case ember
    /// A hue by the direction of travel.
    case heading
    /// Black and white, as mono, with the few saturated in the melody's note's hue (ADR 0250);
    /// only the melody brings it in.
    case melody
    /// Two hues opposite on the wheel, a particle's by its own number (ADR 0258).
    case complement
    /// Three hues a third of the wheel apart, a particle's by its own number.
    case triad
    /// Cool, dark shadows and warm highlights: a blue for the slow and dim to an orange for
    /// the fast and bright.
    case shadows

    /// How much of a palette's color comes from the base hue, and so shows the hue's lead
    /// (ADR 0271).
    enum HueUse: Int, CaseIterable {
        /// All of it: the orbs' hues, or two or three hues set from it.
        case all
        /// A few particles in it, the rest gray or dark.
        case few
        /// None: a ramp by speed, a hue by heading, blue and orange by speed and crowding.
        case none
    }

    var hueUse: HueUse {
        switch self {
        case .director, .hues, .duotone, .complement, .triad: .all
        case .mono, .tracer, .melody: .few
        case .ember, .heading, .shadows: .none
        }
    }

    package var label: String { axisLabel(rawValue) }
    static let picks = allCases.filter { $0 != .director }
    static let hard: Set<Palette> = [.tracer]
    /// What the shaders read, 0 for the hues.
    package var index: Float { Float(Self.picks.firstIndex(of: self) ?? 0) }
}

/// How a particle's brightness varies from one to the next (ADR 0248): by a power of a number
/// each particle keeps, normalized so the mean light stays the same.
package enum BrightnessLaw: String, TuneChoice {
    case director
    /// All alike.
    case even
    /// Most faint and a few very bright.
    case power
    /// Most bright and a few faint.
    case bright

    package var label: String { axisLabel(rawValue) }
    static let picks = allCases.filter { $0 != .director }

    /// The exponent k in (k + 1) xᵏ, whose mean over x in [0, 1) is 1.
    package var exponent: Float {
        switch self {
        case .director, .bright: 0.5
        case .even: 0
        case .power: 5
        }
    }
}

/// How the camera moves (ADR 0248).
package enum CameraMove: String, TuneChoice {
    case director, orbit
    /// Inside the flock.
    case inside
    /// In and out slowly.
    case push
    /// Looking down from above.
    case above

    package var label: String { axisLabel(rawValue) }
    static let picks = allCases.filter { $0 != .director }
}

/// Where the orbs sit (ADR 0248).
package enum OrbArrangement: String, TuneChoice {
    /// Spread on a sphere, each swinging on its own slow path, as before.
    case director, paths
    /// On a circle that turns.
    case ring
    /// On a line.
    case line
    /// At the corners of a solid that turns rigidly.
    case solid

    package var label: String { axisLabel(rawValue) }
    static let picks = allCases.filter { $0 != .director }
}

/// An axis's option label: the director's pick, or the option's name capitalized.
private func axisLabel(_ id: String) -> String {
    id == Formation.director.rawValue ? Tune.Group.director.rawValue : id.capitalized
}

/// One look: a pick on each axis, and the number of orbs (ADR 0248).
package struct Look: Equatable {
    package var formation: Formation
    package var palette: Palette
    package var law: BrightnessLaw
    package var camera: CameraMove
    package var arrangement: OrbArrangement
    package var orbs: Int

    package static let start = Look(
        formation: .ribbons, palette: .hues, law: .bright, camera: .orbit, arrangement: .paths,
        orbs: Int(Tune.orbCount.defaultValue))

    package var description: String {
        "\(formation.rawValue), \(palette.rawValue), \(law.rawValue), \(camera.rawValue), "
            + "\(orbs) orbs \(arrangement.rawValue)"
    }
}

/// Everything a look sets as a number, so any two looks mix and one eases into the next: what
/// the moods of ADR 0246 did to the values (the spread added; the pace, the orbs' attraction
/// and spin and the flow multiplied; the camera distance added), the weights of the formations'
/// own forces, the brightness law's exponent and the camera's moves.
package struct LookShape: Equatable {
    package var spread: Float = 0
    package var pace: Float = 1
    var attraction: Float = 1
    package var spin: Float = 1
    package var flow: Float = 1
    package var distance: Float = 0
    package var sheets: Float = 0
    package var lattice: Float = 0
    package var rings: Float = 0
    package var columns: Float = 0
    package var mirror: Float = 0
    package var takeover: Float = 0
    /// The shapes the generic path pulls to (ADR 0260).
    package var shapes = ShapeMix()
    package var exponent: Float = BrightnessLaw.bright.exponent
    package var inside: Float = 0
    /// How much the formation itself is seen from inside the flock (the tunnel): the share of
    /// the look the camera's floor lets in (`CameraFloor`). The inside move alone doesn't: it
    /// comes as close as the floor lets it.
    package var within: Float = 0
    package var push: Float = 0
    package var above: Float = 0
    var framing = CameraFraming.neutral
    /// The cells look's share, whose conditions `CellsLook` lays over the frame (ADR 0275).
    package var cells: Float = 0
    /// The vortex's share, which its own spin carves into a ring round a dark hole, so the
    /// free looks' filaments leave it alone (ADR 0425).
    package var vortex: Float = 0

    /// How much of the look a shape or a formation holds, 0 to 1: 0 on a free look.
    package var formed: Float {
        min(max(shapes.weights.sum() + sheets + lattice + rings + columns, 0), 1)
    }
    /// How much of it is a free flock's, which no fold and no takeover holds either.
    var free: Float { min(max(1 - formed - mirror - takeover, 0), 1) }

    package static func of(_ look: Look) -> LookShape {
        var shape = LookShape()
        switch look.formation {
        case .director, .ribbons: break
        case .field:
            shape.spread = 1
            shape.pace = 0.7
            shape.distance = -0.6
        case .vortex:
            shape.vortex = 1
            shape.pace = 1.3
            shape.attraction = 1.6
            shape.spin = 2.2
            shape.flow = 0.4
        case .shells:
            shape.spread = 0.1
            shape.pace = 0.9
            shape.attraction = 2.5
            shape.spin = 0.3
            shape.flow = 0.5
            shape.distance = 0.3
        case .sheets:
            shape.sheets = 1
            shape.spread = 0.5
            shape.flow = 0.6
        case .lattice:
            shape.lattice = 1
            shape.spread = 0.6
            shape.spin = 0.4
        case .mirror:
            shape.mirror = 1
            shape.spread = 0.2
        case .rings:
            shape.rings = 1
            shape.spread = 0.4
            shape.flow = 0.5
        case .columns:
            shape.columns = 1
            shape.spread = 0.5
            shape.spin = 0.4
        case .takeover:
            shape.takeover = 1
            shape.spread = 1
            shape.pace = 0.8
        case .helix:
            shape.spread = 0.4
            shape.flow = 0.6
        case .torusKnot:
            shape.spread = 0.3
            shape.spin = 0.5
            shape.flow = 0.5
        case .galaxy:
            shape.spread = 0.6
            shape.pace = 0.9
            shape.flow = 0.6
        case .sphere:
            shape.spread = 0.2
            shape.flow = 0.6
        case .torus:
            shape.spread = 0.4
            shape.spin = 0.6
            shape.flow = 0.6
        case .mobius:
            shape.spread = 0.5
            shape.pace = 0.8
            shape.spin = 0.4
            shape.flow = 0.5
        case .tunnel:
            shape.spread = 0.5
            shape.flow = 0.5
            // Flown through, so paired with the inside camera.
            shape.inside = 1
            shape.within = 1
        case .cymatics:
            shape.spread = 0.3
            shape.flow = 0.4
        case .waveTerrain, .landscape:
            shape.spread = 0.5
            shape.pace = 0.9
            shape.flow = 0.5
        case .attractor:
            shape.spread = 0.3
            shape.flow = 0.4
        case .nova:
            shape.spread = 0.3
            shape.flow = 0.6
        case .fountain:
            shape.spread = 0.4
            shape.flow = 0.4
        case .subFlocks:
            shape.spread = 0.4
            shape.attraction = 0.8
            shape.flow = 0.6
        case .cells:
            shape.spread = 0.2
            shape.flow = 0.6
            shape.cells = 1
            // Half seen from inside: the gathered flock's cells cross the frame instead of
            // sitting as one object on black.
            shape.within = 0.5
        }
        shape.shapes = ShapeMix(look.formation.shapeKind, variant: look.formation.defaultVariant)
        shape.framing = look.formation.cameraFraming
        shape.exponent = look.law.exponent
        switch look.camera {
        case .director, .orbit: break
        case .inside: shape.inside = 1
        case .push: shape.push = 1
        case .above: shape.above = 1
        }
        return shape
    }

    /// This shape `share` of the way to `other`.
    package func mixed(with other: LookShape, _ share: Float) -> LookShape {
        func mix(_ a: Float, _ b: Float) -> Float { a + (b - a) * share }
        return LookShape(
            spread: mix(spread, other.spread), pace: mix(pace, other.pace),
            attraction: mix(attraction, other.attraction), spin: mix(spin, other.spin),
            flow: mix(flow, other.flow), distance: mix(distance, other.distance),
            sheets: mix(sheets, other.sheets), lattice: mix(lattice, other.lattice),
            rings: mix(rings, other.rings), columns: mix(columns, other.columns),
            mirror: mix(mirror, other.mirror), takeover: mix(takeover, other.takeover),
            shapes: shapes.mixed(with: other.shapes, share),
            exponent: mix(exponent, other.exponent), inside: mix(inside, other.inside),
            within: mix(within, other.within), push: mix(push, other.push),
            above: mix(above, other.above),
            framing: framing.mixed(with: other.framing, share), cells: mix(cells, other.cells),
            vortex: mix(vortex, other.vortex))
    }

    /// Whether any formation that needs the geometry's axis is in it.
    var isGeometric: Bool {
        sheets + lattice + rings + columns + mirror + shapes.weights.x + shapes.weights.y > 0
    }
}

/// What the renderer takes from the look each frame (ADR 0248): the director's, or with it off
/// the panel's fixed picks, the director's own being the start look.
package struct LookFrame: Equatable {
    package var shape = LookShape()
    package var geometry = LookDirector.Geometry()
    package var fromPalette = Palette.hues
    package var palette = Palette.hues
    /// How far from `fromPalette` to `palette`, eased.
    package var paletteShare: Float = 1
    /// How far two palettes are up at once, 0 to 1: whole while each has over a tenth.
    var palettesMixing: Float {
        guard fromPalette != palette else { return 0 }
        return TrackCharacter.smooth(min(paletteShare, 1 - paletteShare), 0...0.1)
    }
    package var arrangement = OrbArrangement.paths
    /// How far the orbs pair up, 0 to 1.
    package var pairing: Float = 0
    /// The weight of the flock's own curl fed back.
    package var selfStir: Float = 0
    /// What the beat's light pulse is multiplied by.
    package var strobe: Float = 1
    /// Whether the orbs change count at once, under a burst, instead of fading.
    package var orbsAtOnce = false

    /// The panel's fixed picks, the director's left at the start look's.
    package static func undirected(_ base: TuningValues) -> LookFrame {
        let look = LookDirector.holding(.start, to: fixedLook(base))
        return LookFrame(
            shape: .of(look), palette: look.palette, arrangement: look.arrangement,
            selfStir: base.float(.selfStir))
    }

    /// The axes the panel fixes, `.director` for those it leaves to the director, and 0 orbs
    /// unless the director may not pick them.
    static func fixedLook(_ base: TuningValues) -> Look {
        Look(
            formation: base.choice(.formation, as: Formation.self),
            palette: base.choice(.palette, as: Palette.self),
            law: base.choice(.brightnessLaw, as: BrightnessLaw.self),
            camera: base.choice(.cameraMove, as: CameraMove.self),
            arrangement: base.choice(.orbArrangement, as: OrbArrangement.self),
            orbs: base.isOn(.directorOrbs) ? 0 : Int(base.float(.orbCount).rounded()))
    }
}
