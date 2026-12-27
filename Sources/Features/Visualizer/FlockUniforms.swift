import Choreography
import simd

/// What every flock shader reads each frame, passed with `setBytes`. `FlockShaders` declares
/// the same struct; every field is a float4 or a float4x4, so Swift and Metal lay it out alike
/// with no padding to keep in step.
struct FlockUniforms {
    /// x: cells per side, y: slices per atlas row, z: the grid's half width in world units,
    /// w: particles.
    var grid: SIMD4<Float>
    /// x: alignment, y: cohesion, z: the density the flock settles at, w: the flow field's
    /// pull.
    var steer: SIMD4<Float>
    /// x: the step in seconds, y: the top speed, z: the lowest speed, w: seconds since the
    /// start, which moves the flow field.
    var motion: SIMD4<Float>
    /// x: the bounding sphere's radius, y: its pull, z: what one particle adds to its cell,
    /// w: the flow field's speed.
    var bounds: SIMD4<Float>
    var viewProjection: simd_float4x4
    /// x: one particle's light, y: the frames of its motion its streak spans, z: how far toward
    /// white a fast particle in a crowd goes, w: how white an orb's core is.
    var look: SIMD4<Float>
    /// x, y: the target's size in pixels, z and w: the distances over which a particle fades
    /// from full to a fifth.
    var view: SIMD4<Float>
    /// The orbs' force: x attraction, y repulsion, z spin, w the onset's kick.
    var orbForce: SIMD4<Float>
    /// x: the shell and y: the reach of the orbs' force, in orb radii, z: the orbs, w: the
    /// spring that keeps the flock centered.
    var orbShape: SIMD4<Float>
    /// x: an orb core's peak light at strength 1, y: its size in orb radii, z: its halo's
    /// light, w: the halo's reach in orb radii.
    var orbLook: SIMD4<Float>
    /// An onset's burst: x its peak light, y how far it travels and z its width, in orb radii,
    /// w its rays.
    var burst: SIMD4<Float>
    /// x: the screen's headroom, y: the knee below which light passes unchanged, z: the
    /// scene's size over the target's, w: the splat's stride, every how many particles one is
    /// splatted.
    var tone: SIMD4<Float>
    /// x: separation, y: the flow field's spatial scale, z: the share of the top speed past
    /// which a particle in a crowd goes toward white, w: how far toward white a full hit
    /// takes a particle.
    var flock: SIMD4<Float>
    /// x: the `StreakMode`'s index, y: a sprite's radius in pixels, z: 1 to upscale the scene
    /// with the nearest pixel, 0 to filter it; w: the grain at high counts (ADR 0407).
    var draw: SIMD4<Float>
    /// x: the soft limits' ceiling as a share of the top speed (Speed Headroom, ADR 0294), y: 1
    /// for soft limits, 0 for a hard clamp,
    /// z: the seconds a velocity streak spans, w: how far toward white every particle goes.
    var limits: SIMD4<Float>
    /// What an event's hit does to a particle (ADR 0246): x: the share of it left after this
    /// step, y: how far past the top speed a full hit lets it go, as a share of the top speed,
    /// z: how much brighter a full hit makes it, as a share; w: the density from which a cell
    /// counts toward the occupancy.
    var hits: SIMD4<Float>
    /// The geometric formations' pull, their weights by the Formation Pull (ADR 0248): x
    /// sheets, y lattice, z rings, w columns.
    var form: SIMD4<Float>
    /// The mirror: x its weight, the share of particles that steer folded, y its planes, 0 for
    /// a turn, z the turn's sectors, w: the formations' spacing in world units.
    var fold: SIMD4<Float>
    /// xyz: the formations' unit axis, w: the takeover's weight.
    var axis: SIMD4<Float>
    /// x: the flock's own curl fed back, y: the share of particles the mono palette colors,
    /// z: the palettes' hue, w: their saturation.
    var stir: SIMD4<Float>
    /// x: the palette the colors come from and y the one they go to, as `Palette.index`, z:
    /// how far between, w: the brightness law's exponent.
    var palette: SIMD4<Float>
    /// The calm haze (ADR 0248, 99i3): xyz the way its layers drift times the fastest they
    /// drift, w how hard a particle steers toward it, per second, 0 for none.
    var wind: SIMD4<Float>
    /// xyz: the way the haze's layers stack, unit length, w: their wavenumber, in 1/u.
    var layers: SIMD4<Float>
    /// x, y: where the layers' two waves have slid to, z: the cloud's share of the haze's
    /// flow, w: its scale, in 1/u.
    var haze: SIMD4<Float>
    /// x: the radius past which the bounding sphere pulls a particle back, y: the cloud's
    /// clock, z: how many times longer a tracer's streak is drawn at most, w: how far the
    /// tracer palette's heat moves toward a particle, by its own number.
    var reach: SIMD4<Float>
    /// The slow trails: x their light against a particle's, 0 for none, y the speed at which
    /// they have faded to nothing, z how many octaves shorter the shortest is, w 1 to add
    /// the trail to the picture.
    var trail: SIMD4<Float>
    /// x: the mono and tracer palettes' share of the picture, which the tracers' length
    /// follows; y: how far a calm haze's particles go toward white, z: the share of them, by
    /// their own number, that keep their color; w: the melody palette's hue (ADR 0250).
    var tracer: SIMD4<Float>
    /// The haze's banks (ADR 0248, 99j): x how fast a particle steers into them, against the
    /// wind's speed, 0 for none; y their waves' wavenumber, in 1/u; z the field's value from
    /// which a place is in a bank, -1 to 1; w the share of particles that keep out, the veils.
    var bank: SIMD4<Float>
    /// The banks' four waves: xyz the way each runs, w where it has slid to, in radians;
    /// worked out once a frame rather than at each particle (`FlockRenderer.bankWays`).
    var bankWays: (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>)
    /// x: 1 when the lines were drawn in tiles (ADR 0251), which the last pass reads; y: 1 when
    /// the scene's texture holds a picture to add, z: the accents' margin under the headroom
    /// (99t6, `Tune.accentMargin`), w: 1 when the slow trails are in tiles, 2 when their
    /// bare ones are known (`LineTiles.bare`), more by whose turn it is (`TrailTurns`), 0 when
    /// drawn as lines or not at all.
    var raster: SIMD4<Float> = .zero
    /// The ceiling on white (ADR 0252): x what the slow trails' light is multiplied by, y what
    /// the picture's is, z how far the flock's cap rises over the knee plus `highlightRoom`
    /// (ADR 0532), set for the last pass alone, w the share of the trailing particles that
    /// draw dark.
    var ceiling = SIMD4<Float>(1, 1, 0, 0)
    /// Dense light (ADR 0285): x the Dense Light strength, 0 for the old tone exactly; y the
    /// Cymatics Bands value (ADR 0332), how far the bands weight its standing waves; z the
    /// seconds of `motion.x` a particle's place has already moved on for, and w which part of the
    /// flock the step steers (`HalfSteer.laneParts`), 0 for all of it, in which z is 0. For the
    /// trails' tiles z is the seconds a segment takes in before the frame's (`TrailTurns`).
    var dense = SIMD4<Float>.zero
    /// A piano's struck notes (ADR 0253): xyz where each lights and pushes the flock, in
    /// world units, w its light, 0 for none.
    var notes = (SIMD4<Float>.zero, SIMD4<Float>.zero, SIMD4<Float>.zero, SIMD4<Float>.zero)
    /// xyz: the way the camera looks, unit length; w: how far from the line of sight
    /// through a note its glint reaches, in world units.
    var noteShape = SIMD4<Float>.zero
    /// The color expansion (ADR 0258): x how far the heat's and a hit's wash is turned from
    /// white to color, y the depth hue shift, z the density color ramp, w what the saturation
    /// is multiplied by (the layers' richness).
    var tint = SIMD4<Float>(0, 0, 0, 1)
    /// What the slow trails' light channels and the dark trails' darkness keep this step, each
    /// its own (`TrailCooling`).
    var fadeKeep = SIMD4<Float>(repeating: 1)
    /// The share of particles the hats', the bass's and the synths' accent colors recolor, w 1
    /// when any does.
    var layerShare = SIMD4<Float>.zero
    /// Those accents' hues.
    var layerHue = SIMD4<Float>.zero
    /// Particle chain lightning (ADR 0266): x active strength, y front speed in cells/s,
    /// z branch seed, w 1 on the strike's seed frame.
    var lightning = SIMD4<Float>.zero
    /// xyz: strike seed origin in world units; w: strike duration in seconds.
    var lightningOrigin = SIMD4<Float>.zero
    /// The swarm's physics (ADR 0259), each effect 0 at weight 0 and then skipped. The noise
    /// against the alignment: x the steering's noise as a share of the top speed, y the extra
    /// alignment as a share of it, z the kick ripples' weight, w their speed in u/s.
    var order = SIMD4<Float>.zero
    /// The excitation waves and the slime: x the waves' weight, y how fast a front crosses
    /// cells, in cells a second, z the slime's weight, w what it keeps this step.
    var wave = SIMD4<Float>.zero
    /// x: the seconds a cell rests after a front, y: 1 when the waves' and slime's grids
    /// start clear, z: what a cell adds to the slime a second, w: 1 when the species' forces
    /// are in the grid.
    var waveGrid = SIMD4<Float>.zero  // w: 1 while flocks may live by themselves (ADR 0629)
    /// The dense cells: x how hard one swims off, y how far it branches, z how hard it
    /// bursts, w the density it escapes at, in the settling density.
    var cells = SIMD4<Float>.zero
    /// xyz: how far the density grid is moved along each axis this step, in cells, 0 to 1
    /// (`GridSplat.shiftStep`); w: the seconds the part steered is behind (`CarriedFlock.Behind`).
    var gridShift = SIMD4<Float>.zero
    /// Planetary gravity: x its weight, y the rings' spacing in orb radii, z how hard the disk
    /// flattens, w how hard the rings pull.
    var orbit = SIMD4<Float>.zero
    /// The species: x the weight, y how many, z how hard one chases the next, w how hard it
    /// holds to its own.
    var species = SIMD4<Float>.zero
    /// What each species' force is multiplied by, from its band.
    var speciesBand = SIMD4<Float>.zero
    /// A macro-event's pull: x its weight, y its shape (`MacroEvents.Kind`), z how far its
    /// daughters have moved apart (a drop's clumps; its bands' tilt), w its radius in world
    /// units.
    var macro = SIMD4<Float>.zero
    /// x: its daughters (a drop's clumps or bands); y: the Speed Spread (ADR 0266); z: the
    /// share of the swarm's noise that circles, for hard music (ADR 0259); w: a drop's snap
    /// (`MacroEvents.Frame.snap`).
    var macroAt = SIMD4<Float>.zero
    /// The shape library (ADR 0260): x the first shape's kind (`ShapeKind`), y its variant, z
    /// the second's kind, w its variant.
    var shapeKinds = SIMD4<Float>.zero
    /// x, y: the two shapes' weights times the formations' pull, z: the shapes' radius in world
    /// units, w: the Shape Share, the share of the particles, by identity, that take a place.
    var shapeWeights = SIMD4<Float>.zero
    /// x: the shapes' phase in radians, y: the twist, z: the pump, 0 to 1, w: the spin in radians.
    var shapeParams = SIMD4<Float>.zero
    /// x: how much of its separation a particle held to a shape gives up, 0 to 1; y, z: what the
    /// light of a particle on the first and on the second shape is multiplied by at full weight;
    /// w: the shapes' weight, up to 1, which brings in that light and the shading that gives a
    /// held particle's light depth, 0 for none.
    var shapeLook = SIMD4<Float>(0, 1, 1, 0)
    /// xyz: the way the light that shades a held particle comes from, unit length, off the
    /// camera's axis; w: the Formation Light value (ADR 0298), how far the older formations are
    /// lit by it, 0 for their old light.
    var shapeLight = SIMD4<Float>.zero
    /// The audio-reactive shapes (ADR 0260, wave 2), all 0 while none is up: x the nova's
    /// shell, 0 to 1, y the flows' speed in shape radii a second, z the streams' share of the
    /// held particles, w the low band, eased.
    var shapeExtra = SIMD4<Float>.zero
    /// The 16 live bands, eased, for the spectrum landscape.
    var shapeBands = (SIMD4<Float>.zero, SIMD4<Float>.zero, SIMD4<Float>.zero, SIMD4<Float>.zero)
    /// The six sub-flocks' centers: xyz in shape radii, w their radius in shape radii.
    var shapeCenters = (
        SIMD4<Float>.zero, SIMD4<Float>.zero, SIMD4<Float>.zero, SIMD4<Float>.zero,
        SIMD4<Float>.zero, SIMD4<Float>.zero
    )
    /// The shapes' organic treatment (ADR 0276), `ShapeOrganic.Frame`'s seven vectors: all 0
    /// leaves the shapes as they were.
    var organicA = SIMD4<Float>.zero
    var organicB = SIMD4<Float>.zero
    var organicC = SIMD4<Float>.zero
    var organicD = SIMD4<Float>.zero
    var organicE = SIMD4<Float>.zero
    var organicF = SIMD4<Float>.zero
    var organicG = SIMD4<Float>.zero
    /// The flock as a body (ADR 0276's body amendment): x how soft its bound is, 0 for the
    /// hard wall at `reach.x` to 1 (`FormBody.Frame.softness`); y, z the aim the frame is
    /// shifted by, in frame halves, which `viewProjection` holds; w how much of the bound's
    /// band applies (`FormBody.Frame.band` times Edge Band, ADR 0346).
    var body = SIMD4<Float>.zero
    /// The flock's parts (`FormBody.centers`): xyz each part's center in world units; w of the
    /// first how far apart they are, of the second how many, of the third each part's bound's
    /// radius in the whole flock's.
    var parts = (SIMD4<Float>.zero, SIMD4<Float>.zero, SIMD4<Float>.zero)
    /// A mingle between two looks (ADR 0281, `LookMingle`): x the blend's share, y 1 while one
    /// runs, z the particles' clock of sides in turns, w the new look's shape code, -1 for none.
    var mingle = SIMD4<Float>(0, 0, 0, -1)
    /// Each side's forces against the blend's: x pace, y spin, z flow, w attraction.
    var mingleFrom = SIMD4<Float>(repeating: 1)
    var mingleTo = SIMD4<Float>(repeating: 1)
    /// Each side's formations' pulls against the blend's: x sheets, y lattice, z rings, w
    /// columns.
    var formFrom = SIMD4<Float>(repeating: 1)
    var formTo = SIMD4<Float>(repeating: 1)
    /// x, y: the old and the new side's shapes' weight against the blend's, z: how far the
    /// formations' and shapes' pulls give now, w how long a particle's change of side takes,
    /// as a share of its side's cycle.
    var mingleShapes = SIMD4<Float>(1, 1, 0, 0.12)
    /// A form and its field as one body (ADR 0282): x the Form and Field lever, 0 for the old
    /// picture exactly; y the music's level, 0 to 1; z the older formations' turn about their
    /// axis, in radians, and w their showing's number (`FormationMeasures`).
    var oneBody = SIMD4<Float>.zero
    /// The fountain's jets (ADR 0283): x how far they have grown, 0 to 1; y the seconds since
    /// the last kick; z the showing's balance between its sides; and its drawn power,
    /// collimation, lobe and disc (`FountainJets.Draw`).
    var fountain = SIMD3<Float>.zero
    var fountainShape = SIMD4<Float>.zero
    /// The older formations' measures under the lever (`FormationMeasures.Eased.shown`): x the
    /// lattice's split, y the unevenness, z the stiffness, w the rings' circulation.
    var formMeasures = SIMD4<Float>(1.0 / 3, 0, 1, 0.15)
    /// The kick's waves (ADR 0286, `FlockWaveShaders.uniform`): for each, its start and its
    /// front's radius, then how far it carries what it passes, its width, light and speed; 0 for
    /// none.
    typealias KickWaves = (
        SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>,
        SIMD4<Float>, SIMD4<Float>
    )
    var kickWaves: KickWaves = (.zero, .zero, .zero, .zero, .zero, .zero, .zero, .zero)
    /// The kick's pushes in the steer pass (ADR 0292, `KickPush`): x the waves' push, y the
    /// thump's acceleration out from the center per unit of distance, z the speed it adds per
    /// unit of distance, w the share of what they add that may pass the top speed.
    var kick = SIMD4<Float>.zero
    /// The fountain jet's body under the panel's levers (ADR 0290, `ShapeMusic.Frame.jetBody`
    /// and `jetBend`): x the entrainment, y the girth less 1, z the churn, w the billow; and x
    /// the kink, y the bend, z the bend's way, w the kink's waves. With the first four and the
    /// kink and bend 0 the jet is ADR 0287's exactly.
    var fountainBody = SIMD4<Float>.zero
    var fountainBend = SIMD4<Float>.zero
    /// A terrain's plate bent in 3D (ADR 0289, `ShapeOrganic.Frame.bend`) under the panel's
    /// levers: x the angle its diameter turns through, y the way across the plate it bends, z
    /// the saddle or bowl, w the twist; at x and w 0 the plate is flat, as before.
    var terrainBend = SIMD4<Float>.zero
    /// The wave terrain's waves (`TerrainBend.waves`): what their old height (x) and their
    /// count across the plate (y) are multiplied by, 1 for the old waves bit for bit; z how far
    /// the song's pulls take the terrains' particles off their rings (ADR 0293), 0 for none.
    var terrainWave = TerrainBend.restWaves
    /// How firmly the lattice and the columns hold (`FormationMeasures.Eased.firmness`, ADR
    /// 0291): x the showing's structure, y and z the drag across the lattice's lines and
    /// across the columns, per second, w the share of the flock's density pull given up. All 0
    /// leaves them as they were.
    var formFirm = SIMD4<Float>.zero
    /// How the lattice's lines bend (`FormationMeasures.Eased.bend`, ADR 0388): x how far, in
    /// spacings, y how fast the bend drifts; zw unused. x at 0 leaves the lines as they were.
    var formBend = SIMD4<Float>.zero
    /// The soft speed limits (ADR 0294, `FlockSpeedShaders`), read only with them on: x the
    /// knee, as a share of the top speed; y what the steering forces are multiplied by; z the panel's top speed, which a force's part along
    /// the velocity is scaled against; w the factor a scatter raised the top speed by.
    var softSpeed = SIMD4<Float>(0.7, 0, 0, 0)
    /// The melody's path (99v-c, `FlockPathShaders`): xyz its point, w its weight under the
    /// panel's Melody path, 0 for none.
    var melodyPath = SIMD4<Float>.zero
    /// A showing's proportions (ADR 0302, `ShapeOrganic.Frame.form`) under the Shape
    /// Proportions lever: x the torus knot's core radius or the Möbius strip's ring (ADR 0304)
    /// and y the knot's tube or the strip's width, each as a share of
    /// the old less 1; z the attractor's ρ less 28 and w its σ less 10 (ADR 0303). All 0 is
    /// the old shape exactly.
    var shapeForm = SIMD4<Float>.zero
    /// The snare's throw (ADR 0370, `SnareThrow.uniform`): x the acceleration a particle of
    /// strength 1 takes along its way, y the speed it has been given that may pass the top
    /// speed, z its light, w the share of that speed that may pass; all 0 for none.
    var snare = SIMD4<Float>.zero
    /// xyz: the way the snare throws in the camera's plane, signed (ADR 0430); w: the throw's
    /// number, which picks its band and each particle's strength.
    var snareWay = SIMD4<Float>.zero
    /// xyz: the axis the throw fans out along from the middle, across its way in the camera's
    /// plane; w: its spread, 0 to 1 (ADR 0430).
    var snareAxis = SIMD4<Float>.zero
    /// The flock's whole-body pulse: x the build's pull toward `lift` and y its turn about
    /// the line of sight (ADR 0325, `BuildRise`), 0 for none; z how far the body and what is
    /// round it mingle (ADR 0604, `FuzzHome`), 0 for none; w unused.
    var pulse = SIMD4<Float>.zero
    /// The hat's sparkle (ADR 0326, `HatSparkle.uniform`): x the acceleration along a jolted
    /// particle's own way, y which share it jolts, z its light, w the speed it adds past the
    /// top speed; all 0 for none.
    var hat = SIMD4<Float>.zero
    /// The build's release at a drop (ADR 0325, 0387, `BuildRise.release`): x the push a
    /// particle of strength 1 takes along its own way out from `lift`, y the speed it may add
    /// past the top speed, z the distance from the bound's centre its shell starts at
    /// (`ReleaseShell`), 0 for the whole body, w the release's number; 0 for none.
    var release = SIMD4<Float>.zero
    /// xyz: the center the build's rise gathers the flock to and the release throws it from,
    /// climbing along the camera's up (ADR 0325, `BuildRise.center`); w: the drops' releases
    /// started, which picks the gather's strengths (ADR 0392).
    var lift = SIMD4<Float>.zero
    /// The beat's breath (ADR 0357, `PulseBreath.uniform`): x the acceleration out from the
    /// center per unit of distance, y the swell's rate per unit of distance, for the speed it
    /// adds past the top speed; z and w the same for a quick pulse's lumps (`pulseOut`);
    /// all 0 for none.
    var breath = SIMD4<Float>.zero
    /// The thrown body (ADR 0334, `ThrownBody.uniform`): xyz the bound's centre, w its squash
    /// along the way to it, 1 for none; (0, 0, 0, 1) is the old bound exactly.
    var thrown = SIMD4<Float>(0, 0, 0, 1)
    /// xyz: the thrown body's centre's acceleration, which every particle takes; w: its speed,
    /// of which the kick's allowance may pass the top speed; 0 for none.
    var thrownPull = SIMD4<Float>.zero
    /// The voice's figure (99w4b, `FlockVoiceShaders`): xyz its point, w its weight under the
    /// panel's Voice figure, 0 for none.
    var voice = SIMD4<Float>.zero
    /// x the figure's ball radius, swollen by the syllables; y its shimmer, the share its
    /// places breathe by; z unused; w how far a voice's part leads.
    var voiceShape = SIMD4<Float>.zero
    /// The stereo sides (ADR 0322, `FlockStereoShaders`): xyz the camera's right, w the push
    /// at a pan of 1 under the panel's Stereo pulls the sides; all 0 for none.
    var stereoSides = SIMD4<Float>.zero
    /// xyz each band group's pan, low first; w the push that moves the sides apart.
    var stereoPan = SIMD4<Float>.zero
    /// The stereo image shown (ADR 0444, `StereoSideShaders`): xyz the camera's right, w the
    /// sides' hue turn; all 0 for none.
    var stereoSide = SIMD4<Float>.zero
    /// x the left side's light and y the right's, z the hat's and w the snare's lean to their
    /// side along the camera's right; all 0 for none.
    var stereoLight = SIMD4<Float>.zero
    /// The nova's body as forces (ADR 0350): x its core and y its lobes' reach over their rest
    /// less 1, z its lobing less its rest's, each times Shape Proportions; w the burst's throw
    /// times Nova Burst; all 0 while no nova is up.
    var nova = SIMD4<Float>.zero
    /// Fine structure at high counts (ADR 0416, `FineStructure.uniform`): x the share of their
    /// jitter the particles keep, y what the formations' pull is multiplied by; z the free
    /// looks' filaments' pull (ADR 0425, `FreeFilaments.uniform`), under 0 for as strong a pull
    /// toward a field that has turned (ADR 0520), and w how many times over it has
    /// (`SwarmPhysics.Frame.filamentTurn`); (1, 1, 0, 0) for none.
    var fine = SIMD4<Float>(1, 1, 0, 0)
    /// The focal shell's band (ADR 0417, `FocalShell.band`): x its strength, y its middle's
    /// depth from the eye, z its deviation, w the gain that keeps the total light; 0 for none.
    var focal = SIMD4<Float>.zero
    /// The swimmers (ADR 0433, `FlockRenderer.encodeSwimmers`): x the share of the flock
    /// released, by each particle's own number; y the push along a shot swimmer's own way, z
    /// the shoot-off's number with its share of places as the fraction, w the speed it lifts
    /// the top by (`SwimShoot.lanes`); all 0 for none, which the steer pass skips.
    var swim = SIMD4<Float>.zero
    /// The paused flock's balance the swimmers step under: x the separation, y the settling
    /// density, z the flow's scale and w its speed, each a whole spread's.
    var swimFlock = SIMD4<Float>.zero
    /// Trails on a few particles only (ADR 0434, `FlockTracerShaders.uniform`): x the share of
    /// the flock that are tracers, y the frames the rest's streaks span at most, z how many
    /// times longer a tracer's streak is, w how many times its light its line carries;
    /// (1, 0, 1, 1), every particle a tracer, draws each streak as before.
    var tracers = SIMD4<Float>(1, 0, 1, 1)
    /// The kick's throw (`KickThrow.uniform`): x the acceleration a particle of strength 1
    /// takes along its own way, y the speed it has been given, w the throw's number; all 0
    /// with no throw.
    var kickThrow = SIMD4<Float>.zero
    /// What the swimmers feel of the body (ADR 0440, `SwimmerFeel`): x the coupling, the
    /// panel's Swimmers feel the body; y, z and w the snare's throw of the swimmers
    /// (`SwimThrow.lanes`); all 0 for none, which leaves the swimmers' step as ADR 0433's.
    var swimFeel = SIMD4<Float>.zero
    /// What each of `notes` does to the form (ADR 0441, `PianoFormShaders.lanes`): its kind
    /// times 4 plus the seconds since its note, 0 to `PianoForm.oldest`; a kind of 0 is the
    /// glint.
    var noteAnswers = SIMD4<Float>.zero
    /// The part of the body the snare's throw takes (ADR 0442, `SnarePartMask.lane`): x the
    /// kind, y the share, z the threshold it sets; all 0 for the whole body, the throw before.
    var snarePart = SIMD4<Float>.zero
    /// The travelling kick (ADR 0445, `KickTravel.uniform`): x Hits Travel's share, y the
    /// front's speed in radii a second, z the latest throw's number, w the light at the front;
    /// all 0 for a kick thrown at once, which the steer pass takes from `kickThrow`.
    var kickTravel = SIMD4<Float>.zero
    /// Each of the travelling kick's two slots: its age by the end of the step and its most
    /// speed, 0 for a slot not running.
    var kickRuns = SIMD4<Float>.zero
    /// Which of the travelling kick's slots carries each of `kickWaves`, -1 for none
    /// (`KickTravel.waveSlots`); the wave a slot carries passes each particle with its front.
    var kickFront = SIMD4<Float>(repeating: -1)
    /// The lattice's and the columns' strands and the rings' stack: x Strand Length
    /// (`StrandLength`), y Ring Spread; 0 leaves them as they were. z a tracer showing's tint
    /// and w its hue, -1 for white (ADR 0500, `FlockTracerShaders.tint`); 0 for none.
    var lines = SIMD4<Float>.zero
    /// The flock's hold on itself (item 27, slice 2, `SelfHeld.uniform`): x Self-held's share,
    /// which the bound gives way by, y the level of the hold's field the steer pass reads;
    /// all 0 for the bound alone, as before.
    var selfHold = SIMD4<Float>.zero
    /// A spike, Local Order: x what the noise gains with the order around a particle, signed;
    /// 0 leaves the noise alone. y Flock Order, for the order against the flow
    /// (`FlockOrderShaders`), 0 off. zw unused.
    var localOrder = SIMD4<Float>.zero
    /// The populations (ADR 0457, `PopulationLanes`): x their share, 0 for the species as
    /// before; the hits' and light's multipliers a species, xyz; the species' rows, which the
    /// species' field reads in place of the chase matrix while the share is above 0.
    var population = SIMD4<Float>.zero
    var populationHit = SIMD4<Float>.zero
    var populationLight = SIMD4<Float>.zero
    var populationRows = (SIMD4<Float>.zero, SIMD4<Float>.zero, SIMD4<Float>.zero)
    /// Each species' centre, xyz, and its pull there, w (`Populations.Places`).
    var populationAt = (SIMD4<Float>.zero, SIMD4<Float>.zero, SIMD4<Float>.zero)
    /// The flash that travels (ADR 0460, `FlashField.uniform`): x the directed level, y the
    /// cells a second, z the seed's stage, w the flash's size; `flashOrigin` xyz the hit's
    /// place, w 1 when the field starts from nothing, plus 2 for a note's. All 0 for no flash,
    /// which runs nothing.
    var flash = SIMD4<Float>.zero
    var flashOrigin = SIMD4<Float>.zero
    /// The bound's outline (`BoundOutlineShaders.uniforms`): the long axis and the amount; the
    /// stretch, the lobes' depth, the band a slow flock gets and how far the short axes keep the
    /// sphere's radius; the lobes' phases. All 0 for
    /// the sphere, as before.
    var outline = SIMD4<Float>.zero
    var outlineShape = SIMD4<Float>.zero
    var outlineLobes = SIMD4<Float>.zero
    /// Swimmers Join (ADR 0464, `SwimmerJoin`): x how hard the swimmers are drawn onto the
    /// body's dense parts and carried by them; 0 for none, which leaves their step as ADR
    /// 0440's. y the play's seed their shapes are drawn from (`SwimmerShape`). zw unused.
    var swimJoin = SIMD4<Float>.zero
    /// Density Drag (ADR 0477, `DensityDrag`): x the directed lever, how far each particle's
    /// speeds follow the density round it; 0 leaves them as they were. y and z: what a hit under
    /// Slow Body gives the top speed and the force scale back (`BodyPace.given`), as shares of
    /// each past 1, 0 for none. w: one over the last step's seconds while particles run slower than
    /// their velocities (ADR 0547), so they are drawn at the speed they move; 0 for none.
    var densityDrag = SIMD4<Float>.zero
    /// The escape field (ADR 0493, `EscapeStrandShaders`): the weight, the noise's threshold,
    /// the headroom over it and the noise's scale; the side's way and the reach past the edge
    /// in body radii; the drift and the noise's seed. All 0 for none, which the steer pass
    /// skips. The rest are a composition's growth (ADR 0525, `BodyGrowthShaders.encode`).
    var strands = (
        SIMD4<Float>.zero, SIMD4<Float>.zero, SIMD4<Float>.zero, SIMD4<Float>.zero,
        SIMD4<Float>.zero, SIMD4<Float>.zero, SIMD4<Float>.zero, SIMD4<Float>.zero
    )
    /// Edge Patches (ADR 0491, `EdgePatchShaders.uniforms`): x the lever, y each cap's edge, z
    /// the mask's least, w the warp's phase; the caps' centres and strengths. All 0 for a hit
    /// that pushes the whole outline, as before.
    var edgePatch = SIMD4<Float>.zero
    var edgePatchWays = (SIMD4<Float>.zero, SIMD4<Float>.zero, SIMD4<Float>.zero, SIMD4<Float>.zero)
    /// A mingle in patches (ADR 0495, `MinglePatchShaders`): x the weight, y the noise's scale
    /// in 1/u, z how far dense places go first, w how far it runs strand by strand (ADR 0553);
    /// the noise's drift, and in its w how far `FormSpreadField`'s order stands in for the noise (ADR
    /// 0639). All 0 for one share over the body, as before.
    var minglePatch = (SIMD4<Float>.zero, SIMD4<Float>.zero)
    typealias StrandWalk = (
        SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>
    )
    /// The strands' walk (ADR 0575, `LineStrands`): the steps each of their eight groups has taken;
    /// x the spring that carries a strand's particles as it glides, 0 for no walk, y the share of
    /// their places kept, z the least of it a ring's strand feels, w unused; and each group's steps a second now.
    var strandWalk: StrandWalk = (.zero, .zero, .zero, .zero, .zero)
    /// Swimmers in music (ADR 0497, `SwimmerMusic`): x the share of the body's flow and
    /// circulation the swimmers take, y the share of the drums' pushes. All 0 for
    /// none, which leaves the swimmers' step as ADR 0464's.
    /// z is the whole flock's: the share of the push of the kick's waves and the shocks that a
    /// strike gave already (`HitStrike`). w unused.
    var swimMusic = SIMD4<Float>.zero
    /// Rift punches (ADR 0499, `RiftPunchShaders.uniforms`): x the lever, which drops the
    /// piano's glint and punch pushes from the steer, y the tearing noise's cells per unit, z
    /// 1 while a note's light is a chain's (ADR 0460), which drops it from the steer;
    /// four lanes for each of the four rifts. All 0 for the piano's pushes, as before.
    var riftPunch = SIMD4<Float>.zero
    typealias Rifts = (
        SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>,
        SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>,
        SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>
    )
    var rifts: Rifts = (
        .zero, .zero, .zero, .zero, .zero, .zero, .zero, .zero, .zero, .zero, .zero, .zero,
        .zero, .zero, .zero, .zero
    )
    /// The wide canvas (ADR 0538, `WideCanvasShaders.encode`), which only its own kernels read.
    /// All 0 for none.
    var wide = (
        SIMD4<Float>.zero, SIMD4<Float>.zero, SIMD4<Float>.zero, SIMD4<Float>.zero,
        SIMD4<Float>.zero
    )
    /// The world past the old edge (ADR 0573, `LargerWorldGrid`): x its weight, y the share of the
    /// particles that may leave that may be out now. All 0 for none, which leaves the steer alone.
    var world = SIMD4<Float>.zero
    /// What the music does outside the body (`BackgroundAnswerShaders.encode`): the first two a
    /// leading kick (ADR 0601), the others the part followed there (ADR 0602). All 0 for nothing.
    var roam = (
        SIMD4<Float>.zero, SIMD4<Float>.zero, SIMD4<Float>.zero, SIMD4<Float>.zero
    )
    /// The track's scheme (ADR 0567): the dominant with how far the scheme takes the colors, 0 for
    /// not at all; the support and the accent, each with its share of the flock; the deep tone and
    /// the color on the way; then the cool and warm ends that tone a body, and the low and high
    /// ends of the density ramp, which without a scheme are blue and orange, and violet and orange.
    /// The w of the fourth to the seventh: the dominant's, the support's, the accent's and the
    /// way's hues. The w of the density ramp's low end: the light a toned body's cool side keeps;
    /// of its high end: how far opposed colors show through the tone. The x of the last: how far
    /// the colors run round the whole wheel.
    typealias Scheme = (
        SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>,
        SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>
    )
    var scheme: Scheme = (
        .zero, .zero, .zero, .zero, .zero, SIMD4(0.25, 0.5, 1, 0), SIMD4(1, 0.52, 0.2, 0),
        SIMD4(0.45, 0.2, 1, 1), SIMD4(1, 0.5, 0.1, 0),
        .zero
    )
    /// The one body of spoken word (ADR 0598, `SpokenBodyShaders`): half its height, its radius, how
    /// far it bows and how far the words have run up it; then its lean, their stir and its amount.
    /// All 0 for none.
    var spoken = (SIMD4<Float>.zero, SIMD4<Float>.zero)
    /// The middle of a voice's part and half its reach, which the light stays with (ADR 0599);
    /// in the first's w, how far past the grid's edge its puffs may go (ADR 0609).
    var voiceLit = (SIMD4<Float>.zero, SIMD4<Float>.zero)
}
