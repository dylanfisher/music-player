import Analysis
import Choreography
import Metal
import QuartzCore
import simd

/// The uniforms of a frame: the director's step, the orbs, the events and the camera, turned
/// into what the shaders read (ADR 0244).
extension FlockRenderer {
    /// The count past which the Grain at High Counts gives the light to this many particles
    /// and dims the rest, so the strands that read at this count still read at more (ADR 0407).
    static let grainCount: Float = 500_000

    /// With the director on, the most the kick's weight scales the low onset's shocks at the
    /// default Kick Hardness: harder shocks, with the looks' attraction, packed hard techno into
    /// a clump. The bound moves with the hardness, so turning it up still hardens the shocks,
    /// and the beat's light, the camera's punch and the thump go on with the weight whole.
    static let shockKickMost: Float = 0.75

    /// The low onset's shock scale for the kick's weight `kick` at Kick Hardness `hardness`:
    /// all of it with the director off, as the panel asks; with it on, bounded.
    static func shockScale(kick: Float, hardness: Float, directed: Bool) -> Float {
        guard directed else { return kick }
        return min(kick, shockKickMost * hardness / Float(Tune.kickHardness.defaultValue))
    }

    /// SDR headroom compensation (ADR 0255): below `sdrHeadroomEnd`, base/mid particle exposure
    /// eases down toward `sdrExposureFloor` while bright peaks at and above `sdrPeakLight` keep
    /// full gain so highlights, hits, and orbs pop clearly on SDR; EDR at or above
    /// `sdrHeadroomEnd` is untouched.
    static let sdrHeadroomEnd: Float = 1.5
    static let sdrExposureFloor: Float = 0.50
    static let sdrPeakLight: Float = 1.8

    /// The light below which the last pass changes nothing: `share` of the headroom, and
    /// never past SDR white, so everything up to white looks as it would without EDR.
    static func knee(headroom: Float, share: Float) -> Float {
        min(share * headroom, 1)
    }

    /// The most the highlights rise past the knee on an HDR screen (ADR 0257, 99r2), so the
    /// headroom holds bright accents and no slabs of white.
    static let highlightRoom: Float = 2

    /// How far under its peak an accent's light (a hit's, the orbs') starts to roll off on an
    /// HDR screen (99t6): below it an accent is drawn as bright as it is.
    static let accentShoulder: Float = 0.5
    /// How far from a pixel, as a share of the frame's height, the last pass looks for other
    /// accent light, and over what share of the pixel's own there, on average, it holds the
    /// pixel's accent to the flock's curve (99t6): an accent wider than this is an area.
    static let accentReach: Float = 0.02
    static let accentHeld: ClosedRange<Float> = 0.3...0.6

    /// How far from a pixel, as a share of the frame's height, the last pass measures the light
    /// around it for Dense Light (ADR 0285): a bright area wider than about twice this is a
    /// dense body and is shaded; a spark or a line, narrower, keeps its peak.
    static let denseReach: Float = 0.015
    /// The power Dense Light keeps a pixel's light against the light around it by (ADR 0579): 1
    /// keeps a fold's whole contrast and most of the body dark, 0 is one flat light.
    static let denseContrast: Float = 0.6
    /// How many times the light around it, the dimmer half of its ring, a body's usual pixel is.
    static let denseUsual: Float = 1.7
    /// The rooms over the knee such a pixel lands at, and how many more for each factor of e the
    /// light around passes the knee by, so a denser area stays above a thinner one.
    static let denseLevel: Float = 1.15
    static let denseRise: Float = 0.35
    /// The power of Dense Light's gain that a dense pixel's white, its least channel, is
    /// scaled by, against the gain itself for its color: under 1 keeps more of its hue.
    static let denseWhite: Float = 0.25
    /// The most of its white a pixel over its area's light may have, times what it had.
    static let densePale: Float = 1.6
    /// The share of Dense Light a whole kick takes off as it lands, and a burst half of it for as
    /// long as it scatters: a body already at the top of the screen's range can't flare otherwise.
    static let denseHit: Float = 0.4

    /// How much brighter a core is at the top of a field takeover's beat pulse (ADR 0257).
    static let fieldPulse: Float = 2

    /// The way the light that shades a shape's held particles comes from (99u's Legibility):
    /// from behind the camera, turned `shapeLightTurn` up and to the left, so the faces near
    /// the camera are lit and the far ones, turned from it, are not.
    static func shapeLightWay(_ camera: FlockCamera) -> SIMD3<Float> {
        let aside = simd_normalize(0.8 * camera.up - 0.6 * camera.right)
        return simd_normalize(cos(shapeLightTurn) * camera.back + sin(shapeLightTurn) * aside)
    }

    /// How far off the camera's axis the shapes' light comes from, in radians.
    static let shapeLightTurn: Float = 0.7

    /// The free share of the flock over which held particles' separation eases in whole: with
    /// every particle held there is none, and the separation stays (ADR 0260).
    static let freeToEase: Float = 0.2

    /// A core's `light` at a field takeover's `pulse`, 0 to 1.
    static func pulsed(_ light: Float, pulse: Float) -> Float { light * (1 + fieldPulse * pulse) }

    /// The orbs and the uniforms for a step of `dt` drawn into a `width` by `height` target.
    func makeUniforms(
        _ heard: LiveFeatures, dt: Float, headroom: Float, width: Int, height: Int
    ) -> FlockUniforms {
        var base = tuning
        directorSeconds = 0
        if base.isOn(.director) {
            let start = CACurrentMediaTime()
            defer { directorSeconds = CACurrentMediaTime() - start }
            // Switched on, it starts over: what it kept from before would resume a stale clock,
            // cues and onsets, and its values would jump.
            // It hears of the track again, or the genre's prior and the seed would be lost
            // until the next one.
            if !wasDirected {
                director = Director(log: director.log)
                // The shapes turn on from where the panel's were.
                director.shapes = restingShapes
                if let trackSeed { director.startTrack(track, seed: trackSeed) }
                if let songMap { director.useMap(songMap) }
            }
            director.cameraAlong = cameraAlong
            director.speciesAllowed = device.supportsFamily(.apple1)
            director.steerReady = pipelines.steers.usable
            // The promoted look on screen's numbers, as the base it moves values around
            // (ADR 0451), and the evolving style's genome over them (ADR 0452), which drifts
            // on its own clock while playback is paused (ADR 0455).
            let kept = director.keptNumbers(over: base)
            director.followPlayback(paused: songPosition?.playing == false, base: kept)
            base = director.evolvedNumbers(over: kept)
            direction = director.step(
                features: heard, occupancy: bodyOccupancy, lit: litShare, dt: dt, base: base,
                // One display's part of a picture says nothing of how the whole is composed.
                focus: views.part == nil ? whiteCount.newFocus() : nil,
                position: songPosition?.seconds, seeks: songPosition?.seeks ?? 0)
            if let directing, var held = direction {
                directing(&held)
                direction = held
            }
        } else {
            if wasDirected { restingShapes = director.shapes }
            direction = nil
            director.detonation.step(
                hit: 0, seed: trackSeed ?? 1, beat: 0.5, lever: base.float(.chainDetonation), dt: dt
            )
            director.impacts.step(Impacts.Levers(base), seed: trackSeed ?? 1, dt: dt)
        }
        wasDirected = base.isOn(.director)
        // Locked on a kick, the low onset is the director's, on the beat (ADR 0248).
        var features = heard
        if let kick = direction?.lowOnset { features.onsets[0] = kick }
        let t = DirectedTuning(base: base, direction: direction)
        if dt > 0 {
            // A burst throws much of the flock out of the sphere, where the count doesn't
            // look, so its scatter counts as filling the sphere, and so it does before the
            // first count.
            let scattered =
                Self.ribbonOccupancy + (1 - Self.ribbonOccupancy) * events.scatter
            // A field form hard music holds present gathers the flock into few cells, its
            // free flock dark, so it counts as a spread flock's light (ADR 0359).
            let held = Self.heldOccupancy * (direction?.shapeOrganic.hardHold ?? 0)
            let target = Self.occupancyLight(
                max(occupancy ?? 0, scattered, held), power: t.float(.spreadLight))
            occupancyLight +=
                (target - occupancyLight) * (1 - exp(-dt / Self.occupancyLightSeconds))
        }
        let cells = Float(Self.gridCells)
        let cellWidth = 2 * FlockSpace.gridHalfWidth / cells
        let sphereCells =
            4 / 3 * Float.pi * Self.sphereRadius * Self.sphereRadius * Self.sphereRadius
            / (cellWidth * cellWidth * cellWidth)
        let count = Float(particleCount)
        let room = max(headroom, 1)
        // A velocity streak spans the last step that moved, so a still flock keeps it.
        if dt > 0 { streakSeconds = dt }
        // Across several displays the flock's space is stretched along the screen (ADR 0538).
        let canvas = followCanvas(
            aspect: Float(width) / Float(max(height, 1)), t: t, dt: dt)
        let canvasAxis = rig.wideAxis
        orbSeconds += dt * t.float(.pathSpeed)
        huePhase += dt / t.float(.hueDriftSeconds)
        let ambience = direction?.ambience ?? self.ambience
        var look = direction?.look ?? LookFrame.undirected(base)
        var shapeParams = direction?.shapeParams ?? .zero
        var shapeMusic = direction?.shapeMusic ?? ShapeMusic.Frame()
        var organic = direction?.shapeOrganic ?? .legacy
        if direction == nil {
            // With the director off, the panel's shape still turns, slowly.
            let resting = restingShapes.rest(base: base, dt: dt, cameraAlong: cameraAlong)
            (look.shape.shapes, shapeParams, shapeMusic, organic) =
                (resting.mix, resting.params, resting.music, resting.organic)
        }
        // How far the treatment holds the mirror's planes (ADR 0351), whose fold gives way to
        // them; without the treatment a kind with no places is dropped, the old look.
        let planes = organic.follow * look.shape.shapes.weight(of: .mirror)
        look.shape.shapes = look.shape.shapes.shown(fields: organic.a.x > 0)
        orbs.update(
            features, seconds: orbSeconds, huePhase: huePhase, dt: dt, tuning: t,
            count: direction.map { Int($0.orbCount.rounded()) }, arrangement: look.arrangement,
            pairing: look.pairing, atOnce: look.orbsAtOnce,
            lean: direction?.stereoPan ?? .zero, along: cameraRight)
        stepScheme(t, dt: dt)
        orbs.widen(along: canvasAxis, by: canvas.stretch)
        events.advance(dt: dt, tuning: t)
        events.burstLight = FlockEvents.burstLight(on: look.shape.shapes)
        events.flat = base.float(.formClarity) * FlockEvents.flatShare(of: look.shape.shapes)
        snareThrow.advance(dt: dt)
        kickPush.thrown.advance(dt: dt)
        kickPush.travel.advance(dt: dt)
        hatSparkle.advance(dt: dt)
        // Each drop's release its own number, which picks its strengths (ADR 0387).
        let releasing = (direction?.release ?? 0) > 0
        if releasing, !releases.running { releases.count &+= 1 }
        releases.running = releasing
        // The kick's hardness, from the panel and, with the director on, its own value
        // (ADR 0459) and the intensity.
        let hardness = t.float(.kickHardness)
        let kick = hardness * (direction?.kick ?? 1)
        let minor = direction?.shockScale ?? 1
        // The kick's wave takes its share of the low orbs' shells (ADR 0286).
        let waveShare = direction == nil ? 0 : base.float(.kickWave)
        events.follow(
            onsets: features.onsets, isTapped: features.isTapped, orbs: orbs, dt: dt,
            scales: SIMD3(
                Self.shockScale(
                    kick: kick, hardness: hardness, directed: direction != nil)
                    * (1 - waveShare),
                minor, minor))
        if let direction {
            events.startBurst(size: direction.burstShock ? direction.burst : 0)
            events.startComet(
                size: direction.comet, path: direction.snareBarrage.path,
                aside: direction.cometAside)
            events.startShock(at: orbs.orbs[0].position, size: direction.shock)
            events.startPart(size: direction.field.part)
            events.startShake(size: direction.field.shake)
            events.startWave(size: direction.kickWave)
            kickPush.thrown.start(size: direction.kickWave)
            snareThrow.start(
                size: direction.snareTwist, way: direction.snareWay,
                spread: direction.snareSpray.spread, part: direction.snarePart)
            hatSparkle.start(size: direction.hatSparkle, light: direction.hatSparkleLight)
        }
        // The low orb's onset, eased over the attack, brightens the picture and narrows the
        // field of view a little.
        let beat = orbs.orbs[0].screen.w
        let shape = look.shape
        // The takeover zooms into the field, the inside move goes into the flock, and the
        // push closes in on it (ADR 0248).
        let takeover = shape.takeover
        cameraFloor.follow(flockReach, compression: direction?.compression ?? 0, dt: dt)
        cameraFloor.heed(
            fog: direction?.camera.passesThrough == true ? nil : measuredFog, calm: ambience.calm,
            dt: dt, takeover: takeover)
        var camera = CameraRig.Inputs(
            dt: dt, t, orbits: base.isOn(.cameraOrbit), look: look, organic: organic,
            ambience: ambience, direction: direction, move: direction?.camera ?? self.cut)
        camera.floor = cameraFloor
        let shownBody = body.step(
            toward: direction?.body ?? .neutral, dt: dt,
            facing: pose?.camera.facing ?? matrix_identity_float3x3, canvas: canvas.share > 0)
        camera.body = shownBody
        camera.punch = t.float(.cameraPunch) * kick * beat * (1 - canvas.share)
        camera.wide = canvas.share
        (camera.knot, camera.lead) = (occupancyCount.knot, leadPartView.middle)
        camera.figure = occupancyCount.figure
        camera.flocks = swarmGrid.places.seen(at: seconds)
        (camera.dense, camera.lit) = (occupancyCount.dense, litShare ?? 1)
        camera.offFrame = occupancyCount.offFrame ?? 0
        camera.bound = Self.sphereRadius * ambience.reach
        camera.eyeDistance = eyeDistance
        camera.aspect = Float(width) / Float(max(height, 1))
        var pose = rig.step(camera)
        if var pinned = pinnedPose {
            pinned.cut = self.pose?.camera != pinned.camera
            pinned.viewProjection = pinned.camera.viewProjection(
                fieldOfView: pinned.fieldOfView, aspect: camera.aspect)
            pose = pinned
        }
        self.pose = pose
        director.saw(
            pose, reach: cameraFloor.reach, wide: canvas.share,
            light: views.part == nil ? whiteCount.light : nil)
        // A cut moves the camera in one frame (ADR 0250); the scene's trails, drawn from the
        // last camera, start over.
        if pose.cut { (trailWeight, slowTrailsClear) = (0, true) }
        cameraAlong = simd_dot(
            pose.camera.back, FlockSpace.formationAxis(look.geometry.axis))
        cameraRight = pose.camera.right
        let viewProjection = Self.aimed(pose.viewProjection, at: pose.aim)
        project(viewProjection, width: Float(width), height: Float(height))
        let level = features.isTapped ? min(max(features.level, 0), 1) : 0
        // Spread loosens the flock into a field; a burst's scatter spreads it as far while
        // it lasts and raises the top speed, so what the burst threw fills the sphere
        // instead of gathering again (ADR 0246).
        let scatter = events.scatter
        let spread = max(t.float(.spread), scatter, takeover)
        let loose = 1 - spread
        func toward(_ full: Tune) -> Float { 1 + (t.float(full) - 1) * spread }
        // Light per particle for the same total light at any count and size. Only the light
        // follows the count: a particle's drawn size comes from the panel's size values alone,
        // so a different count doesn't make the particles look bigger or softer (ADR 0247).
        let scale = sceneScale(width: width, height: height)
        let sceneWidth = Float(width) * scale
        let sceneHeight = Float(height) * scale
        let share =
            sceneWidth * sceneHeight / Self.referencePixels * Self.referenceParticles
            / count
        let streak = min(t.float(.streakFrames), t.float(.longestStreak))
        // A wide canvas's opening frees the speed as a burst does: a dense ball crawls.
        let freed = max(scatter, canvas.opening)
        let topSpeed =
            t.float(.topSpeed) * (1 + t.float(.levelPace) * level)
            * (1 + FlockSpeedShaders.lift(.burstSpeed, t) * freed)
        let forces =
            base.isOn(.orbForces)
            ? SIMD4(
                t.float(.orbAttraction) * loose, t.float(.orbRepulsion),
                t.float(.orbSpin) * loose * (direction?.spin ?? 1), t.float(.onsetKick)) : .zero
        // A calm haze settles denser and parts less, so its banks hold.
        let settle =
            (t.float(.crowdDensity) + (t.float(.spreadDensity) - t.float(.crowdDensity)) * spread)
            * ambience.settle
        let drawsOrbs: Float = base.isOn(.orbDrawing) ? 1 : 0
        let geometry = look.geometry
        // Rings pull hardest of the shapes; near the clump line their pull gives, so the flock
        // spreads back before the director has to unclump it.
        let rings = Self.ringsGive(
            occupancy: bodyOccupancy, clumped: base.float(.clumpOccupancy), rings: shape.rings)
        let pull = t.float(.formationPull) * ambience.formationPull * rings
        var uniforms = FlockUniforms(
            grid: SIMD4(cells, Float(Self.atlasColumns), FlockSpace.gridHalfWidth, count),
            steer: SIMD4(
                t.float(.alignment) * loose, t.float(.cohesion) * loose, settle,
                t.float(.flowStrength)),
            motion: SIMD4(
                dt, topSpeed, min(t.float(.lowestSpeed) * loose, topSpeed), seconds + dt),
            bounds: SIMD4(
                Self.sphereRadius, t.float(.boundPull),
                sphereCells / Float(Self.splatted(particleCount, thinning: splatThinning)),
                t.float(.flowSpeed) * toward(.spreadFlowSpeed) * (direction?.flow ?? 1)),
            viewProjection: viewProjection,
            look: SIMD4(
                t.float(.brightness) * share
                    * (1
                        + Direction.pump(
                            t.float(.beatPulse) * kick * look.strobe,
                            most: direction?.pumpMost ?? .infinity) * beat
                        * (direction?.pumpGate ?? 1))
                    * (direction?.light ?? 1) * occupancyLight
                    * CameraFloor.light(look: pose.framedDistance, floored: pose.depth)
                    * organic.nearLight, streak,
                t.float(.heat), t.float(.coreWhite)),
            view: SIMD4(
                sceneWidth, sceneHeight, pose.depth - Self.sphereRadius,
                pose.depth + 1.2 * Self.sphereRadius),
            orbForce: forces,
            orbShape: SIMD4(
                t.float(.orbShell), t.float(.orbReach), Float(orbs.orbs.count),
                t.float(.centerPull) * loose),
            orbLook: SIMD4(
                Self.pulsed(t.float(.coreLight) * drawsOrbs, pulse: direction?.field.pulse ?? 0),
                t.float(.coreSize),
                t.float(.haloLight) * drawsOrbs, t.float(.haloReach)),
            burst: SIMD4(
                t.float(.ringLight) * drawsOrbs, t.float(.ringTravel), t.float(.ringWidth),
                t.float(.ringRays)),
            tone: SIMD4(
                room, Self.knee(headroom: room, share: t.float(.knee)), scale,
                Float(Self.splatStride(particleCount, thinning: splatThinning))),
            flock: SIMD4(
                t.float(.separation) * toward(.spreadSeparation) * ambience.separation,
                t.float(.flowScale) * toward(.spreadFlowScale), t.float(.whiteHot),
                t.float(.hitWhite)),
            draw: SIMD4(
                base.choice(.streaks, as: StreakMode.self).index, t.float(.spriteWidth),
                base.choice(.upscale, as: UpscaleFilter.self) == .nearest ? 1 : 0,
                t.float(.denseGrain)),
            limits: SIMD4(
                t.float(.headroom), base.isOn(.softLimits) ? 1 : 0, streakSeconds,
                direction?.whiteness ?? whiteness),
            hits: SIMD4(
                exp(-dt / t.float(.hitSeconds)),
                FlockSpeedShaders.lift(.hitSpeed, t),
                t.float(.hitLight),
                t.float(.occupiedDensity)),
            form: SIMD4(shape.sheets, shape.lattice, shape.rings, shape.columns) * pull,
            fold: SIMD4(
                shape.mirror * ambience.mirror, Float(geometry.planes), Float(geometry.turns),
                geometry.spacing),
            axis: SIMD4(FlockSpace.formationAxis(geometry.axis), takeover),
            stir: SIMD4(
                look.selfStir,
                min(
                    t.float(.monoAccents) * ambience.tracerShare,
                    Float(Tune.monoAccents.range.upperBound)),
                t.float(.baseHue) + t.float(.hueBand) * sin(2 * .pi * huePhase),
                t.float(.saturation)),
            palette: SIMD4(
                look.fromPalette.index, look.palette.index, look.paletteShare, shape.exponent),
            wind: SIMD4(ambience.windAxis * ambience.windSpeed, ambience.steer),
            // The layers' count across the sphere's width: one per half wave.
            layers: SIMD4(ambience.layerAxis, .pi * ambience.layers / (2 * Self.sphereRadius)),
            haze: SIMD4(
                ambience.layerPhase.x, ambience.layerPhase.y, ambience.cloud,
                ambience.cloudScale),
            reach: SIMD4(
                Self.sphereRadius * ambience.reach, ambience.cloudSeconds, ambience.tracerLength,
                ambience.tracerReach),
            trail: SIMD4(
                ambience.trail, base.float(.trailSpeed) * ambience.trailEndScale,
                ambience.trailSpread, 0),
            tracer: SIMD4(
                Self.tracerShare(look), ambience.white, Ambience.colored,
                direction?.melodyHue ?? 0),
            bank: SIMD4(ambience.bank, ambience.bankScale, ambience.bankLevel, ambience.veils),
            bankWays: Self.bankWays(ambience))
        encodeColor(&uniforms, t: t, features: features, dt: dt, height: height)
        // A travelling kick gives up the thump, which swells the whole body at once, by the
        // share that travels (ADR 0445).
        let atOnce = 1 - (direction?.hitTravel.share ?? 0)
        uniforms.kick = kickPush.uniform(
            thump: t.float(.thump) * kick * beat * atOnce, dt: dt, tuning: t)
        (uniforms.thrown, uniforms.thrownPull) = thrownBody.uniforms(
            dt: dt, onset: beat, hardness: kick, lever: t.float(.bodyThrow),
            reach: uniforms.reach.x, right: pose.camera.right, up: pose.camera.up)
        (uniforms.snare, uniforms.snareWay, uniforms.snareAxis) = snareThrow.uniform(
            dt: dt, tuning: t, camera: pose.camera)
        uniforms.snarePart = snareThrow.partLane
        encodeBuild(&uniforms, direction, dt: dt, up: pose.camera.up)
        encodeSwarm(&uniforms, t: t, features: features, dt: dt)
        encodeFlockOrder(&uniforms, t: t)
        uniforms.shapeKinds = look.shape.shapes.kinds
        let shapeWeights =
            look.shape.shapes.weights * t.float(.formationPull) * ambience.formationPull
            * Self.sphereGive(
                look.shape.shapes, occupancy: bodyOccupancy,
                clumped: base.float(.clumpOccupancy))
        let held = t.float(.shapeShare)
        uniforms.shapeWeights = SIMD4(
            shapeWeights.x, shapeWeights.y,
            ShapeKind.radiusShare * Self.sphereRadius * (organic.a.x > 0 ? organic.size : 1), held)
        uniforms.shapeParams = shapeParams
        uniforms.shapeLook = Self.shapeLook(
            look.shape.shapes, share: held, nova: shapeMusic.extra.x, field: organic.a.x > 0)
        Self.encodeShapeMusic(&uniforms, shapeMusic)
        uniforms.fold.x *= 1 - planes
        (
            uniforms.organicA, uniforms.organicB, uniforms.organicC, uniforms.organicD,
            uniforms.organicE, uniforms.organicF, uniforms.organicG
        ) =
            (organic.a, organic.b, organic.c, organic.d, organic.e, organic.f, organic.g)
        let fieldShare = FlockOrganicMotion.share(organic, shapes: look.shape.shapes)
        uniforms.organicD.w = fieldShare
        uniforms.breath = pulseBreath.uniform(
            breath: direction?.breath ?? .zero, lumps: direction?.pulseLumps ?? .zero,
            giveWay: fieldShare, dt: dt)
        uniforms.kickThrow = kickPush.thrown.uniform(
            dt: dt, tuning: t, giveWay: fieldShare, lift: direction?.kickThrowLift ?? 1)
        if let direction {
            kickPush.travel.start(
                size: direction.kickWave, lever: t.float(.kickThrow), frame: direction.hitTravel,
                camera: pose.camera,
                wave: events.newWave)
        }
        (uniforms.kickTravel, uniforms.kickRuns) = kickPush.travel.uniform(
            dt: dt, tuning: t, giveWay: fieldShare)
        uniforms.selfHold = SelfHeld.uniform(direction?.selfHold)
        uniforms.localOrder.x = t.float(.localOrder)
        uniforms.densityDrag.x =
            t.float(.densityDrag)
            * (1 - SwarmPhysics.foamShare(species: (direction?.swarm ?? swarm).species))
        // Under a field the motion eases to the panel's, Slow Body's cut with it.
        let given = (1 - fieldShare) * (direction?.accentPace ?? .zero)
        (uniforms.densityDrag.y, uniforms.densityDrag.z) = (given.x, given.y)
        (uniforms.edgePatch, uniforms.edgePatchWays) = EdgePatchShaders.uniforms(
            lever: direction == nil ? 0 : base.float(.edgePatches),
            share: direction?.edgePatches ?? 0, seed: direction?.edgePatchSeed ?? 0)
        (uniforms.outline, uniforms.outlineShape, uniforms.outlineLobes) =
            BoundOutlineShaders.uniforms(shownBody.outline)
        uniforms.softSpeed = FlockSpeedShaders.uniform(t, base: base, scatter: freed)
        FlockOrganicMotion.ease(&uniforms, toward: base, by: fieldShare)
        let measures = look.geometry.measures
        formEased.step(measures, level: level, dt: dt)
        uniforms.oneBody = SIMD4(
            t.float(.formAndField) * organic.hard.stream, level, formEased.turned, measures.seed)
        uniforms.formMeasures = formEased.shown(measures)
        // A terrain showing's bend and waves (ADR 0289), as much of each as the panel's levers
        // let through: at 0 the flat plate and the old waves.
        uniforms.terrainBend =
            organic.bend
            * SIMD4(
                t.float(.terrainBend), 1, t.float(.terrainSaddle), t.float(.terrainTwist))
        uniforms.terrainWave =
            TerrainBend.restWaves
            + t.float(.terrainWaves) * (organic.waves - TerrainBend.restWaves)
        uniforms.terrainWave.z = t.float(.terrainPulls) * organic.waves.z
        // A showing's proportions (ADR 0302), as much as the panel's lever lets through.
        uniforms.shapeForm = t.float(.shapeProportions) * organic.form
        // The coil family's coil, loops and beads (ADR 0335), 0 the old helix.
        let coil = t.float(.shapeProportions) * t.float(.coilFamily)
        uniforms.organicG.x *= coil
        uniforms.organicG.z *= coil
        uniforms.organicF.w *= coil
        // And the attractor's flow (ADR 0303).
        uniforms.shapeForm.z = t.float(.shapeProportions) * shapeMusic.attractor.x
        uniforms.shapeForm.w = t.float(.shapeProportions) * shapeMusic.attractor.y
        // And the nova's body and its burst's throw (ADR 0350).
        let novaBody = shapeMusic.novaBody
        uniforms.nova = SIMD4(
            t.float(.shapeProportions) * SIMD3(novaBody.x, novaBody.y, novaBody.z),
            t.float(.novaBurst) * novaBody.w)
        Self.encodeStructure(
            &uniforms, eased: formEased, measures: measures, shape: shape, ambience: ambience,
            pull: t.float(.formationPull), rings: rings, lever: t.float(.calmStructure),
            bend: t.float(.latticeBend), strands: t.float(.strandLength),
            ringSpread: t.float(.ringSpread),
            hardness: direction == nil ? 0 : director.shown.hardness)
        formVariety.step(
            lever: t.float(.formVariety), seed: measures.seed, kick: direction?.kickWave ?? 0,
            snare: direction?.snareTwist ?? 0, composed: shownBody.place.share, dt: dt)
        formVariety.hold(
            &uniforms, rings: look.shape.rings,
            firmer: ambience.formationPull(firm: FormVariety.Loops.firm)
                / max(ambience.formationPull, 0.01))
        uniforms.form.z *= CannonShaders.rings(under: direction?.cannon)
        uniforms.strandWalk = FlockOneBodyShaders.walk(direction?.lineStrands ?? .init())
        // The melody's path (99v-c) as far as the panel lets it, none with the director off; an
        // acid line's hold of it (`AcidRise`) is as far as Acid Rise lets it.
        let path = direction?.melodyPath ?? .zero
        uniforms.melodyPath = SIMD4(
            path.x * Self.sphereRadius, path.y * Self.sphereRadius, path.z * Self.sphereRadius,
            path.w * (direction?.acidPath == true ? 1 : base.float(.melodyPath)))
        Self.encodeVoice(
            &uniforms, direction, lever: base.float(.voiceFigure),
            lit: leadPartView.middle.map { ($0, leadPartView.half) })
        SpokenBodyShaders.encode(&uniforms, direction?.spoken, seenBy: pose)
        Self.encodeStrands(&uniforms, direction)
        encodeWorldLane(&uniforms)
        encodeTemperLane(&uniforms)
        BodyGrowthShaders.encode(
            &uniforms, shownBody.place.over(shownBody.free).widened(by: canvas, look.shape),
            up: pose.camera.up)
        // The mirror's fold would show one half's body on the other display.
        uniforms.fold.x *= 1 - canvas.share
        WideCanvasShaders.encode(&uniforms, canvas, axis: canvasAxis, up: pose.camera.up)
        Self.encodeStereoSides(&uniforms, direction, right: cameraRight)
        Self.encodeStereoShow(&uniforms, direction, right: cameraRight)
        uniforms.fountain = shapeMusic.jets
        uniforms.fountainShape = shapeMusic.jetShape
        Self.encodeJetBody(&uniforms, shapeMusic, t: t)
        // Its spare lane takes the older formations' light (ADR 0298).
        uniforms.shapeLight = SIMD4(Self.shapeLightWay(pose.camera), t.float(.formationLight))
        let softness = FormBody.swung(
            shownBody.softness, swing: shownBody.swing, by: t.float(.edgeSwing))
        uniforms.body = SIMD4(
            FormBody.softness(softness, calm: ambience.calm), pose.aim.x, pose.aim.y,
            shownBody.band * t.float(.edgeBand))
        var parts = shownBody
        parts.apart = Self.partsApart(
            shownBody.apart, outside: pose.outside, cells: shape.cells, spread: base.float(.spread),
            compression: direction?.compression ?? 0)
        let centers = FormBody.centers(parts).map { $0 * uniforms.reach.x }
        uniforms.parts = (
            SIMD4(centers[0], parts.apart), SIMD4(centers[1], parts.parts),
            SIMD4(centers[2], FormBody.scale(parts))
        )
        Self.encodeMingle(&uniforms, direction?.mingle ?? .none)
        let glints = direction.map { $0.pianoLanes.placed($0.glints) } ?? .zero
        uniforms.notes = Self.onBody(
            Self.notes(glints, viewProjection: pose.viewProjection), glints: glints,
            lead: direction?.pianoLanes.lead ?? 0,
            centre: SIMD3(uniforms.thrown.x, uniforms.thrown.y, uniforms.thrown.z),
            reach: uniforms.reach.x, camera: pose.camera, viewProjection: uniforms.viewProjection)
        uniforms.noteShape = SIMD4(Self.lookWay(pose.viewProjection), Self.noteReach)
        uniforms.noteAnswers = PianoFormShaders.lanes(direction?.pianoLanes ?? .glints)
        (uniforms.riftPunch, uniforms.rifts) = RiftPunchShaders.uniforms(
            lever: direction == nil ? 0 : base.float(.riftPunch),
            frame: direction?.riftPunches ?? .init(),
            centre: SIMD3(uniforms.thrown.x, uniforms.thrown.y, uniforms.thrown.z),
            reach: uniforms.reach.x, right: pose.camera.right, up: pose.camera.up,
            look: SIMD3(uniforms.noteShape.x, uniforms.noteShape.y, uniforms.noteShape.z))
        uniforms.riftPunch.w = direction?.pianoLanes.lead ?? 0
        encodeFlash(
            &uniforms, dt: dt, camera: pose.camera, wave: events.newWave,
            lever: direction == nil ? 0 : base.float(.flashTravel))
        // A limit of the screen, not a look: the director leaves it where the panel has it.
        uniforms.raster.z = base.float(.accentMargin)
        // Dense Light, less of it on a hit (`denseHit`), and in its spare y the bands' weight on
        // cymatics' standing waves (ADR 0332).
        let struck = max(features.onsets.x * min(kick, 1), 0.5 * events.scatter)
        uniforms.dense = SIMD4(
            t.float(.denseLight) * (1 - Self.denseHit * min(struck, 1)), t.float(.cymaticsBands),
            0, 0)
        // Past the grain's count the strands thin and the formations' pull stiffens
        // (ADR 0416), after every stage that sets the pull.
        uniforms.fine = FineStructure.uniform(count: count, lever: t.float(.fineStructure))
        uniforms.form *= uniforms.fine.y
        // And the free looks gather into filaments (ADR 0425), but the cells and the vortex,
        // which carve their own.
        uniforms.fine.z = FreeFilaments.uniform(
            count: count, lever: t.float(.filaments),
            free: 1 - look.shape.formed - look.shape.cells - look.shape.vortex)
        // Their field turns as the music moves it, or stands (ADR 0520).
        let turn = (direction?.swarm ?? swarm).filamentTurn
        if turn > 0 {
            (uniforms.fine.z, uniforms.fine.w) = (-uniforms.fine.z, turn)
        }
        let showing = direction?.tracerShowing ?? TracerShowing.Frame()
        uniforms.tracers = FlockTracerShaders.uniform(share: t.float(.tracers), showing: showing)
        let tint = FlockTracerShaders.tint(showing)
        (uniforms.lines.z, uniforms.lines.w) = (tint.x, tint.y)
        uniforms.focal = focalBand(
            direction?.focal ?? .none, centre: uniforms.viewProjection.columns.3.w, dt: dt)
        encodeSwimmers(&uniforms, t: t, ambience: ambience, dt: dt)
        return uniforms
    }

    /// How far apart the flock's parts are drawn, from the showing's `apart`: one round bound
    /// for a view from inside (`outside` 0, a takeover's too), the cells look, a field the
    /// panel's own spread fills the sphere with, from 0.8, and a drop's compression, which
    /// frames one mass on its measured reach. The director's spread and a burst's scatter keep
    /// the split: the director spreads most music past 0.8, where the split is wanted most.
    static func partsApart(
        _ apart: Float, outside: Float, cells: Float, spread: Float, compression: Float
    ) -> Float {
        apart * outside * (1 - min(max(cells, 0), 1)) * (1 - simd_smoothstep(0.8, 1, spread))
            * (1 - min(max(compression, 0), 1))
    }

    /// The shader's `shapeLook` for `shapes` with `share` of the flock held. Held particles give
    /// up their separation as the shape comes in, unless every one is held: then none is free
    /// to keep the flock from emptying the frame (ADR 0260). Their light and shading come in
    /// with the shape too, so neither jumps on the first or the last frame of a fade.
    /// A nova under the organic treatment (`field`) is lit as the field it is (ADR 0350).
    static func shapeLook(
        _ shapes: ShapeMix, share: Float, nova: Float, field: Bool = false
    ) -> SIMD4<Float> {
        let free = min(max((1 - share) / freeToEase, 0), 1)
        let weight = min(shapes.weights.sum(), 1)
        return SIMD4(
            weight * free, shapes.first.kind.light(share: share, nova: nova, field: field),
            shapes.second.kind.light(share: share, nova: nova, field: field), weight)
    }

    /// The audio-reactive shapes' music in the shader's uniforms (ADR 0260, wave 2).
    static func encodeShapeMusic(_ uniforms: inout FlockUniforms, _ music: ShapeMusic.Frame) {
        let b = music.bands
        let c = music.centers
        uniforms.shapeExtra = music.extra
        uniforms.shapeBands = (
            b.lowHalf.lowHalf, b.lowHalf.highHalf, b.highHalf.lowHalf, b.highHalf.highHalf
        )
        uniforms.shapeCenters = (c[0], c[1], c[2], c[3], c[4], c[5])
    }

    /// The build's rise and release, the beat's breath and the hat's sparkle (ADR 0325 to
    /// 0327), `up` the camera's. Out of `makeUniforms`'s frame, which a test's stack holds whole.
    @inline(never)
    func encodeBuild(
        _ uniforms: inout FlockUniforms, _ direction: Direction?, dt: Float, up: SIMD3<Float>
    ) {
        let rise = BuildRise.uniform(rise: direction?.rise ?? 0)
        uniforms.pulse = SIMD4(rise.x, rise.y, uniforms.pulse.z, 0)
        uniforms.hat = hatSparkle.uniform(dt: dt)
        // The body's edge, past the radius that holds `CameraFloor.reachShare` of its light.
        let edge = min((cameraFloor.reach ?? .infinity) * ReleaseShell.edge, uniforms.reach.x)
        uniforms.release = ReleaseShell.lane(
            direction?.release ?? 0, number: releases.count,
            reach: pipelines.optional[.releaseShellParticles] == nil
                ? 1 : direction?.releaseReach ?? 1,
            radius: edge)
        uniforms.lift = BuildRise.center(
            rise: direction?.rise ?? 0, release: direction?.release ?? 0, up: up,
            // The releases before this build's, so its gather keeps its strengths while the
            // rise lets go after its own release starts.
            releases: releases.count &- (releases.running ? 1 : 0))
    }

    /// The fountain jet's body under the panel's levers (ADR 0290): each lever scales its
    /// drawn values, the girth's from 1. Out of `makeUniforms`'s frame, which a test's stack
    /// holds whole.
    @inline(never)
    static func encodeJetBody(
        _ uniforms: inout FlockUniforms, _ music: ShapeMusic.Frame, t: DirectedTuning
    ) {
        let (girth, kink) = (t.float(.jetGirth), t.float(.jetKink))
        uniforms.fountainBody =
            music.jetBody * SIMD4(t.float(.jetEntrainment), girth, girth, t.float(.jetBillows))
        uniforms.fountainBend = music.jetBend * SIMD4(kink, kink, 1, 1)
    }

    /// A mingle between two looks in the shader's uniforms (ADR 0281); with none, the frame's
    /// new uniforms keep their defaults, which change nothing.
    static func encodeMingle(_ uniforms: inout FlockUniforms, _ mingle: LookMingle) {
        guard mingle.isActive else { return }
        uniforms.mingle = SIMD4(mingle.share, 1, mingle.turns, mingle.toShape)
        uniforms.mingleFrom = mingle.from.forces
        uniforms.mingleTo = mingle.to.forces
        uniforms.formFrom = mingle.from.form
        uniforms.formTo = mingle.to.form
        uniforms.mingleShapes = SIMD4(
            mingle.from.shapes, mingle.to.shapes, mingle.looseness, mingle.edge)
        let patch = mingle.patch
        guard patch.weight > 0 else { return }
        uniforms.minglePatch = (
            SIMD4(patch.weight, patch.scale, patch.dense, patch.strands), SIMD4(patch.drift, 0)
        )
    }

    /// The banks' four waves for the shader: along tetrahedral ways in the frame of the haze's
    /// wind and layers, each with its phase.
    static func bankWays(_ ambience: Ambience.Frame) -> (
        SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>
    ) {
        let a = simd_normalize(ambience.windAxis * ambience.windSpeed + SIMD3(1e-5, 0, 0))
        let b = ambience.layerAxis
        let c = simd_cross(a, b)
        func way(_ index: Int, _ d: SIMD3<Float>) -> SIMD4<Float> {
            let d = d * 0.57735
            return SIMD4(d.x * a + d.y * b + d.z * c, ambience.bankPhase[index])
        }
        return (
            way(0, SIMD3(1, 1, 1)), way(1, SIMD3(1, -1, -1)), way(2, SIMD3(-1, 1, -1)),
            way(3, SIMD3(-1, -1, 1))
        )
    }

    /// How much of the picture's palette is mono or tracer, whose saturated streaks are the
    /// tracers a longer streak is drawn for.
    static func tracerShare(_ look: LookFrame) -> Float {
        func traces(_ palette: Palette) -> Float {
            [.mono, .tracer, .melody].contains(palette) ? 1 : 0
        }
        return traces(look.fromPalette) * (1 - look.paletteShare)
            + traces(look.palette) * look.paletteShare
    }

    /// The lattice's and the columns' structure (ADR 0291): their pull, stiffer and with less
    /// of a calm frame's give, how firmly the steer kernel holds their lines, how they bend
    /// and how long their strands run, and how far the rings' stack opens. Out of
    /// `makeUniforms`' frame.
    @inline(never)
    static func encodeStructure(
        _ uniforms: inout FlockUniforms, eased: FormationMeasures.Eased,
        measures: FormationMeasures, shape: LookShape, ambience: Ambience.Frame, pull: Float,
        rings: Float, lever: Float, bend: Float, strands: Float, ringSpread: Float,
        hardness: Float
    ) {
        let firm = eased.structure(measures, lever: lever, hardness: hardness)
        let firmPull = pull * ambience.formationPull(firm: firm) * rings
        uniforms.form.y = shape.lattice * firmPull
        uniforms.form.w = shape.columns * firmPull
        uniforms.formFirm = eased.firmness(
            measures, firm: firm, lattice: shape.lattice, columns: shape.columns)
        uniforms.formBend = eased.bend(measures, lever: bend)
        uniforms.lines.x = StrandLength.uniform(strands)
        uniforms.lines.y = RingSpread.uniform(ringSpread)
    }

    /// What the formation's pull is multiplied by: 1 away from the clump line, falling to
    /// `ringsLeast` as the occupancy falls to it, by the share of rings in the shape.
    static func ringsGive(occupancy: Float?, clumped: Float, rings: Float) -> Float {
        guard let occupancy, clumped > 0 else { return 1 }
        let room = min(max((occupancy - clumped) / (Self.ringsRoom * clumped), 0), 1)
        return 1 - rings * (1 - room) * (1 - Self.ringsLeast)
    }
    /// How far above the clump line, as a share of it, the rings start to give, and the least
    /// of their pull they keep.
    static let ringsRoom: Float = 0.5
    static let ringsLeast: Float = 0.3

    /// The occupancy a field form hard music holds present counts as at least, whose light
    /// is about four times the ribbons', as a calm track's spread flock's is (ADR 0359).
    static let heldOccupancy: Float = 0.5

    /// What the brightness is multiplied by at `occupancy`: the same light spread over more
    /// of the picture dims it, so it rises with the occupancy over the ribbons' to `power`,
    /// and never falls below 1, since a clump is already bright.
    static func occupancyLight(_ occupancy: Float, power: Float) -> Float {
        min(max(pow(occupancy / ribbonOccupancy, power), 1), mostOccupancyLight)
    }

    /// Puts each orb's center and radius on the target, in pixels from the top left.
    func project(_ viewProjection: simd_float4x4, width: Float, height: Float) {
        for index in orbs.orbs.indices {
            let place = Self.place(
                of: orbs.orbs[index].center, viewProjection, width: width, height: height)
            orbs.setScreen(index, place)
        }
    }

    /// A sphere's center on a `width` by `height` target, in pixels from the top left, and its
    /// radius in pixels; a radius of 0, which the last pass skips, for one closer than the near
    /// plane, where dividing by its depth would give it a huge radius or flip it.
    static func place(
        of center: SIMD4<Float>, _ viewProjection: simd_float4x4, width: Float, height: Float
    ) -> SIMD3<Float> {
        let clip = viewProjection * SIMD4(center.x, center.y, center.z, 1)
        guard clip.w > FlockCamera.nearPlane else { return .zero }
        // Row 1 of viewProjection is `(1 / tan(fovY / 2)) * cameraUp`; its length is the
        // vertical projection scale at every orientation, including overhead and inverted.
        let yScale = simd_length(
            SIMD3(
                viewProjection.columns.0.y, viewProjection.columns.1.y, viewProjection.columns.2.y))
        return SIMD3(
            (clip.x / clip.w * 0.5 + 0.5) * width, (0.5 - clip.y / clip.w * 0.5) * height,
            center.w * yScale * 0.5 * height / clip.w)
    }

    /// The most light the last pass leaves out of a pixel past the orbs' reach: under half the
    /// first step of an 8-bit sRGB code over black.
    static let orbFloor: Float = 1.0 / 8192

    /// How far `orb`, one of `count`, draws in the last pass with `u`, in its radii: where its
    /// core, halo and burst have each fallen under their share of `orbFloor`, never past
    /// `orbDrawnRadii`. An orb not drawn reaches nowhere.
    static func orbReach(_ orb: Orb, of count: Int, _ u: FlockUniforms) -> Float {
        let least = orbFloor / (3 * Float(max(count, 1)))
        let color = SIMD3(orb.color.x, orb.color.y, orb.color.z)
        let core = simd_mix(color, SIMD3(repeating: 1), SIMD3(repeating: u.look.w))
        let strength = abs(orb.axis.w)
        // The log of how far over the floor a term starts, 0 for one that starts under it.
        func spread(_ top: Float) -> Float { top > least ? log(top / least) : 0 }
        var reach = max(
            u.orbLook.y * spread(core.max() * strength * u.orbLook.x).squareRoot(),
            u.orbLook.w * spread(color.max() * strength * u.orbLook.z))
        let pulse = orb.color.w
        if pulse > 0 && u.burst.x != 0 {
            let age = 1 - pulse
            let ring = spread(core.max() * strength * u.burst.x * pulse * pulse * pulse)
            if ring > 0 {
                reach = max(
                    reach,
                    u.orbLook.y + u.burst.y * age + u.burst.z * (1 + 2 * age) * ring.squareRoot())
            }
        }
        return min(reach, Self.orbDrawnRadii)
    }

    /// How many of the orbs, by their `reaches`, the last pass loops over: up to the last that
    /// reaches anywhere, none while no orb is drawn.
    static func orbsReaching(_ reaches: some BidirectionalCollection<Float>) -> Int {
        guard let last = reaches.lastIndex(where: { $0 > 0 }) else { return 0 }
        return reaches.distance(from: reaches.startIndex, to: last) + 1
    }

    /// Sets each orb's `orbReach` at `index` through `set`, from the stack, and `u`'s orbs to
    /// those up to the last that reaches anywhere, so the last pass loops over none while no orb
    /// is drawn.
    func setOrbReaches(
        _ set: (UnsafeRawPointer, Int, Int) -> Void, _ u: inout FlockUniforms, index: Int
    ) {
        let count = orbs.orbs.count
        withUnsafeTemporaryAllocation(of: Float.self, capacity: max(count, 1)) { reaches in
            reaches.initialize(repeating: 0)
            for (at, orb) in orbs.orbs.enumerated() {
                reaches[at] = Self.orbReach(orb, of: count, u)
            }
            u.orbShape.z = Float(Self.orbsReaching(reaches))
            set(reaches.baseAddress!, reaches.count * MemoryLayout<Float>.size, index)
        }
    }
}
