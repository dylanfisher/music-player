import Analysis
import Foundation

/// Every value that shapes the flock's motion or picture, and the switches that each isolate
/// one suspect for a jerky picture (ADR 0245). This is the one definition: the renderer, the
/// orbs, the shaders (as uniforms), the tuning panel's rows, the text Copy Settings writes and
/// the tests all read a parameter's range and default from here. The identifier is the case's
/// name, which the text and the presets file use.
package enum Tune: String, CaseIterable {
    // Diagnostics: each switch takes one suspect out of the picture.
    case timestep, streaks, softLimits, sceneCap, upscale, trails, orbForces, orbDrawing
    case cameraOrbit, halving
    // Audio.
    case audio, audioSmoothing, toneTune, toneHz, toneLevel, toneRate
    // The flock.
    case alignment, cohesion, separation, crowdDensity, flowStrength, flowSpeed, flowScale
    case centerPull, boundPull, topSpeed, lowestSpeed, headroom, speedKnee, forceScale, levelPace,
        speedSpread, selfHeld, holdRange, localOrder, flockOrder, densityDrag
    // The swarm's own physics (ADR 0259).
    case swarmJitter, slimeTrails, cellEscape, cellBranch, cellExplode, speciesLife, speciesBands
    case planetGravity, populations
    // The orbs' forces and paths.
    case orbAttraction, orbRepulsion, orbShell, orbSpin, orbReach, onsetKick, onsetStrength
    case onsetSwell, orbAttack, orbEase, idleStrength, bandStrength, orbRadius, bandSwell
    case pathRadius, pathSpeed, orbCount
    // Spread, and what hits the flock.
    case spread, spreadDensity, spreadSeparation, spreadFlowScale, spreadFlowSpeed
    case shockKick, shockSpeed, shockWidth, shockReach, minorShocks, chainLightning
    case kickRipples, rippleSpeed, excitationWaves, kickWave, kickWaveSpeed, kickWaveWidth
    case kickWavePush, thumpPush, kickSpeedAllowance, kickThrow, hitsTravel, hitTravelSpeed
    case flashTravel, loopHits, riffReturns, hitsOnTime, hitFigures, hitRests
    case snareTwist, snareTwistPush, snareSpeedAllowance, snareParts, buildRise, buildRelease,
        hatSparkle, pulseBreath, pulsePeriod, breathOnBeat, loneKick, drumPresence, steadySnare
    case hitLight, hitWhite, hitSpeed, hitSeconds, beatPulse, cameraPunch, kickHardness, thump
    case burstKick, burstSeconds, burstSpeed, eventAim
    case cometKick, cometDrag, cometRadius, cometWake, cometSeconds, cometGlow, occupiedDensity
    case spreadLight, stereoSpread, stereoOrbs, stereoSides, stereoLight, stereoTone, stereoHits
    // The director.
    case director, driftDepth, driftRate, sharedDrift, phraseLength, directorBurst, directorComet
    case directorShift, barAccent, clumpOccupancy, intensityLight, intensityWhite
    case burstIntensity, entranceRise, cometIntensity
    case dynamicSpread, dynamicSpeed, dynamicDistance, dynamicStreak, dynamicShocks, calmSlowing
    case slowBody, accentLift, partShare, pulseAnswer, acidRise, swellAnswer, spaceAnswer,
        drawnWiring, crashAnswer, momentAnswer, rhythmAnswer, turnAnswer, tomClapAnswer, arcAnswer,
        entranceAnswer, answerBudget, edgeHold, drumVerbs, swimmerShowings, breakIntensity,
        escapeStrands, edgePatches, tracerShowings, snareBarrage, praisedLeanings, echoAnswer,
        cellSplit, gritAnswer, cannon, hardForms, formClarity, hardViews, nearBreath,
        ikebana, wideCanvas, chainDetonation, missedDrops, dropActs, turnHold, fierceParts,
        loudLead, dropRunUp, dropVerbs, momentum, swellStir, wobbleRock, shapeMemory,
        bassNotes, bassLead, partLeads, catchRelease, speedTrails, spreadingFreeze, quietRest,
        lineStrands, leadLine, spokenWord, ownRhythm,
        slam, collision,
        snap, flyby,
        largerWorld, smallFlocks, manyFlocks, backgroundPart, lightDrain, shoaling,
        shakenFlocks, circlingFlocks, carriedLight, sungShape, turnGlint,
        listeningAreas, scenePressures
    case litShare, focusHold, ambientWind, hazeLayers, hazeBanks, ambientHold, ambientFade,
        slowDrift, calmLightCeiling
    case planFromMap, planLead, arrivalSwell, bassReturn, mapLead, cameraCuts, melodyColor
    case pianoNotes, pianoAnswers, riftPunch
    case ambientVariety, fieldTakeovers, fieldExcitement, macroEvents
    // The look.
    case formation, palette, brightnessLaw, cameraMove, orbArrangement, directorOrbs, trackCast
    case formationPull, shapeShare, formAndField, calmStructure, latticeBend, strandLength,
        ringSpread, formVariety, formationLight, edgeSwing, coilFamily, cymaticsBands, novaBurst,
        jetEntrainment, jetGirth, jetKink, jetBillows,
        terrainBend, terrainSaddle, terrainTwist, terrainWaves, terrainPulls, shapeProportions,
        bodyThrow,
        edgeBand, boundOutline, fineStructure, focalShell, filaments, filamentTear, swimmers,
        swimmersFeel, swimmersJoin, swimmerMusic
    case selfStir, orbPairing, orbFade, lookEase, lookBlend,
        monoAccents, strobe, takeoverZoom
    case takeoverSprites, cometSpin, cometSpinSeconds
    // The audition's steps (ADR 0447), how much the director weighs the looks kept in it
    // (ADR 0451), and the evolving style (ADR 0452).
    case rollStep, keptLooks, evolvingStyle
    // The look mingle.
    case mingleBars, mingleChurn, mingleLoose, mingleEdge, mingleLength, minglePatches,
        mingleHold, formSpread
    // The particles' look.
    case particles, streakFrames, longestStreak, spriteWidth, denseGrain, brightness, whiteHot,
        heat, tracers
    case trailSeconds, slowTrails, slowTrailSeconds, trailSpeed, tracerLength, tailFade
    case darkTrails, trailVariety, trailBias, slowTrailLight, slowTrailSpread
    // The orbs' light.
    case coreLight, coreSize, coreWhite, haloLight, haloReach, ringLight, ringWidth, ringTravel
    case ringRays
    // Color.
    case baseHue, hueBand, hueDriftSeconds, hueStep, saturation
    case heatColor, trailCooling, depthHue, densityRamp, keyColor, chordsAhead, timbreColor
    case elementColor, colorSchemes, schemeDraw, schemeHue, inheritedColor
    case leadVoice, melodyPath, voiceFigure
    // The camera.
    case orbitSpeed, cameraDistance, fieldOfView, cameraTurnCeiling, cameraRollCeiling
    case cameraGlide, cameraPace, cameraExplore, loopCuts, microCuts, cameraArcs
    case cameraFlocks
    case insideNeedsForm
    // The scene and the tone curve.
    case sceneMegapixels, knee, whiteCeiling, accentMargin, hdrHighlights, denseLight

    /// The panel's sections, in order.
    package enum Group: String, CaseIterable {
        case diagnostics = "Diagnostics"
        case audio = "Audio"
        case flock = "Flock"
        case orbs = "Orbs"
        case events = "Spread and Events"
        case director = "Director"
        case look = "Look"
        case mingle = "Look Mingle"
        case particles = "Particles"
        case orbLight = "Orb Light"
        case color = "Color"
        case camera = "Camera"
        case scene = "Scene"
    }

    package enum Kind: Equatable {
        /// A number in `range`, in `unit` (empty for none).
        case number(ClosedRange<Double>, default: Double, unit: String)
        /// One of `options`, each an identifier and a label; the value is the index.
        case choice([Option], default: Int)
        /// On or off; the value is 1 or 0.
        case toggle(default: Bool)
    }

    package struct Option: Equatable {
        package var id: String
        package var label: String
    }

    package var label: String { spec.label }
    package var group: Group { spec.group }
    package var kind: Kind { spec.kind }

    /// Whether changing it rebuilds buffers or resets state, so it can't change per frame: the
    /// A/B hold of the defaults leaves these at the tuned values.
    var isStructural: Bool {
        switch self {
        case .particles, .sceneCap, .sceneMegapixels, .audio: true
        default: false
        }
    }

    /// Whether its slider moves by equal ratios, as pitch is heard. Its resolution is then 1,
    /// fine enough at the low end, where a thousandth of the range is not.
    package var isLogarithmic: Bool { self == .toneHz }

    /// The value it starts at, as `TuningValues` stores it.
    package var defaultValue: Double { Self.numbers[place].defaultValue }

    /// The lowest and highest values it takes.
    package var range: ClosedRange<Double> { Self.numbers[place].range }

    /// The finest change a number takes, about a thousandth of its range, so the text that
    /// carries it and the slider that sets it agree on the value; 1 for a choice or switch.
    var resolution: Double { Self.numbers[place].resolution }

    /// Its place in `specs` and `numbers`: the two bytes that tell the cases apart, as a number
    /// under the count of them (`placed` checks). With 256 cases or fewer they would be one byte,
    /// and this would trap. One call, since a debug build pays for each.
    var place: Int { Int(unsafeBitCast(self, to: UInt16.self)) }

    /// Every parameter, each at its place.
    static let placed: [Tune] = {
        let placed = allCases.sorted { $0.place < $1.place }
        precondition(
            placed.indices.allSatisfy { placed[$0].place == $0 }, "the places have gaps")
        return placed
    }()

    /// By its place: a frame looks up hundreds, and the identifier's text hashes slowly (ADR 0581).
    package func hash(into hasher: inout Hasher) { hasher.combine(place) }

    /// What a frame reads hundreds of times, made once: a choice's spec allocates its options.
    private static let specs = placed.map(\.made)
    private static let numbers = placed.map {
        Numbers(specs[$0.place], isLogarithmic: $0.isLogarithmic)
    }

    /// A spec's figures.
    private struct Numbers {
        var defaultValue: Double
        var range: ClosedRange<Double>
        var resolution = 1.0

        init(_ spec: Spec, isLogarithmic: Bool) {
            switch spec.kind {
            case .number(let range, let value, _):
                (defaultValue, self.range) = (value, range)
                let span = range.upperBound - range.lowerBound
                resolution = isLogarithmic ? 1 : pow(10, floor(log10(span / 1000)))
            case .choice(let options, let index):
                (defaultValue, range) = (Double(index), 0...Double(options.count - 1))
            case .toggle(let on): (defaultValue, range) = (on ? 1 : 0, 0...1)
            }
        }
    }

    private static let framesUnit = "× frame"

    private struct Spec {
        var label: String
        var group: Group
        var kind: Kind
    }

    private static func number(
        _ label: String, _ group: Group, _ range: ClosedRange<Double>, _ value: Double,
        _ unit: String = ""
    ) -> Spec {
        Spec(label: label, group: group, kind: .number(range, default: value, unit: unit))
    }

    private static func choice<Choice: TuneChoice>(
        _ label: String, _ group: Group, _ value: Choice
    ) -> Spec {
        let options = Choice.allCases.map { Option(id: $0.rawValue, label: $0.label) }
        return Spec(
            label: label, group: group,
            kind: .choice(options, default: Choice.allCases.firstIndex(of: value)!))
    }

    private static func toggle(_ label: String, _ group: Group, _ on: Bool = true) -> Spec {
        Spec(label: label, group: group, kind: .toggle(default: on))
    }

    private var spec: Spec { Self.specs[place] }

    private var made: Spec {
        switch self {
        case .timestep: Self.choice("Timestep", .diagnostics, TimestepMode.smoothed)
        case .streaks: Self.choice("Streaks", .diagnostics, StreakMode.joined)
        case .softLimits: Self.toggle("Soft speed limits", .diagnostics, true)
        case .sceneCap: Self.toggle("Cap the scene's size", .diagnostics, false)
        case .upscale: Self.choice("Upscale filter", .diagnostics, UpscaleFilter.linear)
        case .trails: Self.toggle("Trails", .diagnostics, false)
        case .orbForces: Self.toggle("Orbs' forces", .diagnostics)
        case .orbDrawing: Self.toggle("Draw the orbs", .diagnostics, false)
        case .cameraOrbit: Self.toggle("Camera orbit", .diagnostics)
        case .halving: Self.toggle("Halve particles when late", .diagnostics, false)

        case .audio: Self.choice("Audio", .audio, AudioMode.live)
        // A level that changes every frame would change the flock's top speed every frame.
        case .audioSmoothing: Self.number("Smoothing", .audio, 0...1, 0, "s")
        // The tone generator, heard while Audio is Tones (`ToneSource`).
        case .toneTune: Self.choice("Tone tune", .audio, ToneTune.hold)
        case .toneHz:
            Self.number(
                "Tone frequency", .audio, LiveAnalyzer.lowestHz...LiveAnalyzer.highestHz, 440, "Hz")
        case .toneLevel: Self.number("Tone level", .audio, -60...0, -12, "dB")
        case .toneRate: Self.number("Tone notes", .audio, 0...8, 2, "a second")

        // The density, in particles per cell over the mean of a full sphere, the flock
        // settles at: above it separation pushes out, below it cohesion pulls in.
        case .alignment: Self.number("Alignment to neighbors", .flock, 0...30, 0.09)
        case .cohesion: Self.number("Cohesion", .flock, 0...3, 0.19)
        case .separation: Self.number("Separation", .flock, 0...3, 1.615)
        case .crowdDensity: Self.number("Settling density", .flock, 1...20, 6, "per cell")
        case .flowStrength: Self.number("Flow strength", .flock, 0...3, 1.512)
        case .flowSpeed: Self.number("Flow speed", .flock, 0...1.5, 0.552, "u/s")
        case .flowScale: Self.number("Flow scale", .flock, 0.3...4, 1.3, "1/u")
        // Weak, so the flock stays centered without being pulled into a ball.
        case .centerPull: Self.number("Centering pull", .flock, 0...3, 0.4)
        case .boundPull: Self.number("Bounding pull", .flock, 0...30, 8)
        // The bound gives way to the flock's own pull on its outskirts toward where it is
        // densest around them (item 27, slice 2, `SelfHold`); 0 holds it by the bound, as
        // before. Hold Range is how far around a particle the flock sees itself.
        case .selfHeld: Self.number("Self-held", .flock, 0...1, 0)
        case .holdRange: Self.number("Hold range", .flock, 0.2...1.5, 0.6, "radii")
        // A spike: each particle's noise scaled by how ordered the flock is around it, so the
        // flock is not in one state everywhere. Over 0, aligned patches grow restless and
        // loose ones calm; under 0, order feeds itself. 0 is the one noise for all, as before.
        case .localOrder: Self.number("Local order", .flock, -2...2, 0)
        // How far the flock is put at its transition between a stream and a boil, the
        // alignment raised and the noise set from `FlockTransition` (`FlockOrder`); the
        // director then moves Local Order by the part. 0 is the flock as before.
        case .flockOrder: Self.number("Flock order", .flock, 0...1, 1)
        // How far each particle's top and lowest speed follow the density round it, so a dense
        // body moves slowly and a lone particle flies (`DensityDrag`); 0 is the flock as before.
        case .densityDrag: Self.number("Density drag", .flock, 0...1, 1)
        case .topSpeed: Self.number("Top speed", .flock, 0.05...2, 0.45, "u/s")
        case .lowestSpeed: Self.number("Lowest speed", .flock, 0...1, 0.15, "u/s")
        // The soft limits' highest ceiling, times the top speed, and the speed the fast few's
        // clip starts bending at, times the flock's pace (ADR 0294).
        case .headroom: Self.number("Speed headroom", .flock, 1...4, 2, "×")
        case .speedKnee: Self.number("Speed knee", .flock, 0.3...0.95, 0.9, "×")
        // What the steering forces are multiplied by with soft limits on, which calm music
        // lowers (ADR 0294).
        case .forceScale: Self.number("Force scale", .flock, 0.05...2, 1, "×")
        case .levelPace: Self.number("Level raises top speed", .flock, 0...3, 0.4, "×")
        case .speedSpread: Self.number("Speed spread", .flock, 0...1.5, 0.65)
        // The swarm's own physics (ADR 0259), each 0 for none and then free: noise against the
        // alignment around the flocking phase transition, the slime trail particles follow,
        // dense cells that swim off, branch and burst, species that chase each other, and
        // planets' gravity around the orbs.
        case .swarmJitter: Self.number("Order and disorder", .flock, 0...2, 0.5)
        case .slimeTrails: Self.number("Slime trails", .flock, 0...1, 0.3)
        case .cellEscape: Self.number("Escaping cells", .flock, 0...1, 0.3)
        case .cellBranch: Self.number("Cell branching", .flock, 0...1, 0.5)
        case .cellExplode: Self.number("Cell explosions", .flock, 0...1, 0.4)
        case .speciesLife: Self.number("Species life", .flock, 0...1, 0.5)
        case .speciesBands: Self.number("Species follow bands", .flock, 0...2, 0.5)
        case .planetGravity: Self.number("Planetary gravity", .flock, 0...1, 0.3)
        // ADR 0457: the species as the map's bass, voice and drums (`Populations`); 0 as before.
        case .populations: Self.number("Populations", .flock, 0...1, 0)

        // Forces in world units per second squared at full strength, shapes in orb radii.
        case .orbAttraction: Self.number("Attraction", .orbs, 0...5, 0.5)
        case .orbRepulsion: Self.number("Repulsion", .orbs, 0...30, 13.37)
        // Where repulsion gives way to attraction: particles gather in a shell there.
        case .orbShell: Self.number("Shell radius", .orbs, 0.5...6, 2.2, "radii")
        case .orbSpin: Self.number("Rotation", .orbs, 0...15, 5.83)
        // The force falls off as e^(−(d/reach)²).
        case .orbReach: Self.number("Falloff reach", .orbs, 1...20, 7, "radii")
        case .onsetKick: Self.number("Onset kick", .orbs, 0...20, 5.96)
        case .onsetStrength: Self.number("Onset strength", .orbs, 0...3, 0.183)
        case .onsetSwell: Self.number("Onset swell", .orbs, 0...3, 0.111)
        // How long an orb's shape and push take to follow an onset, and its band energy.
        case .orbAttack: Self.number("Onset attack", .orbs, 0...0.3, 0.04, "s")
        case .orbEase: Self.number("Band easing", .orbs, 0...1, 0.25, "s")
        case .idleStrength: Self.number("Idle strength", .orbs, 0...2, 0.3)
        case .bandStrength: Self.number("Band strength", .orbs, 0...3, 0.9)
        case .orbRadius: Self.number("Radius at rest", .orbs, 0.01...0.3, 0.07, "u")
        case .bandSwell: Self.number("Band swell", .orbs, 0...3, 0.6)
        case .pathRadius: Self.number("Path radius", .orbs, 0...1, 0.722, "u")
        case .pathSpeed: Self.number("Path speed", .orbs, 0...5, 1, "×")
        case .orbCount:
            Self.number("Orbs", .orbs, Double(Orbs.fewest)...Double(Orbs.most), 4)

        // From 0, the ribbons the flock and orbs make, to 1, a field the particles fill
        // evenly and nearly rest in: cohesion, alignment, the orbs' attraction and spin, the
        // centering pull and the lowest speed fall to 0 and these take over.
        case .spread: Self.number("Spread", .events, 0...1, 0)
        case .spreadDensity:
            Self.number("Spread settling", .events, 0.5...6, 1, "per cell")
        case .spreadSeparation:
            Self.number("Separation at full spread", .events, 1...6, 3, "×")
        case .spreadFlowScale: Self.number("Flow scale at full spread", .events, 1...6, 3, "×")
        case .spreadFlowSpeed: Self.number("Flow speed at full spread", .events, 0...1, 0.2, "×")
        // The speed a shell adds to what it passes, at its start; it fades as it widens.
        case .shockKick: Self.number("Shock kick", .events, 0...5, 1, "u/s")
        case .shockSpeed: Self.number("Shock speed", .events, 0.5...6, 2, "u/s")
        case .shockWidth: Self.number("Shock width", .events, 0.02...0.5, 0.08, "u")
        case .shockReach: Self.number("Shock reach", .events, 0.3...3, 1.5, "u")
        case .minorShocks: Self.number("Mid and high shocks", .events, 0...1, 0.3, "×")
        // How often and how bright an arc jumps between the orbs on a big accent or a drop
        // (ADR 0258); 0 draws none and costs nothing.
        case .chainLightning: Self.number("Chain lightning", .events, 0...1, 0.5)
        // A kick reaches a particle after its distance over the ripple's speed, and a kick's
        // excitation travels through the dense parts as a front that stops at a gap
        // (ADR 0259).
        case .kickRipples: Self.number("Kick ripples", .events, 0...1, 0.5)
        case .rippleSpeed: Self.number("Ripple speed", .events, 0.5...8, 2.5, "u/s")
        case .excitationWaves: Self.number("Excitation waves", .events, 0...1, 0.4)
        // A kick the drums tracker hears sends a front from the flock's center across its whole
        // body, a dense lit band (ADR 0286); 0 sends none, and the picture is as before.
        case .kickWave: Self.number("Kick wave", .events, 0...1, 0.8)
        case .kickWaveSpeed: Self.number("Kick wave speed", .events, 1...8, 2, "radii/s")
        case .kickWaveWidth: Self.number("Kick wave width", .events, 0.1...1, 0.4, "radii")
        // The kick's wave and thump are forces in the steer pass (ADR 0292): how hard each
        // pushes, and the share of the speed they add that may pass the top speed.
        case .kickWavePush: Self.number("Kick wave push", .events, 0...4, 1, "×")
        case .thumpPush: Self.number("Thump push", .events, 0...4, 1, "×")
        case .kickSpeedAllowance: Self.number("Kick speed allowance", .events, 0...1, 1)
        // A snare the drums tracker hears sends a thin front across the frame that shoves what
        // it passes up or down (ADR 0296); 0 sends none, as before.
        case .snareTwist: Self.number("Snare twist", .events, 0...1, 0.8)
        case .snareTwistPush: Self.number("Snare twist push", .events, 0...4, 1, "×")
        case .snareSpeedAllowance: Self.number("Snare speed allowance", .events, 0...1, 1)
        // What the weights of the looks whose snare throws a part of the body, not the whole,
        // are multiplied by (ADR 0442); 0 throws the whole body on every look, as before.
        case .snareParts: Self.number("Snare parts", .events, 0...1, 1)
        // Over a build the flock gathers to its center and winds about the line of sight,
        // faster toward the drop, and is let go at it (ADR 0325); 0 does neither, as before.
        case .buildRise: Self.number("Build rise", .events, 0...1, 1)
        // At the drop the flock the build gathered is thrown outward, as hard as it had
        // gathered (ADR 0325); 0 throws none.
        case .buildRelease: Self.number("Build release", .events, 0...2, 1, "×")
        // A hat the drums tracker hears jolts a scattered share of the flock a little way and
        // back, lit (ADR 0326); 0 jolts none, as before.
        case .hatSparkle: Self.number("Hat sparkle", .events, 0...1, 0.8)
        // With the beat clock locked and no kick heard, the flock breathes out and in once a
        // beat (ADR 0327); 0 breathes none, as before.
        case .pulseBreath: Self.number("Pulse breath", .events, 0...1, 1)
        // The director draws the beat's background pulse a period with each look (ADR 0429);
        // this scales it, and 0 holds it at a beat, as before.
        case .pulsePeriod: Self.number("Pulse period", .events, 0...4, 1, "×")
        // A heavy kick heard over little else, as in a breakdown, hits as hard as a loud part's
        // kick; 0 leaves it to the drive, as before.
        // A breath of one beat is out early in the beat, not at its middle; 0 swells over the
        // first half, as before.
        case .breathOnBeat: Self.number("Breath on the beat", .events, 0...1, 1)
        case .loneKick: Self.number("Lone kick", .events, 0...2, 1.5, "×")
        // Drums heard in a part hit at a size of their own however quiet the mix; 0 leaves them to
        // the part's energy, as before.
        case .drumPresence: Self.number("Drum presence", .events, 0...1, 1)
        // Every snare of a punchy, sparse drum passage answers at least at a plain size; 0
        // leaves each to the part's kick and the budget, as before.
        case .steadySnare: Self.number("Steady snare", .events, 0...1, 1)
        // Each kick's wave throws the particles each their own way, a short push; 0 throws
        // none, as before.
        case .kickThrow: Self.number("Kick throw", .events, 0...2, 1.5, "×")
        // The kick's throw enters the body at a point and crosses it through the density grid,
        // each particle thrown as the front reaches it (ADR 0445); 0 throws every particle at
        // once, as before. Hit Speed is the front's speed in the body's widths a beat.
        case .hitsTravel: Self.number("Hits travel", .events, 0...1, 0)
        case .hitTravelSpeed: Self.number("Hit speed", .events, 0.25...6, 3, "widths/beat")
        // How far a loop's hits take again what they drew the round before (ADR 0630).
        case .loopHits: Self.number("Loop hits", .events, 0...1, 1)
        // How far a riff that comes back after a break takes again what it drew (ADR 0641).
        case .riffReturns: Self.number("Riffs return", .events, 0...1, 1)
        // How far a drum the map holds is answered when it sounds, not when it is told (ADR 0634).
        case .hitsOnTime: Self.number("Hits on time", .events, 0...1, 1)
        // How much larger a drum out of the figure it falls in is answered (ADR 0637).
        case .hitFigures: Self.number("Hits by figure", .events, 0...1, 1)
        // How still the flock comes just before a heavy hit that nothing leads into (ADR 0637).
        case .hitRests: Self.number("Rest before a hit", .events, 0...1, 1)
        // A light on each answered kick and snare that spreads from the densest cell near it
        // through the dense cells, fading as it goes (ADR 0460); 0 lights none, as before.
        case .flashTravel: Self.number("Flash travel", .events, 0...1, 1)
        // A particle an event hits glows and may go faster than the top speed, both fading.
        case .hitLight: Self.number("Light when hit", .events, 0...20, 3, "×")
        // Toward white, so a hit shows where the flock is already as bright as SDR goes.
        case .hitWhite: Self.number("Whiteness when hit", .events, 0...1, 0.8)
        case .hitSpeed: Self.number("Top speed when hit", .events, 1...20, 8, "×")
        case .hitSeconds: Self.number("Hit fade time", .events, 0.05...3, 0.35, "s")
        case .beatPulse: Self.number("Beat brightness pulse", .events, 0...1, 0.3, "×")
        // The field of view narrows by this share on a low onset.
        case .cameraPunch: Self.number("Beat camera punch", .events, 0...0.2, 0, "×")
        case .kickHardness: Self.number("Kick hardness", .events, 0...4, 1.5, "×")
        // How far out from the center a full kick pushes every particle drawn, for a few
        // frames, as a share of its distance.
        case .thump: Self.number("Kick thump", .events, 0...0.3, 0.05, "×")
        case .burstKick: Self.number("Burst kick", .events, 0...8, 0.8, "u/s")
        case .burstSeconds: Self.number("Burst scatter time", .events, 0.5...10, 3, "s")
        case .burstSpeed: Self.number("Top speed in a scatter", .events, 1...20, 2.5, "×")
        // How far from the center a burst starts and a comet passes, at most.
        case .eventAim: Self.number("Event aim", .events, 0...1, 0.35, "u")
        case .cometKick: Self.number("Comet kick", .events, 0...20, 16, "u/s")
        // The share of a comet's kick that drags along its path, the rest pushing out.
        case .cometDrag: Self.number("Comet drag", .events, 0...1, 0.35)
        case .cometRadius: Self.number("Comet radius", .events, 0.05...0.6, 0.35, "u")
        // How far behind its head a comet keeps pushing, fading to nothing at the end.
        case .cometWake: Self.number("Comet wake", .events, 0...3, 1, "u")
        case .cometSeconds: Self.number("Comet crossing time", .events, 0.3...4, 1, "s")
        // How much brighter, and whiter, the particles at a comet's head are.
        case .cometGlow: Self.number("Comet head light", .events, 0...20, 6, "×")
        // A cell counts toward the occupancy from this density, over the mean of a full
        // sphere.
        case .occupiedDensity: Self.number("Occupied cell density", .events, 0.05...4, 0.25)
        // The same light spread over more of the picture dims it, so the brightness rises
        // with the occupancy over the ribbons' to this power.
        case .spreadLight: Self.number("Light follows occupancy", .events, 0...2, 1.5)
        // The stereo image's share of the spread and of the orbs' place (ADR 0320).
        case .stereoSpread: Self.number("Stereo width spreads", .events, 0...1, 1)
        case .stereoOrbs: Self.number("Orbs follow the pan", .events, 0...1, 1)
        case .stereoSides: Self.number("Stereo pulls the sides", .events, 0...1, 0)
        // The stereo image in light, colour and the hits' sides (ADR 0444); 0 for none.
        case .stereoLight: Self.number("Stereo lights its side", .events, 0...1, 1)
        case .stereoTone: Self.number("Stereo tints the sides", .events, 0...1, 1)
        case .stereoHits: Self.number("Hits start on their side", .events, 0...1, 1)

        // The values the director moves around the panel's, how far and how fast, and how
        // hard its events hit (ADR 0246).
        case .director: Self.toggle(Group.director.rawValue, .director)
        case .driftDepth: Self.number("Drift depth", .director, 0...1, 0.6)
        case .driftRate: Self.number("Drift rate", .director, 0...4, 1, "×")
        // How far the values that shape the body drift together (ADR 0585); 0 leaves each to a
        // clock of its own, as before.
        case .sharedDrift: Self.number("Shared drift", .director, 0...1, 1)
        case .phraseLength: Self.choice("Phrase length", .director, PhraseLength.beats16)
        case .directorBurst: Self.number("Phrase and drop bursts", .director, 0...2, 1, "×")
        case .directorComet: Self.number("Phrase comets", .director, 0...2, 1, "×")
        // How far a phrase's jump of hue, flip or change of spread goes.
        case .directorShift: Self.number("Phrase shifts", .director, 0...2, 1, "×")
        case .barAccent: Self.number("Bar accent", .director, 0...1, 0.5)
        // Under this occupancy for four seconds the flock is clumped, and an event breaks
        // it up.
        case .clumpOccupancy: Self.number("Clumped below occupancy", .director, 0...0.5, 0.1)
        // In stops: at 1 the most intense part of a song is twice as bright as its middle;
        // the quietest dims by a third of that.
        case .intensityLight:
            Self.number("Intensity to light", .director, 0...3, 1.5, "stops")
        case .intensityWhite: Self.number("Intensity to whiteness", .director, 0...1, 0.6)
        // A drop or an entrance bursts only when the fast intensity reaches this.
        case .burstIntensity: Self.number("Bursts from intensity", .director, 0...1, 0.6)
        // How far the fast intensity's mix must rise within about two beats to be an entrance.
        case .entranceRise: Self.number("Entrance rise", .director, 0.05...0.8, 0.2)
        case .cometIntensity: Self.number("Comets from intensity", .director, 0...1, 0.5)
        // How far the intensity moves each: quiet against loud (ADR 0247).
        case .dynamicSpread: Self.number("Quiet spreads the flock", .director, 0...1, 1)
        case .dynamicSpeed: Self.number("Intensity to speed", .director, 0...3, 1.2, "stops")
        case .dynamicDistance:
            Self.number("Quiet pulls camera back", .director, 0...3, 0, "u")
        case .dynamicStreak:
            Self.number("Intensity to streaks", .director, 0...2, 0.6, "stops")
        case .dynamicShocks: Self.number("Quiet weakens shocks", .director, 0...1, 0.8)
        case .calmSlowing: Self.number("Calm slows the motion", .director, 0...0.9, 0.6)
        // The share of calm music's slow body a track that isn't calm takes, its accents
        // left at their own pace (plan item 29); 0 leaves its body's pace as it was.
        case .slowBody: Self.number("Slow body", .director, 0...1, 0)
        // How much the accents gain while Slow Body slows the body (plan item 29).
        case .accentLift: Self.number("Accent lift", .director, 0...1, 0.5)
        // How far the director's behaviour follows the part playing, not the whole track
        // (ADR 0461); 0 reads the track's traits alone.
        case .partShare: Self.number("Part share", .director, 0...1, 0.35)
        // How much the flock answers the map's pulse stretches, sidechain to a Reese bass's
        // beating, at their own rate (ADR 0465); 0 leaves them unanswered.
        case .pulseAnswer: Self.number("Pulse answer", .director, 0...1, 1)
        // How much an acid line's opening filter brightens the flock and hardens its white
        // edge (ADR 0465); 0 leaves the light alone.
        case .acidRise: Self.number("Acid rise", .director, 0...1, 1)
        // How much a synth swell brightens, saturates and hardens the flock as it rises
        // (ADR 0468); 0 leaves it unanswered.
        case .swellAnswer: Self.number("Swell answer", .director, 0...1, 1)
        // How much the part's reverb lengthens or shortens the trails (ADR 0471); 0 leaves
        // them alone.
        case .spaceAnswer: Self.number("Space answer", .director, 0...1, 1)
        // How far what the mids, the highs and the reverb move is drawn per track (ADR 0587);
        // 0 has the mids on the stirring, the highs on the streaks and the reverb on the
        // trails, as before.
        case .drawnWiring: Self.number("Drawn wiring", .director, 0...1, 1)
        // How much a crash lights and lets out the flock and a cymbal swell lifts the hats'
        // sparkle (ADR 0471); 0 leaves them unanswered.
        case .crashAnswer: Self.number("Crash answer", .director, 0...1, 1)
        // How much the map's largest hit, quietest point, fills and fake drops are answered
        // (ADR 0473); 0 leaves them unanswered.
        case .momentAnswer: Self.number("Moment answer", .director, 0...1, 1)
        // How much the rhythm the map reads under each section shapes the background pulse
        // (ADR 0474); 0 leaves it on every beat.
        case .rhythmAnswer: Self.number("Rhythm answer", .director, 0...1, 1)
        // How far its pulse falls on the section's own hits, not a pattern's places (ADR 0634).
        case .ownRhythm: Self.number("Own rhythm", .director, 0...1, 1)
        // How much a turn inside a section, a layer stepping down or up with no boundary,
        // loosens the flock or swells it (ADR 0472); 0 leaves turns unanswered.
        case .turnAnswer: Self.number("Turn answer", .director, 0...1, 1)
        // How much a tom throws a piece of the body round with its pitch and a clap flicks
        // light over the body's edge (ADR 0475); 0 leaves them unanswered.
        case .tomClapAnswer: Self.number("Tom and clap answer", .director, 0...1, 1)
        // How much the track's arc, dissonance, chord changes and loudness range lean the
        // cast, the looks' pace, the color's and the dynamic rows (ADR 0476); 0 leaves them.
        case .arcAnswer: Self.number("Arc answer", .director, 0...1, 1)
        // How much an instrument coming in, read from the map's sound names, takes the lead
        // for a few bars, and a crowd lightens the body (ADR 0479); 0 leaves them.
        case .entranceAnswer: Self.number("Entrance answer", .director, 0...1, 1)
        // How much a quiet part holds its answers back to one lead, the light on a hit most
        // (ADR 0482); 0 lets every answer fire whole in every part.
        case .answerBudget: Self.number("Answer budget", .director, 0...1, 1)
        // How far a hard part holds its edge hard for bars, then softens it over many
        // (ADR 0484); 0 leaves each showing's drawn edge.
        case .edgeHold: Self.number("Edge hold", .director, 0...1, 1)
        // How far each drum answers with its own verb, drawn per track, in place of light
        // (ADR 0487); 0 leaves every drum's answer as it was.
        case .drumVerbs: Self.number("Drum verbs", .director, 0...1, 1)
        // How often and how fully a showing makes the swimmers the field, the cloud thinned
        // and the frame wider (ADR 0488); 0 leaves each look's swimmers.
        case .swimmerShowings: Self.number("Swimmer showings", .director, 0...1, 1)
        // How often a showing of the cells or another compact body divides it over bars, the
        // smallest pieces going as swimmers (ADR 0509), and how hard; 0 leaves it whole.
        case .cellSplit: Self.number("Cell split", .director, 0...1, 1)
        // How often a showing of the rings is a cannon, a stream running down the hoops' axis
        // and back round them (ADR 0511), and how hard; 0 leaves the rings.
        case .cannon: Self.number("Cannon", .director, 0...1, 1)
        // How often a few unseen flat faces stand in the flock for a showing, on which some of
        // the particles settle and pile toward the edges (ADR 0514), and how hard; 0 for none.
        case .hardForms: Self.number("Hard forms", .director, 0...1, 1)
        // How far a figure is kept readable: the knot's and the strip's stream narrowed on calm
        // music, and the lens and the push between cuts let go on a hard track's quiet stretch
        // (ADR 0513); 0 leaves both.
        case .formClarity: Self.number("Form clarity", .director, 0...1, 1)
        // How far music that isn't calm shows the tunnel from its mouth, its walls held evenly,
        // and the mirror whole now and then (ADR 0531); 0 leaves both views as drawn.
        case .hardViews: Self.number("Hard views", .director, 0...1, 1)
        // How far calm music's particles ease apart and together over some bars where the camera
        // is close to the body or inside it (ADR 0517); 0 leaves the breath to the outline.
        case .nearBreath: Self.number("Near breath", .director, 0...1, 1)
        // How often a look holds the body off centre in an uneven composition with much of the
        // frame dark (ADR 0523), and how far; 0 leaves the body to its drift.
        case .ikebana: Self.number("Ikebana", .director, 0...1, 1)
        // How far the flock spreads along a picture across two displays (ADR 0538); 0 keeps it
        // the ball in the middle.
        case .wideCanvas: Self.number("Wide canvas", .director, 0...1, 1)
        // How often and how hard a fill, a roll or a run of drums sets off dense pockets of the
        // flock one after another (ADR 0540); 0 for none.
        case .chainDetonation: Self.number("Chain detonation", .director, 0...1, 1)
        // How often and how hard a big hit throws the body at an unseen surface (ADR 0562); 0 for
        // none.
        case .slam: Self.number("Slam", .director, 0...1, 1)
        // How often and how hard a track's largest drop throws two halves of the body together, and a
        // riser draws it out thin until it tears (ADR 0566); 0 for none.
        case .collision: Self.number("Collision", .director, 0...1, 1)
        case .snap: Self.number("Tension and snap", .director, 0...1, 1)
        case .flyby: Self.number("Heavy flyby", .director, 0...1, 1)
        // Whether a stop with a full return, and a swell's height by how much the music round it
        // swells (ADR 0560), is a drop where the map's sections name none; off, only the map's are.
        case .missedDrops: Self.toggle("Missed drops", .director)
        // The share of drops that keep the look on screen and act on it with the flock and the
        // camera (ADR 0543); 0 changes the look on each.
        case .dropActs: Self.number("Drops act on look", .director, 0...1, 1)
        // How far big answers wait for the turn of a track's steady cycle (ADR 0545); 0 for none.
        case .turnHold: Self.number("Wait for the turn", .director, 0...1, 1)
        case .fierceParts: Self.number("Fierce parts", .director, 0...1, 1)
        // How far a loud part's drums, or its guitar with none, take the picture, and how far the
        // hits before a drop harden and a hush there empties it (ADR 0556); 0 for neither.
        case .loudLead: Self.number("Loud takes the picture", .director, 0...1, 1)
        case .dropRunUp: Self.number("Run-up to a drop", .director, 0...1, 1)
        // How often a drop that keeps the look does more to it than its four acts (ADR 0546).
        case .dropVerbs: Self.number("Drop variety", .director, 0...1, 1)
        // How much spin a look that turns takes from what hits it, and keeps (ADR 0546).
        case .momentum: Self.number("Momentum", .director, 0...1, 1)
        // How hard a swell's noise stirs the flock, and its wobble rocks it (ADR 0550); 0 for none.
        case .swellStir: Self.number("Swell stirring", .director, 0...1, 1)
        case .wobbleRock: Self.number("Wobble rocking", .director, 0...1, 1)
        // How deep the marks hits leave in the shape are (ADR 0551); 0 for none.
        case .shapeMemory: Self.number("Shape memory", .director, 0...1, 1)
        // How hard each bass note heaves its own part of the body (ADR 0542); 0 for none.
        case .bassNotes: Self.number("Bass notes", .director, 0...1, 1)
        // How far a bass with the most to say leads the picture (ADR 0635).
        case .bassLead: Self.number("Bass lead", .director, 0...1, 1)
        // How far the other parts lead by the same measure (ADR 0635).
        case .partLeads: Self.number("Part leads", .director, 0...1, 1)
        // How far a region of the flock slows when it is caught (ADR 0547), and how far quiet music
        // lets the flock settle (ADR 0548); 0 for neither.
        case .catchRelease: Self.number("Catch and release", .director, 0...1, 1)
        // How long the streaks are that a catch's change of speed leaves (ADR 0589); 0 for none.
        case .speedTrails: Self.number("Speed trails", .director, 0...1, 1)
        // How readily a catch spreads from particle to particle instead (ADR 0589); 0 for never.
        case .spreadingFreeze: Self.number("Spreading freeze", .director, 0...1, 1)
        case .quietRest: Self.number("Settle in quiet", .director, 0...1, 1)
        // How far one synth line moves each strand of a look on its own (ADR 0554); 0 for none.
        case .lineStrands: Self.number("Strands follow a line", .director, 0...1, 1)
        // How far a lead guitar, synth or horn has a part of the flock of its own (ADR 0557).
        case .leadLine: Self.number("Lead line", .director, 0...1, 1)
        // As far as someone speaks with no music, no drops and one body the words move (ADR 0598).
        case .spokenWord: Self.number("Spoken word", .director, 0...1, 1)
        // How far a dense break of snares, rolls and fills reads as hard, as a drop's part does
        // (ADR 0489); 0 leaves the part's own hardness.
        case .breakIntensity: Self.number("Break intensity", .director, 0...1, 1)
        // How often, how far and how hard some showings pull thin strands of particles far
        // out of the body on one side (ADR 0490); 0 draws none.
        case .escapeStrands: Self.number("Escape strands", .director, 0...1, 1)
        // How many of the particles a hit, a throw or an escape sends out may leave the body and
        // live past the flock's old edge (ADR 0573); 0 stops them all there.
        case .largerWorld: Self.number("Larger world", .director, 0...1, 1)
        // How often flocks of their own gather out there, and how many more particles they may take
        // (ADR 0603); 0 leaves what is out there without any.
        case .smallFlocks: Self.number("Flocks of their own", .director, 0...1, 1)
        // How much of the body may part from it as flocks that live by themselves (ADR 0629); 0
        // keeps it one flock.
        case .manyFlocks: Self.number("Many flocks", .director, 0...1, 1)
        // How far those out there follow a part of the music the body shows least (ADR 0602); 0
        // leaves them to drift.
        case .backgroundPart: Self.number("Background part", .director, 0...1, 1)
        // How much light a hard kick takes from the cells near it, which pass the loss on to the
        // dense ones beside them (ADR 0607); 0 takes none.
        case .lightDrain: Self.number("Light drain", .director, 0...1, 1)
        // How far heavy hits feed the unseen predator the flocks dart from (ADR 0636); 0 not at all.
        case .shoaling: Self.number("Shoaling", .director, 0...1, 1)
        case .shakenFlocks: Self.number("Shaken Flocks", .director, 0...1, 1)
        // How far each particle answers a push by the part of the music it hears, which it hands on to
        // its neighbors (ADR 0640); 0 leaves the body one stuff.
        case .listeningAreas: Self.number("Listening areas", .director, 0...1, 1)
        // How far a section's change moves the flocks, the order, the spread and the light before the
        // form (ADR 0645); 0 offers every section a new form.
        case .scenePressures: Self.number("Scene pressures", .director, 0...1, 1)
        // How far those flocks turn on themselves or stream off, by size, in soft music (ADR 0642).
        case .circlingFlocks: Self.number("Circling Flocks", .director, 0...1, 1)
        // How far those flocks glow by the light they carry, and darken without any (ADR 0647).
        case .carriedLight: Self.number("Carried Light", .director, 0...1, 1)
        // How far the way a voice sings shapes the strands it reaches out with, and its rests make room
        // (ADR 0660).
        case .sungShape: Self.number("Sung Shape", .director, 0...1, 1)
        // How much light those flocks catch as they turn sharply (ADR 0661).
        case .turnGlint: Self.number("Turn Glint", .director, 0...1, 1)
        // How far a hit pushes only seeded patches of the form's boundary, each at its own
        // strength, the whole outline only in short bursts on fast hard music (ADR 0491); 0
        // pushes the whole outline on every hit.
        case .edgePatches: Self.number("Edge patches", .director, 0...1, 1)
        // How often some showings make a few long tracers the look over a dimmed body, likelier
        // on faster music (ADR 0500); 0 leaves the tracers as ADR 0434 has them.
        case .tracerShowings: Self.number("Tracer showings", .director, 0...1, 1)
        // How often a swell's peak draws a barrage, the snare throwing a comet on each hit for
        // a few bars (ADR 0501); 0 draws none.
        case .snareBarrage: Self.number("Snare barrage", .director, 0...1, 1)
        // Round 9's praised moments as leanings in the camera's draw (ADR 0502); off, the
        // camera's sizes, patterns and look round are drawn as before them.
        case .praisedLeanings: Self.toggle("Praised leanings", .director)
        // How much each repeat of a delay re-fires the answer its hit had, smaller and
        // elsewhere on the body (ADR 0506); 0 leaves a repeat to be heard as a hit.
        case .echoAnswer: Self.number("Echo answer", .director, 0...1, 1)
        // How much rougher the body is and how much harder its edge in the track's distorted
        // parts, and smoother and softer in its clean ones (ADR 0512); 0 leaves them alone.
        case .gritAnswer: Self.number("Grit answer", .director, 0...1, 1)
        // What calm music does over minutes (ADR 0248, 99i3).
        case .litShare: Self.number("Calm keeps the frame lit", .director, 0...0.95, 0.8)
        // How far the director leans the picture toward the focus figure's band (99u2,
        // ADR 0271).
        case .focusHold: Self.number("Focus hold", .director, 0...1, 1)
        case .ambientWind: Self.number("Calm haze drift", .director, 0...4, 1.2, "1/s")
        case .hazeLayers: Self.number("Haze layers", .director, 1...6, 3)
        case .hazeBanks: Self.number("Haze banks", .director, 0...3, 1.5)
        // How much calm tracks differ from each other, and the medium and fast tracks' field
        // takeovers (ADR 0257).
        case .ambientVariety: Self.number("Calm variety", .director, 0...1, 1)
        case .fieldTakeovers: Self.number("Field takeovers", .director, 0...2, 1)
        case .fieldExcitement: Self.number("Field excitement", .director, 0...2, 1)
        // How likely the rare macro-events are: the flock gathering into one shape and letting go
        // in an intro or before the largest drop (ADR 0259).
        case .macroEvents: Self.number("Macro-events", .director, 0...1, 0.5)
        case .ambientHold: Self.number("Calm look's longest hold", .director, 20...600, 210, "s")
        case .ambientFade: Self.number("Calm look's crossfade", .director, 2...60, 30, "s")
        case .slowDrift: Self.number("Slow drift depth", .director, 0...1, 1)
        case .cameraCuts: Self.number("Camera cuts", .director, 0...1, 0.5)
        case .melodyColor: Self.number("Melody color", .director, 0...30, 0, "/h")
        // A piano's struck notes as glints in the flock (ADR 0253).
        case .pianoNotes: Self.number("Piano notes", .director, 0...2, 1)
        // What a piano's note does to the form: 0 the glints, 1 the answers on its structure
        // (ADR 0441).
        case .pianoAnswers: Self.number("Piano answers", .director, 0...1, 1)
        // Where and how a note's punch opens the body: 0 at its place on the frame, round and
        // through the middle for the middle keys; 1 a torn rift at a seeded place off the
        // body's centre, some drifting apart over bars (ADR 0499).
        case .riftPunch: Self.number("Rift punches", .director, 0...1, 1)
        case .calmLightCeiling:
            Self.number("Calm light ceiling", .director, 0...6, 4, "stops")
        // What the director plans from the song's map (ADR 0249).
        case .planFromMap: Self.toggle("Plan from the song's map", .director)
        case .planLead: Self.number("Build before a drop", .director, 2...32, 8, "beats")
        case .mapLead: Self.number("Map lead", .director, 0...0.5, 0, "s")
        case .arrivalSwell: Self.number("Calm track's peak swell", .director, 0...2, 1, "×")
        case .bassReturn: Self.number("Bass return", .director, 0...2, 1, "×")

        // Each axis of the look, the director's pick or one fixed (ADR 0248).
        case .formation: Self.choice("Formation", .look, Formation.director)
        case .palette: Self.choice("Color palette", .look, Palette.director)
        case .brightnessLaw: Self.choice("Brightness law", .look, BrightnessLaw.director)
        case .cameraMove: Self.choice("Camera move", .look, CameraMove.director)
        case .orbArrangement: Self.choice("Orb arrangement", .look, OrbArrangement.director)
        case .directorOrbs: Self.toggle("Director picks the orb count", .look)
        case .trackCast: Self.toggle("A cast for each track", .look, false)
        // How hard the sheets, lattice, rings and columns pull particles onto their shape, at
        // full weight, per second squared per unit away.
        case .formationPull: Self.number("Formation pull", .look, 0...120, 40, "1/s²")
        // A form and the field around it as one body (ADR 0282).
        case .formAndField: Self.number("Form and field", .look, 0...1, 1)
        // What the fountain jet's drawn body is multiplied by (ADR 0290); 0 leaves the jet as
        // ADR 0287 framed it.
        case .jetEntrainment: Self.number("Jet entrainment", .look, 0...1, 1)
        case .jetGirth: Self.number("Jet girth", .look, 0...1, 1)
        case .jetKink: Self.number("Jet kink", .look, 0...1, 1)
        case .jetBillows: Self.number("Jet billows", .look, 0...1, 1)
        // How much of a terrain showing's drawn bend, saddle, twist and waves show (ADR 0289).
        case .terrainBend: Self.number("Terrain bend", .look, 0...1, 1)
        case .terrainSaddle: Self.number("Terrain saddle or bowl", .look, 0...1, 1)
        case .terrainTwist: Self.number("Terrain twist", .look, 0...1, 1)
        case .terrainWaves: Self.number("Terrain wave range", .look, 0...1, 1)
        // How far a terrain showing's particles leave their rings for the song's pulls
        // (ADR 0293).
        case .terrainPulls: Self.number("Terrain pulls", .look, 0...1, 1)
        // How far a showing's drawn proportions move a shape from its old ones (ADR 0302).
        case .shapeProportions: Self.number("Shape proportions", .look, 0...1, 1)
        // How far a kick throws the flock's bound and squashes it along the throw (ADR 0334).
        case .bodyThrow: Self.number("Body throw", .look, 0...1, 0)
        // How much of the bound's band a showing that has one gets (ADR 0346); the director
        // moves it, most on hard music.
        case .edgeBand: Self.number("Edge band", .look, 0...1, 1)
        // How far a banded showing's bound leaves the sphere on calm music, elongated and
        // lobed, its band softening a slow flock too (`BoundOutline`); 0 is the old bound.
        case .boundOutline: Self.number("Bound outline", .look, 0...1, 1)
        // Past `FlockRenderer.grainCount` particles, how far the wander that thickens strands
        // and sheets shrinks with the count (ADR 0416); the director moves it a little.
        case .fineStructure: Self.number("Fine structure", .look, 0...1, 1)
        // Past `FlockRenderer.grainCount` particles, how hard a free look's flock gathers into
        // filaments (ADR 0425); the director moves it a little.
        case .filaments: Self.number("Filaments", .look, 0...1, 1)
        // How fast the filaments' field turns with the music and is torn, so no web of walls
        // stands (ADR 0520); 0 is the field that stands.
        case .filamentTear: Self.number("Filaments tear", .look, 0...1, 1)
        // What the share of the flock a look the director gives swimmers releases, and how
        // far it scales the body's drum answers, are multiplied by (ADR 0433).
        case .swimmers: Self.number("Swimmers", .look, 0...1, 1)
        // How much of the body's forces and hits the swimmers feel, and whether a look's
        // snare may throw them (ADR 0440); 0 is ADR 0433's swimmers.
        case .swimmersFeel: Self.number("Swimmers feel the body", .look, 0...1, 1)
        // How hard the swimmers are drawn onto the body's dense parts and carried by them
        // (ADR 0464); 0 is ADR 0440's swimmers.
        case .swimmersJoin: Self.number("Swimmers join", .look, 0...1, 1)
        // How far the swimmers take the body's flow and spin and the drums' pushes, at a
        // strength the director draws per look (ADR 0497); 0 is ADR 0464's swimmers.
        case .swimmerMusic: Self.number("Swimmers in music", .look, 0...1, 1)
        // How much of the light the focal shell takes, which the director scales by the
        // music and the look and pulls into focus on a phrase or a bar (ADR 0417).
        case .focalShell: Self.number("Focal shell", .look, 0...1, 1)
        // What each showing's drawn structure of a calm lattice and calm columns is
        // multiplied by (ADR 0291).
        case .calmStructure: Self.number("Calm structure", .look, 0...1, 1)
        // What each showing's drawn bend of the lattice's lines is multiplied by (ADR 0388).
        case .latticeBend: Self.number("Lattice bend", .look, 0...1, 1)
        // How much longer the lattice's and the columns' strands run before they break; the
        // director moves it, longest on calm music (`StrandLength`).
        case .strandLength: Self.number("Strand length", .look, 0...1, 0.5)
        // How far the rings' stack opens along its axis, each ring its own way; the director
        // opens it in a build and closes it in a drop (`RingSpread`).
        case .ringSpread: Self.number("Ring spread", .look, 0...1, 0.5)
        // How far each showing's rings and lattice break from even, each ring taking its own
        // hits; 0 leaves them as they were (`FormVariety`).
        case .formVariety: Self.number("Form variety", .look, 0...1, 1)
        // How far the sheets, lattice, rings and columns are lit as the field forms are
        // (ADR 0298); the director moves it, most on hard music.
        case .formationLight: Self.number("Formation light", .look, 0...1, 0.8)
        // How far the music moves the edge of the flock's bound from a showing's drawn
        // softness (ADR 0330), as far as the music isn't calm (ADR 0374); the director moves it.
        case .edgeSwing: Self.number("Edge swing", .look, 0...1, 1)
        // How far the helix is wound into a coil of coils with beads (ADR 0335); the director
        // moves it, more on calm music.
        case .coilFamily: Self.number("Coil family", .look, 0...1, 0)
        // How far the bands weight cymatics' standing waves (ADR 0332); the director moves it,
        // most on hard music.
        case .cymaticsBands: Self.number("Cymatics bands", .look, 0...1, 0.8)
        // How hard a nova's burst throws its flock out from the core (ADR 0350); the director
        // moves it, most on hard music.
        case .novaBurst: Self.number("Nova burst", .look, 0...1, 0.8)
        // The share of the particles, by identity, that take a place on a shape (99u).
        case .shapeShare: Self.number("Shape share", .look, 0.1...1, 0.5)
        // The curl of the flock's own velocity fed back as a force.
        case .selfStir: Self.number("Self-stirring", .look, 0...0.3, 0.04)
        case .orbPairing: Self.number("Orb pairing", .look, 0...1, 0.6)
        case .orbFade: Self.number("Orb fade time", .look, 0.1...8, 2, "s")
        // The floor on a change of look's length and its slow start (ADR 0439).
        case .lookEase: Self.number("Look ease", .look, 0...2, 1, "×")
        // The most chance a change of look takes a long blend (LookBlend).
        case .lookBlend: Self.number("Long blend", .look, 0...1, 0.5)
        case .monoAccents: Self.number("Mono accent share", .look, 0...0.2, 0.02)
        case .strobe: Self.number("Beat strobe, hard music", .look, 0...4, 2, "×")
        case .takeoverZoom: Self.number("Takeover distance", .look, 0.2...1, 0.35, "×")
        case .takeoverSprites: Self.number("Takeover sprite radius", .look, 1...4, 2.2, "px")
        case .cometSpin: Self.number("Comet wake spin", .look, 0...10, 3, "u/s²")
        case .cometSpinSeconds: Self.number("Comet wake time", .look, 0...12, 5, "s")
        // How far R and G in a development build's window move each gene they draw, as a share
        // of its band (ADR 0447); the director leaves them, which shape no picture.
        case .rollStep: Self.number("Roll step", .look, 0.02...1, 0.15)
        // How much more likely the director picks a look an agent promoted from the
        // audition's keeps where the music is near what it was kept on (ADR 0451).
        case .keptLooks: Self.number("Kept looks", .look, 0...1, 0.5)
        // How far the look's numbers follow a genome that evolves a phrase at a time (plan
        // item 25, ADR 0452); 0 leaves them the panel's.
        case .evolvingStyle: Self.number("Evolving style", .look, 0...1, 0.5)

        // The look mingle (ADR 0281).
        case .mingleBars: Self.number("Mingle length", .mingle, 0...32, 8, "bars")
        case .mingleChurn: Self.number("Side change", .mingle, 0.25...16, 2, "bars")
        case .mingleLoose: Self.number("Loosen at the middle", .mingle, 0...1, 0.4)
        case .mingleEdge: Self.number("Switch time", .mingle, 0.01...0.5, 0.12)
        // How much longer the director draws each mingle, longer on calm music (ADR 0495); 0
        // keeps Mingle Length's.
        case .mingleLength: Self.number("Longer mingles", .mingle, 0...1, 1)
        // How unevenly a mingle advances over the body, region by region (ADR 0495); 0 moves
        // every particle by one share.
        case .minglePatches: Self.number("Mingle in patches", .mingle, 0...1, 1)
        // How often a mingle stops part way and holds both looks for bars (ADR 0495); 0 never.
        case .mingleHold: Self.number("Hold between looks", .mingle, 0...1, 1)
        // How far the music leads a mingle and a new form starts where hits land (ADR 0639); 0 keeps
        // the drawn curve, its pauses and the patches' noise.
        case .formSpread: Self.number("Spreading form", .mingle, 0...1, 1)

        case .particles: Self.choice("Particles", .particles, ParticleChoice.tier)
        // The frames of motion a streak spans, up to the longest.
        case .streakFrames:
            Self.number("Streak length", .particles, 0.25...4, 2.47, Self.framesUnit)
        case .longestStreak:
            Self.number("Longest streak", .particles, 1...8, 6.218, Self.framesUnit)
        case .spriteWidth: Self.number("Sprite radius", .particles, 1...4, 2.53, "px")
        // Past `FlockRenderer.grainCount` particles, the light taken from all but that many of
        // them, by their own number, and given to those, the total kept (ADR 0407).
        case .denseGrain: Self.number("Grain at high counts", .particles, 0...1, 0)
        // The light one particle adds in a frame for a million on 2560 by 1440.
        case .brightness: Self.number("Brightness", .particles, 0.02...1, 0.5326)
        // The share of the top speed past which a particle in a crowd goes toward white.
        case .whiteHot: Self.number("White-hot threshold", .particles, 0...0.99, 0.88)
        case .heat: Self.number("White-hot amount", .particles, 0...1, 0.101)
        // How long the scene's running average takes to fade a frame to 1/e.
        case .trailSeconds: Self.number("Trail length", .particles, 0.01...1, 0.8474, "s")
        // The director's slow trails, which only a slow particle leaves (ADR 0248, 99i3).
        case .slowTrails: Self.number("Slow trails", .particles, 0...1, 0.4)
        case .slowTrailSeconds: Self.number("Slow trail length", .particles, 0.5...12, 4, "s")
        case .trailSpeed: Self.number("Trails end at speed", .particles, 0.02...1, 0.15, "u/s")
        case .tracerLength: Self.number("Tracer length", .particles, 0...4, 1.5, "×")
        // The share of the flock that draws a streak, the rest sharp, fewer on faster music;
        // 1 for every particle, as before (ADR 0434).
        case .tracers: Self.number("Tracers", .particles, 0...1, 0.03)
        // The ceiling on white and what keeps the trails from filling the frame (ADR 0252).
        case .tailFade: Self.number("Tails fade when full", .particles, 0...6, 3, "stops")
        case .darkTrails: Self.number("Dark trails", .particles, 0...1, 0)
        // How far each track's trails differ from the old split, and where they lean (ADR 0257).
        case .trailVariety: Self.number("Trail variety", .particles, 0...1, 1)
        case .trailBias: Self.number("Trail bias", .particles, -1...1, 0)
        case .slowTrailLight: Self.number("Slow trail light", .particles, 0...2, 0.8)
        case .slowTrailSpread:
            Self.number("Slow trail spread", .particles, 0...4, 2, "octaves")

        // A core's peak at strength 1, past SDR white so it uses the headroom.
        case .coreLight: Self.number("Core brightness", .orbLight, 0...20, 3.19)
        case .coreSize: Self.number("Core size", .orbLight, 0.05...1, 0.5258, "radii")
        case .coreWhite: Self.number("Core whiteness", .orbLight, 0...1, 0.25)
        case .haloLight: Self.number("Halo brightness", .orbLight, 0...1, 0.091)
        case .haloReach: Self.number("Halo reach", .orbLight, 0.2...4, 1.043, "radii")
        case .ringLight: Self.number("Ring brightness", .orbLight, 0...12, 4)
        case .ringWidth: Self.number("Ring width", .orbLight, 0.01...0.5, 0.01, "radii")
        // How far the ring travels while the onset pulse decays.
        case .ringTravel: Self.number("Ring speed", .orbLight, 0.5...10, 6.121, "radii")
        case .ringRays: Self.number("Ring rays", .orbLight, 0...16, 3.33)

        // Each orb's hue a step from the last around a base hue that swings slowly within the
        // band, so the colors stay related and change over minutes.
        case .baseHue: Self.number("Base hue", .color, 0...1, 0.671)
        case .hueBand: Self.number("Hue band", .color, 0...0.5, 0.1342)
        case .hueDriftSeconds: Self.number("Hue drift period", .color, 10...1200, 48, "s")
        case .hueStep: Self.number("Hue step between orbs", .color, 0...0.25, 0.108)
        case .saturation: Self.number("Saturation", .color, 0...1, 0.832)
        // What takes the picture toward color and away from white (ADR 0258).
        case .heatColor: Self.number("Heat to color", .color, 0...1, 0.6)
        case .trailCooling: Self.number("Trails cool in color", .color, 0...1, 0.5)
        case .depthHue: Self.number("Depth hue shift", .color, 0...1, 0.3)
        case .densityRamp: Self.number("Density color ramp", .color, 0...1, 0.3)
        // How far the music's key and chord, its timbre and its layers move the hues.
        case .keyColor: Self.number("Key and chord hue", .color, 0...1, 0.4)
        // How far the hue turns with the chords the song's map holds (ADR 0641).
        case .chordsAhead: Self.number("Chords ahead", .color, 0...1, 1)
        case .timbreColor: Self.number("Timbre warmth", .color, 0...1, 0.4)
        case .elementColor: Self.number("Layered color", .color, 0...1, 0.6)
        // How far the track's own colors take the palettes' (ADR 0567); 0 for the old ones. A
        // draw over 0 holds the scheme it numbers, its dominant at the hue beside it.
        case .colorSchemes: Self.number("Color schemes", .color, 0...1, 1)
        case .schemeDraw: Self.number("Scheme held", .color, 0...1, 0)
        case .schemeHue: Self.number("Held scheme's hue", .color, 0...1, 0)
        // How far the scheme's colors lie where the particles hand them on (ADR 0588).
        case .inheritedColor: Self.number("Inherited color", .color, 0...1, 1)
        // How far the hue follows the one driver that leads it (99u2, ADR 0271).
        case .leadVoice: Self.number("Lead voice", .color, 0...1, 1)
        // How hard a few of the particles gather round the place's lead's note (99v-c).
        case .melodyPath: Self.number("Melody path", .color, 0...1, 0)
        // How hard a share of the particles gathers round the voice while one is sure (99w4b).
        case .voiceFigure: Self.number("Voice figure", .color, 0...1, 1)

        case .orbitSpeed: Self.number("Orbit speed", .camera, 0...0.5, 0.04, "rad/s")
        // The camera's comfort ceiling: its turn over a bar (ADR 0316).
        case .cameraTurnCeiling:
            Self.number("Turn ceiling", .camera, 0.2...6, 2.5, "rad/s")
        // The calm path's roll's ceiling (ADR 0317).
        case .cameraRollCeiling:
            Self.number("Roll ceiling", .camera, 0...0.5, 0.06, "rad/s")
        // How long the view takes to follow every part that turns it (ADR 0446).
        case .cameraGlide: Self.number("Camera glide", .camera, 0...1, 0.3, "s")
        // The least an ordinary eased move lasts (ADR 0446).
        case .cameraPace: Self.number("Camera pace", .camera, 0...10, 4, "s")
        // How far in the look round from inside goes and how fast it turns (CameraExplore).
        case .cameraExplore: Self.number("Camera explore", .camera, 0...1, 1)
        // How readily a loop's bars cut to the views they cut to before (ADR 0627).
        case .loopCuts: Self.number("Loop cuts", .camera, 0...1, 1)
        // How readily a run of hits shifts the view a little (ADR 0633).
        case .microCuts: Self.number("Micro-cuts", .camera, 0...1, 1)
        // How readily the camera swings round its subject in chained arcs (ADR 0633).
        case .cameraArcs: Self.number("Camera arcs", .camera, 0...1, 1)
        // How far the camera sees the flocks that have parted from the body (ADR 0643).
        case .cameraFlocks: Self.number("Camera flocks", .camera, 0...1, 1)
        // How far the floor keeps the camera out of a form that holds too few of its
        // particles to read from inside (`CameraFloor.loose`).
        case .insideNeedsForm: Self.number("Inside needs form", .camera, 0...1, 1)
        case .cameraDistance: Self.number("Camera distance", .camera, 1.5...6, 1.5, "u")
        case .fieldOfView: Self.number("Field of view", .camera, 0.2...1.5, 1.221, "rad")

        // A bigger target gets a smaller scene the last pass scales up: drawing the particles
        // costs more with the pixels, and a screen that big is seen from farther away.
        case .sceneMegapixels: Self.number("Scene size cap", .scene, 0.5...8, 2.304, "MP")
        // Below the headroom by this share, light passes unchanged, up to SDR white at most.
        case .knee: Self.number("Tone curve knee", .scene, 0.3...0.95, 0.691)
        case .whiteCeiling: Self.number("White ceiling", .scene, 0.02...1, 0.10)
        case .accentMargin: Self.number("Accent margin", .scene, 0...4, 0.1)
        // How far the flock's brightest light may rise on an HDR screen while little of the
        // frame is bright (ADR 0532); 0 keeps its usual cap.
        case .hdrHighlights: Self.number("HDR highlights", .scene, 0...1, 1)
        // How far a dense core is brought under the cap so its streaks show (ADR 0285).
        case .denseLight: Self.number("Dense light", .scene, 0...1, 1)
        }
    }
}
