/// What reads a parameter's value as a float: the panel's values, or those values with the
/// director's over them for one frame.
package protocol TuningReading {
    func float(_ tune: Tune) -> Float
}

extension TuningValues: TuningReading {}

/// What the director gives the renderer for one frame (ADR 0246): the values it moves, around
/// the panel's, as plain floats, so a hue or a camera moves smoothly instead of in the
/// parameter's steps; the light, whiteness and the signs of the orbs' spin and the flow; and
/// the events to start this frame. Plain stored floats, so making one allocates nothing.
package struct Direction: Equatable {
    package var spread: Float
    package var topSpeed: Float
    package var lowestSpeed: Float
    /// What the steering forces are multiplied by with soft limits on (ADR 0294).
    package var forceScale: Float
    /// What a hit gives the particles it moves back of the cut Slow Body made (plan item 29,
    /// `BodyPace.given`): the top speed's and the force scale's, each as a share past 1.
    /// 0 with the soft limits off, whose clamp has none.
    package var accentPace = SIMD2<Float>.zero
    package var speedSpread: Float
    package var flowSpeed: Float
    package var pathSpeed: Float
    package var orbAttraction: Float
    package var orbSpin: Float
    package var flowStrength: Float
    package var flowScale: Float
    package var streakFrames: Float
    /// The share of the flock that are tracers (ADR 0434, `Tracers.share`).
    var tracers: Float
    package var cameraDistance: Float
    package var fieldOfView: Float
    package var orbitSpeed: Float
    /// 0 up to 1, around the wheel.
    package var baseHue: Float
    package var hueBand: Float
    /// The hue's free share, `HueLead.free`: the renderer's swing of the hue by the band acts
    /// by it, so a hue a lead owns holds and the swing comes back as the lead lets go.
    var hueFree: Float = 1
    package var hueStep: Float
    package var saturation: Float
    package var whiteHot: Float
    package var heat: Float
    /// The panel's Trails End at Speed and Tails Fade when Full, which the ambience's scales
    /// multiply for the live markers (ADR 0257).
    package var trailSpeed: Float
    package var tailFade: Float
    /// The swarm's physics values the director moves (ADR 0259).
    package var swarmJitter: Float
    package var slimeTrails: Float
    package var cellEscape: Float
    package var cellExplode: Float
    package var planetGravity: Float
    package var excitationWaves: Float
    package var speciesLife: Float
    /// Local Order, the panel's but under Flock Order, where the mood moves it (ADR 0469).
    package var localOrder: Float
    /// The orbs the look asks for, which `Orbs` fades to rather than taking at once, so it
    /// isn't one of the values the panel's markers follow.
    package var orbCount: Float
    /// Each band group's lean toward the side it is panned to, low first, -1 to 1 (ADR 0320).
    package var stereoPan = SIMD3<Float>.zero
    /// The stereo image the sides' force reads (ADR 0322): xyz each band group's pan, w the
    /// width over a usual master's, eased, scaled by the panel's Stereo pulls the sides.
    package var stereoSides = SIMD4<Float>.zero
    /// The stereo image shown (ADR 0444): x the left side's light and y the right's, z the
    /// hat's and w the snare's lean to their side along the camera's right, each scaled by
    /// its lever; all 0 for none.
    package var stereoLight = SIMD4<Float>.zero
    /// The sides' hue turn each way, in radians, the right side's way positive; 0 for one hue.
    package var stereoTone: Float = 0
    /// The director's orchestrated values for the remaining musical, orb, spread, and event
    /// parameters (ADR 0267).
    var orchestrated = ParameterOrchestrator.Values()
    /// The look (ADR 0248).
    package var look = LookFrame()
    /// A long change of look's two looks in one flock (ADR 0281).
    package var mingle = LookMingle.none
    /// The slow forces, trails and tracers (ADR 0248, 99i3).
    package var ambience = Ambience.Frame()
    /// The field takeover's weight, kind and beat-locked excitement (ADR 0257).
    package var field = FieldTakeover.Frame()
    /// The swarm's physics by the kind of part, and a macro-event's shape (ADR 0259).
    package var swarm = SwarmPhysics.Frame.neutral
    package var macro = MacroEvents.Frame.none
    /// The camera's cut and push, and the melody palette's hue, 0 to 1 (ADR 0250).
    package var camera = CameraCuts.Frame()
    package var melodyHue: Float = 0
    /// The shape library's phase, twist, pump and spin (ADR 0260).
    package var shapeParams = SIMD4<Float>.zero
    /// The audio-reactive shapes' nova, flows, streams, bands and sub-flocks (ADR 0260).
    package var shapeMusic = ShapeMusic.Frame()
    /// The shapes' organic treatment (ADR 0276).
    package var shapeOrganic = ShapeOrganic.Frame.legacy
    /// Where the form sits in the frame (ADR 0276's body amendment).
    package var body = FormBody.Frame.neutral
    /// How far the camera frames a drop's compression on the flock's measured reach, 0 to 1
    /// (`CameraFloor.framed`), and where in the frame it puts the mass, in frame halves across
    /// and up (ADR 0249).
    package var compression: Float = 0
    var compressionAim = SIMD2<Float>.zero
    /// The key, timbre and layers' color (ADR 0258).
    package var color = Colorist.Frame.neutral
    /// The track's colors, nil for none, and how far they take the palettes' (ADR 0567).
    package var scheme: ColorScheme?
    package var schemeShare: Float = 0
    /// How the particles hand its colors on (ADR 0588).
    package var pigments = Pigments.Frame.none
    /// The tempers they hand on, and how much of the flock may leave the body by them (ADR 0629).
    package var tempers = Tempers.Frame()
    /// A piano's struck notes as glints (ADR 0253): four of x and y, -1 to 1 across and up
    /// the frame, and light, 0 for none, then 0.
    package var glints = SIMD16<Float>.zero
    /// What each glint's note does to the form (ADR 0441): each lane's kind and its age.
    package var pianoLanes = PianoForm.Lanes.glints
    /// What the particles' brightness is multiplied by.
    package var light: Float = 1
    /// How far toward white every particle goes, crowded or not.
    package var whiteness: Float = 0
    /// What the orbs' spin and the flow's speed are multiplied by, -1 to 1: a flip eases
    /// through 0.
    package var spin: Float = 1
    package var flow: Float = 1
    /// The sizes of a burst, a comet and a shock at the low orb to start this frame, 0 for
    /// none.
    package var burst: Float = 0
    package var comet: Float = 0
    package var shock: Float = 0
    /// The size of a kick wave to start this frame, 0 for none (ADR 0286).
    package var kickWave: Float = 0
    /// How that kick travels through the body (ADR 0445), `.none` for at once.
    package var hitTravel = HitTravel.Frame.none
    /// The flash that travels (ADR 0460), `.none` for no flash.
    package var flash = FlashTravel.Frame.none
    /// How much the flock holds itself in place of the bound (item 27, slice 2).
    package var selfHold = SelfHold.Frame.none
    /// The species as the map's layers (ADR 0457), `.none` for the species as before.
    package var populations = Populations.Frame.none
    /// The size of a bass return's answer starting this frame, 0 for none (ADR 0437).
    package var bassReturn: Float = 0
    /// What the kick's throw is multiplied by, 1 but for the beats after a bass return.
    package var kickThrowLift: Float = 1
    /// The melody's path (99v-c, `MelodyPath`): xyz its point in the flock's radii, w its
    /// weight before the panel's Melody path, 0 for none.
    package var melodyPath = SIMD4<Float>.zero
    /// Whether an acid line holds the path (`AcidRise`): its weight is then Acid Rise's
    /// already, and the panel's Melody path doesn't scale it.
    package var acidPath = false
    /// The voice's figure (99w4b, `VoiceFigure`): xyz its point in the flock's radii, w its
    /// weight before the panel's Voice figure, 0 with no voice sure.
    package var voice = SIMD4<Float>.zero
    /// The voice's syllable swell and vibrato shimmer, each 0 to 1.
    package var voiceShape = SIMD2<Float>.zero
    /// How far a voice's part leads, 0 to 1, which the light round it falls by (ADR 0599).
    package var voiceLead: Float = 0
    /// The size of a snare's sweep to start this frame, signed by the way it goes, 0 for none
    /// (ADR 0296).
    package var snareTwist: Float = 0
    /// The way of the last snare's sweep, x along the camera's right and y its up, a unit
    /// that `snareTwist`'s sign turns; and the look's spray it was drawn from (ADR 0430).
    package var snareWay = SIMD2<Float>(1, 0)
    package var snareSpray = SnareSpray.Draw.sides
    /// How much of the body the snare's throw takes (ADR 0442), the whole unless the look's
    /// draw and Snare Parts give a part.
    package var snarePart = SnareParts.Part.whole
    /// The swimmers (ADR 0433): the share of the flock released to the paused balance, eased,
    /// what the body's drum answers were scaled by, and a shoot-off to start this frame.
    package var swimmers = Swimmers.Frame.none
    /// The size of a hat's sparkle to start this frame, 0 for none (ADR 0326).
    package var hatSparkle: Float = 0
    /// The share of its light a sparkle started this frame keeps, by the track's hardness: 1
    /// on a hard track, `HeardHat.softShare` on one that is not (ADR 0403).
    package var hatSparkleLight: Float = 1
    /// The focal shell's band (ADR 0417): how much, where and how wide.
    package var focal = FocalShell.Frame.none
    /// The pulse's breath (ADR 0327): x its size, 0 for none; y the breath's phase, 0 up to 1,
    /// over the pulse's period, on a fast clock a few beats at least (ADR 0380, ADR 0429); z
    /// the beat's length in seconds; w the period's depth, 1 at a beat or the fold.
    package var breath = SIMD4<Float>.zero
    /// The lumps a quick pulse swells near the body's middle (`PulseAnswer`): x their size, 0 for
    /// none; y where in their swell they are, 0 up to 1.
    package var pulseLumps = SIMD2<Float>.zero
    /// What answers the analysis's readings (ADR 0465), for the panel's markers: x Pulse
    /// Answer's share now, 0 outside a sure pulse stretch; y Acid Rise's rise.
    var answers = SIMD2<Float>.zero
    /// Swell Answer's share now (ADR 0468), for the panel's marker.
    var swell: Float = 0
    /// Space Answer's share now (ADR 0471), -1 dry to 1 wet, 0 for none.
    var space: Float = 0
    /// How far a reading has what it moves from its middle (`DrawnWiring`), 0 to 1.
    var wiring: Float = 0
    /// Crash Answer's share now (ADR 0471), the crash's or the cymbal swell's, the larger.
    var crash: Float = 0
    /// Moment Answer's share now (ADR 0473), its largest answer to the map's moments.
    var moment: Float = 0
    /// Rhythm Answer's share now (ADR 0474), 0 in a part of four on the floor or straight.
    var rhythm: Float = 0
    /// Turn Answer's share now (ADR 0472), a thin-out's.
    var sectionTurn: Float = 0
    /// How far the furthest of the scene's pressures stands from its middle, 0 to 1
    /// (`ScenePressures`).
    var pressed: Float = 0
    /// Tom and Clap Answer's share now (ADR 0475), its last tom's or clap's, fading.
    var tomClap: Float = 0
    /// Arc Answer's share now (ADR 0476), its largest lean.
    var arcShare: Float = 0
    /// Entrance Answer's share now (ADR 0479), an instrument's lead's or a crowd's.
    var instrumentEntrance: Float = 0
    /// How much the budget of answers holds back now (ADR 0482), 0 in an intense part.
    var budget: Float = 0
    /// How far the edge is held hard now (ADR 0484), 0 outside a hard part's hold.
    var edgeHold: Float = 0
    /// The drums' verbs' largest lasting answer now (ADR 0487), 0 with none.
    var drumVerbs: Float = 0
    /// How far the showing is a swimmer showing now (ADR 0488), 0 for none.
    var swimmerShowing: Float = 0
    /// The body dividing now (ADR 0509), none at Cell Split 0.
    package var cellSplit = CellSplit.Frame()
    /// The stream down the rings' axis now (ADR 0511), none at Cannon 0.
    package var cannon = Cannon.Frame()
    /// The unseen faces particles settle on now (ADR 0514), none at Hard Forms 0.
    package var hardForms = HardForms.Frame()
    /// The chain of detonations now (ADR 0540), none at Chain Detonation 0.
    package var detonation = Detonation.Frame()
    /// What a drop does to the flock now (ADR 0543), none at Drops Act on Look 0.
    package var dropAct = DropActs.Frame()
    /// The spin the flock carries now (ADR 0546), none at Momentum 0.
    package var momentum = MomentumFrame()
    /// What a swell's sound does to the flock now (ADR 0550), none at its two levers' 0.
    package var swellSound = SwellSoundFrame()
    /// What hits have left in the flock (ADR 0551), none at Shape Memory 0.
    package var shapeMemory = ShapeMemoryFrame()
    /// The body thrown at an unseen surface now (ADR 0562), none at Slam 0.
    package var slam = Slam.Frame()
    /// The collision, the snap or the flyby that has the flock now (ADRs 0566, 0577), none at their levers' 0.
    package var staged = StagedImpact.Frame()
    /// What the unseen predator the flocks dart from lives on (ADR 0636), none at Shoaling 0.
    package var shoal = Shoaling.Frame()
    /// What the particles hear of the music's parts and the pushes they answer by it (ADR 0640), none at
    /// Listening Areas 0.
    package var listening = Listening.Frame()
    /// What the turning of the quiet flocks lives on (ADR 0642), none at Circling Flocks 0.
    package var circling = Circling.Frame()
    /// How far the flocks that have parted from the body glow by the light they carry (ADR 0647), 0 to 1:
    /// 0 at Carried Light 0 and with none out.
    package var carriedLight: Float = 0
    /// How a voice sings, along its part, and the room its rests make (ADR 0660), none at Sung Shape 0.
    package var voiceManner = VoiceManner.Frame()
    /// How much light those flocks catch as they turn (ADR 0661), 0 to 1: 0 at Turn Glint 0 and with none out.
    package var turnGlint: Float = 0
    /// Where this step's comet passes to one side of the body (ADR 0563), none for anywhere.
    package var cometAside = CometAside()
    /// How far the flock waits for its cycle's turn now (ADR 0545), at Wait for the Turn over 0.
    var turnWait: Float = 0
    /// How far a loud part's drums or its strain take the picture now, and how far a drop's run-up
    /// hardens the hits or its hush empties the picture (ADR 0556), each times its lever.
    var loudLead: Float = 0
    var dropRunUp: Float = 0
    /// The lumps of the body the bass's notes move now (ADR 0542), none at Bass Notes 0.
    package var bassNotes = BassNotes.Frame()
    /// The region of the flock caught now (ADR 0547), none at Catch and Release 0, and how far
    /// quiet music has the flock at rest (ADR 0548), none at Settle in Quiet 0.
    package var catching = CatchRelease.Frame()
    package var resting = QuietRest.Frame()
    /// The stillness spreading through the flock now (ADR 0589), none at Spreading Freeze 0.
    package var freeze = SpreadingFreeze.Frame()
    /// The streaks a catch's change of speed leaves (ADR 0589), none at Speed Trails 0.
    package var speedTrails = SpeedTrails.Frame()
    /// The line that moves the strands now (ADR 0554), none at Strands Follow a Line 0.
    package var lineStrands = LineStrands.Frame()
    /// The part of the flock that is the leading line's (ADR 0557), none at Lead Line 0.
    package var leadPart = LeadPart.Frame()
    /// What a voice's syllables let go of it (ADR 0609), none at Voice Figure 0.
    package var voicePuffs = VoicePuffs()
    /// The one body the flock is while someone speaks (ADR 0598), none at Spoken Word 0.
    package var spoken = SpokenWord.Frame()
    /// How far a composition holds the body off centre now (ADR 0523), 0 for none.
    var ikebana: Float = 0
    /// The break's density now (ADR 0489), times Break Intensity.
    var breakIntensity: Float = 0
    /// The strands escaping far out now (ADR 0490), each weight 0 for none.
    package var escapeStrands = EscapeStrands.Frame()
    /// What lives past the old edge now (ADR 0573), its weight 0 for nothing.
    package var largerWorld = LargerWorld.Frame()
    /// How much light a hard kick takes from the cells near it this step (ADR 0607), 0 for none.
    package var lightDrain: Float = 0
    /// The dark a drop's strobe starts this step, spreading as a kick's does: the place it starts
    /// round, in body radii, and how much light it takes, 0 for none.
    package var strobeDrain = SIMD4<Float>.zero
    /// How a view from far off goes on (ADR 0596), none at Camera Explore 0.
    var farView = FarView.Frame()
    /// The share of the edge a hit pushes now (ADR 0491), and the seed its patches are drawn
    /// from, new on each kick; both 0 at Edge Patches 0.
    package var edgePatches: Float = 0
    package var edgePatchSeed: UInt32 = 0
    /// The rifts a piano's or a lead's notes open now (ADR 0499), none at Rift Punches 0.
    package var riftPunches = RiftPunches.Frame()
    /// The tracers as the look now (ADR 0500), `share` 0 for none.
    package var tracerShowing = TracerShowing.Frame()
    /// The snare's barrage of comets now (ADR 0501), and this step's comet's path; none at
    /// Snare Barrage 0.
    package var snareBarrage = SnareBarrage.Frame()
    /// Whether the break is building (to 1) or falling away (to -1) now, eased (ADR 0501),
    /// times Break Intensity.
    var fillSlope: Float = 0
    /// Echo Answer's share now (ADR 0506), its last repeat's size, fading.
    var echo: Float = 0
    /// Grit Answer's share now (ADR 0512), -1 the track's cleanest to 1 its most distorted.
    var grit: Float = 0
    /// The pulse's period in beats (ADR 0429), which the breath, the director's low pulse on
    /// the grid and the light pump on a heard kick follow; for the snapshots and the tests.
    var pulsePeriod = 1
    /// The share of the light pump the renderer gives the beat (ADR 0429): 1 but on a kick
    /// heard off the pulse's period, where it is 0, or on its downbeat, the period's depth.
    package var pumpGate: Float = 1
    /// How far into its rise a build has the flock, 0 to 1, times Build Rise (ADR 0325).
    package var rise: Float = 0
    /// The build's release at a drop, 0 to 1, times Build Release: the rise it had reached,
    /// eased out over two beats (ADR 0325).
    package var release: Float = 0
    /// How deep into the body `release` goes: 1 the whole body, less only its outer shell, as
    /// a crash's does (ADR 0471). `letOut` sets both.
    package var releaseReach: Float = 1
    /// Whether `burst` starts its shock and scatter in the flock: not on a drop whose
    /// shockwave's front is its shock, nor on a morph's, whose form the scatter would throw
    /// apart (`DropMove`).
    package var burstShock = true
    /// What the onset shocks of the mids and highs are multiplied by: weak in a quiet part.
    package var shockScale: Float = 1
    /// How much of the Kick Hardness the low onset gets, from the intensity: about 1 at the
    /// most intense, nearly nothing in a quiet part.
    package var kick: Float = 1
    /// The most the beat's pump may raise the particles' light, over 1 (quality round 1): a
    /// third, which moves a quarter of the frame's light, in a main part, less as the music
    /// calms (`pumpMost(calm:)`).
    package var pumpMost: Float = Direction.mainPump
    /// The low onset the flock follows in place of the analysis's, nil for the analysis's:
    /// with the tempo locked and a kick heard, a pulse on each beat, since a real kick comes
    /// with a rolling bass whose onsets land all over the beat.
    package var lowOnset: Float?
    /// What fired this frame, for the readouts and the clip's timeline.
    package var event: Director.Event?

    /// The panel's values, unmoved.
    init(base: TuningValues) {
        spread = base.float(.spread)
        topSpeed = base.float(.topSpeed)
        lowestSpeed = base.float(.lowestSpeed)
        forceScale = base.float(.forceScale)
        speedSpread = base.float(.speedSpread)
        flowSpeed = base.float(.flowSpeed)
        pathSpeed = base.float(.pathSpeed)
        orbAttraction = base.float(.orbAttraction)
        orbSpin = base.float(.orbSpin)
        flowStrength = base.float(.flowStrength)
        flowScale = base.float(.flowScale)
        streakFrames = base.float(.streakFrames)
        tracers = base.float(.tracers)
        cameraDistance = base.float(.cameraDistance)
        fieldOfView = base.float(.fieldOfView)
        orbitSpeed = base.float(.orbitSpeed)
        baseHue = base.float(.baseHue)
        hueBand = base.float(.hueBand)
        hueStep = base.float(.hueStep)
        saturation = base.float(.saturation)
        whiteHot = base.float(.whiteHot)
        heat = base.float(.heat)
        trailSpeed = base.float(.trailSpeed)
        tailFade = base.float(.tailFade)
        // The edge's patches start at their usual share, as the director's first step gives it.
        edgePatches = base.float(.edgePatches) > 0 ? EdgePatches.share : 0
        ambience.trailShare = base.float(.slowTrails)
        ambience.trailSeconds = base.float(.slowTrailSeconds)
        ambience.darkShare = base.float(.darkTrails)
        ambience.trail = base.float(.slowTrailLight)
        ambience.trailSpread = base.float(.slowTrailSpread)
        swarmJitter = base.float(.swarmJitter)
        slimeTrails = base.float(.slimeTrails)
        cellEscape = base.float(.cellEscape)
        cellExplode = base.float(.cellExplode)
        planetGravity = base.float(.planetGravity)
        excitationWaves = base.float(.excitationWaves)
        // The species come in only where the director lets them, so they start at none.
        speciesLife = 0
        localOrder = base.float(.localOrder)
        orbCount = base.float(.orbCount)
        orchestrated = ParameterOrchestrator.Values(base: base)
    }

    /// The value it gives `tune`, or nil for one it doesn't move.
    package func value(of tune: Tune) -> Float? {
        switch tune {
        case .spread: spread
        case .topSpeed: topSpeed
        case .lowestSpeed: lowestSpeed
        case .forceScale: forceScale
        case .speedSpread: speedSpread
        case .flowSpeed: flowSpeed
        case .pathSpeed: pathSpeed
        case .orbAttraction: orbAttraction
        case .orbSpin: orbSpin
        case .flowStrength: flowStrength
        case .flowScale: flowScale
        case .streakFrames: streakFrames
        case .tracers: tracers
        case .cameraDistance: cameraDistance
        case .fieldOfView: fieldOfView
        case .orbitSpeed: orbitSpeed
        case .baseHue: baseHue
        case .hueBand: hueBand * hueFree
        case .hueStep: hueStep
        case .saturation: saturation
        case .whiteHot: whiteHot
        case .heat: heat
        case .slowTrails: kept(ambience.trailShare, in: tune)
        case .slowTrailSeconds: kept(ambience.trailSeconds, in: tune)
        case .trailSpeed: kept(trailSpeed * ambience.trailEndScale, in: tune)
        case .tailFade: kept(tailFade * ambience.tailFadeScale, in: tune)
        case .darkTrails: kept(ambience.darkShare, in: tune)
        case .slowTrailLight: kept(ambience.trail, in: tune)
        case .slowTrailSpread: kept(ambience.trailSpread, in: tune)
        case .swarmJitter: kept(swarmJitter, in: tune)
        case .slimeTrails: kept(slimeTrails, in: tune)
        case .cellEscape: kept(cellEscape, in: tune)
        case .cellExplode: kept(cellExplode, in: tune)
        case .planetGravity: kept(planetGravity, in: tune)
        case .excitationWaves: kept(excitationWaves, in: tune)
        case .speciesLife: kept(speciesLife, in: tune)
        case .localOrder: localOrder
        case .populations: kept(populations.share, in: tune)
        case .flashTravel: kept(flash.level, in: tune)
        case .inheritedColor: pigments.amount
        case .swimmersJoin: kept(swimmers.join, in: tune)
        case .swimmerMusic: kept(swimmers.music, in: tune)
        case .boundOutline: kept(body.outline.amount, in: tune)
        case .pulseAnswer: answers.x
        case .acidRise: answers.y
        case .swellAnswer: swell
        case .spaceAnswer: abs(space)
        case .drawnWiring: wiring
        case .crashAnswer: crash
        case .momentAnswer: moment
        case .rhythmAnswer: rhythm
        case .turnAnswer: sectionTurn
        case .scenePressures: pressed
        case .tomClapAnswer: tomClap
        case .arcAnswer: arcShare
        case .entranceAnswer: instrumentEntrance
        case .answerBudget: budget
        case .edgeHold: edgeHold
        case .drumVerbs: drumVerbs
        case .swimmerShowings: swimmerShowing
        case .cellSplit: cellSplit.amount
        case .cannon: cannon.amount
        case .hardForms: hardForms.amount
        case .chainDetonation: detonation.amount
        case .slam: slam.amount
        case .collision: staged.kind == .collision ? staged.amount : 0
        case .snap: staged.kind == .snap ? staged.amount : 0
        case .flyby: staged.kind == .flyby ? staged.amount : 0
        case .dropActs: dropAct.amount
        case .turnHold: turnWait
        case .loudLead: loudLead
        case .dropRunUp: dropRunUp
        case .momentum: abs(momentum.spin) / Momentum.most
        case .swellStir: swellSound.stir
        case .wobbleRock: swellSound.rock
        case .shapeMemory: shapeMemory.amount
        case .bassNotes: bassNotes.amount
        case .catchRelease: catching.amount
        case .spreadingFreeze: freeze.amount
        case .speedTrails: speedTrails.amount
        case .quietRest: resting.amount
        case .lineStrands: lineStrands.amount
        case .leadLine: leadPart.hold
        case .spokenWord: spoken.amount
        case .ikebana: ikebana
        case .breakIntensity: breakIntensity
        case .escapeStrands: escapeStrands.weight
        case .largerWorld: largerWorld.weight * largerWorld.share
        case .smallFlocks: largerWorld.flocks.open * largerWorld.flocks.weight
        case .manyFlocks: tempers.most * tempers.weight
        case .circlingFlocks: circling.amount * circling.held
        case .carriedLight: carriedLight
        case .sungShape: max(voiceManner.smooth[0], voiceManner.noisy[0], voiceManner.room)
        case .turnGlint: turnGlint
        case .edgePatches: edgePatches
        case .tracerShowings: tracerShowing.share
        case .snareBarrage: snareBarrage.share
        case .echoAnswer: echo
        case .gritAnswer: abs(grit)
        default: ParameterOrchestrator.value(of: tune, in: orchestrated).map { kept($0, in: tune) }
        }
    }

    /// Sets the swarm's values from the panel's `base` and the frame's swarm and ambience, as
    /// the shader takes them (ADR 0259): the slime given way to a calm haze's fill, its sparse
    /// field and a formation's pull, and the species off where the GPU may not run them.
    mutating func setSwarmValues(base: TuningValues, speciesAllowed: Bool) {
        let calmSlime =
            max(1 - ambience.fill, 0) * min(ambience.formationPull, 1) * max(1 - ambience.sparse, 0)
        swarmJitter = kept(base.float(.swarmJitter) * swarm.noise, in: .swarmJitter)
        slimeTrails = kept(base.float(.slimeTrails) * swarm.slime * calmSlime, in: .slimeTrails)
        cellEscape = kept(base.float(.cellEscape) * swarm.cells, in: .cellEscape)
        cellExplode = kept(base.float(.cellExplode) * swarm.cells, in: .cellExplode)
        planetGravity = kept(base.float(.planetGravity) * swarm.gravity, in: .planetGravity)
        excitationWaves = kept(base.float(.excitationWaves) * swarm.wave, in: .excitationWaves)
        speciesLife =
            speciesAllowed ? kept(base.float(.speciesLife) * swarm.species, in: .speciesLife) : 0
        localOrder = FlockOrder.localOrder(
            panel: base.float(.localOrder), directed: swarm.localOrder,
            lever: base.float(.flockOrder))
    }

    /// Scales the swarm's noise by `factor`, after `setSwarmValues`: its share of the
    /// transition's, which sizes the steer pass's noise under Flock Order (`FlockOrder.lifted`,
    /// held to `FlockOrder.shares`), and the directed value, which does without it.
    mutating func scaleNoise(_ factor: Float) {
        swarm.noise *= factor
        swarmJitter = kept(swarmJitter * factor, in: .swarmJitter)
    }

    /// The trail values are the panel's times the track's gradation, which can pass the row's
    /// range, so the marker stays on its slider.
    private func kept(_ value: Float, in tune: Tune) -> Float {
        min(max(value, Float(tune.range.lowerBound)), Float(tune.range.upperBound))
    }
}

/// The panel's values with a frame's direction over them, nil with the director off.
package struct DirectedTuning: TuningReading {
    package let base: TuningValues
    /// The direction, held apart: it takes kilobytes, which every call this is passed to copied.
    private let directed: Directed?
    package var direction: Direction? { directed?.direction }

    private final class Directed: Sendable {
        let direction: Direction
        init(_ direction: Direction) { self.direction = direction }
    }

    package init(base: TuningValues, direction: Direction?) {
        self.base = base
        directed = direction.map(Directed.init)
    }

    package func float(_ tune: Tune) -> Float {
        directed?.direction.value(of: tune) ?? base.float(tune)
    }
}

extension Direction {
    /// The pump's most in a main part: a beat raising the light by a third moves a quarter of
    /// the frame's light (round 1's clip marks); at full calm a tenth, which moves about 9%.
    static let mainPump: Float = 1.0 / 3
    static let calmPump: Float = 0.1

    /// The most the beat's pump may raise the light at `calm`, 0 to 1.
    package static func pumpMost(calm: Float) -> Float {
        mainPump + (calmPump - mainPump) * min(max(calm, 0), 1)
    }

    /// The pump's depth, `depth` at the top of the beat, held to `most`, so the beat keeps its
    /// shape and only its top is lowered.
    package static func pump(_ depth: Float, most: Float) -> Float { min(depth, most) }
}
