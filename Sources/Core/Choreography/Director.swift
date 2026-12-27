import Analysis
import Foundation

/// Keeps the picture from staying put (ADR 0246, ADR 0247). Each frame it reads the features,
/// the occupancy and the step, and gives the values the renderer should use, moved around the
/// panel's, and the events to start. Values in, values out: no AppKit or Metal, no clock of its
/// own, and its only randomness comes from a seeded hash, so the same inputs give the same run.
///
/// Under it, a `BeatClock` counts beats, bars of 4, phrases and sections of 64; `SongCues`
/// finds breakdowns, drops, surges and sound after silence; `Intensity` says how intense this
/// part of the song is, slowly and fast; `TrackCharacter` says how hard, fast, drop-led and
/// calm the whole track is; `LookDirector` keeps the look (ADR 0248). On it: a burst only for a
/// drop or an entrance into intense music, at most once in 32 beats, which leaves the picture
/// in another look; every phrase's downbeat fires something else, never what the last one
/// did; a section's downbeat changes the look, and in hard music every phrase's cuts; a bar's
/// downbeat gets a small accent; the character sets the kick, the shocks, the strobe and the
/// drift's pace, and where drops matter a build gathers and dims the flock for the largest
/// burst; the intensity moves the spread, the speed, the camera, the streaks, the shocks and
/// the light, and the values wander on a clock whose own rate wanders; a calm track moves
/// slower; and a flock clumped for four seconds is loosened. With nothing tapped, or silence
/// for a couple of seconds, it is idle: the tempo lock is released, the drift goes on, and only
/// gentle phrase events fire, half as often. What it does goes in `log`.
package struct Director {
    package private(set) var clock = BeatClock()
    private(set) var cues = SongCues()
    private(set) var intensity = Intensity()
    private(set) var character = TrackCharacter()
    package internal(set) var log: DirectorLog
    var looks = LookDirector()
    /// What it adds over minutes: the calm haze, slow trails, tracers and the calm hold.
    package internal(set) var ambience = Ambience(seed: 1)
    /// The sand, cloud, fog or haze a medium or fast track sometimes takes over with (ADR 0257).
    package var field = FieldTakeover(seed: 1)
    /// The rare macro-events, where the flock gathers into one shape and lets go, and the
    /// swarm's physics by the kind of part (ADR 0259).
    package internal(set) var macro = MacroEvents(seed: 1)
    /// Each planned drop's move besides its burst (99v-a).
    var dropMoves = DropMoves(seed: 1)
    /// The looks a returning section brings back (99v-a).
    var recall = LookRecall()
    /// What a drop's build and stop do to the flock before it (99v-a).
    var leadIn = DropLeadIn()
    /// What the flock does as the voice, the drums and the bass come and go (ADR 0279).
    var layers = LayerAnswers()
    var focusHold = FocusHold()
    var swarm = SwarmPhysics()
    /// Whether the GPU may run the species, which the renderer says (ADR 0259).
    package var speciesAllowed = true
    /// The steer kernels compiled so far, which the renderer says; nil, with no renderer, for
    /// all of them (ADR 0284).
    package var steerReady: Set<SteerKernel>?
    /// The camera's cuts and pushes, and the melody's note and palette (ADR 0250).
    var cuts = CameraCuts(seed: 1)
    package var melody = Melody()
    /// The riff, the drums' pattern and the surge, counted on the beat clock (99v-c).
    var trackers = BeatTrackers()
    /// The melody's key at the riff's last change, which the riff leads with.
    var riffSteps = RiffSteps(), spoken = SpokenWord(), sung = SungPhrase(), onTime = HitsOnTime()
    /// The kick the drums tracker hears, which the wave and the low pulse follow (ADR 0286).
    var heardKick = HeardKick(), circling = Circling(), voiceManner = VoiceManner()
    var heardSnare = HeardSnare(), edgePatches = EdgePatches(), rifts = RiftPunches()
    var heardHat = HeardHat(), answerBudget = AnswerBudget(), edgeHold = EdgeHold()
    var focalShell = FocalShell(), entranceAnswer = EntranceAnswer(), breaks = BreakIntensity()
    var rise = Eased(0), swimmerShowing = SwimmerShowing(), escapeStrands = EscapeStrands()
    /// The build's rise given way to all but a field takeover (ADR 0358).
    var wound = Eased(0), tracerShowing = TracerShowing(), cellSplit = CellSplit()
    var release = BuildRelease(), cannon = Cannon(), hardForms = HardForms(), shoaling = Shoaling()
    var pulsePeriod = PulsePeriod(), ikebana = Ikebana(), detonationCue = DetonationCue()
    /// The key, timbre and layers' color (ADR 0258).
    var colorist = Colorist()
    /// A piano's struck notes as glints (ADR 0253).
    var piano = PianoKeys()
    /// Who leads the hue, the shape, the orbs and the place (99u2), and the hue it leads.
    package internal(set) var leadVoice = LeadVoice()
    var hueLead = HueLead(), listening = Listening()
    var schemePlace = ColorSchemePlace(), schemeWalk = SchemeWalk(), largerWorld = LargerWorld()
    var quick: Float = 0, speedFall = SpeedFall(), pigments = Pigments(), farView = FarView()
    var loudLight = LoudLight(), leadChannels = LeadChannels(), tempers = Tempers()
    /// The track's cast (99u2), nil before a track starts.
    package internal(set) var cast: TrackCast?
    /// The track's seconds when the sound last drew the cast again.
    var castSeconds: Float = 0
    /// Quiet-passage visibility floor and relative-contrast surges (ADR 0255).
    private var contrast = DynamicContrast()
    /// Living paused/idle sleep, seeded resting spread, and track-change haze dissolve (ADR 0255).
    private(set) var sleep = IdleSleep(seed: 1)
    /// The table-driven orchestrator moving the flock, orb, spread and event tunes (ADR 0267).
    var orchestrator = ParameterOrchestrator(seed: 1)
    var pendingTrackLook = false
    /// The track's first look as it was made, while a map may still re-aim it (ADR 0300).
    var opening: Opening?
    /// The palette the melody's took over from, to go back to.
    var beforeMelody = Palette.hues
    /// The plan from the song's map, once the app hands it over, for this track only.
    package internal(set) var plan: SongPlan?
    /// Whether the plan finds the drops the map's sections miss (`FoundDrops`).
    var findsDrops = true
    /// Whether the last step planned from the map, for the log.
    private(set) var wasPlanning = false
    /// Whether the takeover is held back for the strongest section, this step.
    var heldBack = false
    /// A planned swell, and the size it fades from; a turn that fills in raises the aim too.
    private var swell: Float = 0
    var swellAim: Float = 0
    /// What the music does to the shape library's formations (ADR 0260), and the camera's
    /// side of their axis, which the renderer tells it.
    package var shapes = ShapeDrive()
    package var cameraAlong: Float = 1
    /// Seconds since the last change of look.
    var sinceLook: Float = 0
    /// The change of look on screen (`LookDirector.changes`) and where in the track it came,
    /// in the seconds the director plans from, for the panel.
    private(set) var lookArrival: (change: Int, seconds: Double)?
    private(set) var lastEvent: Event?
    /// The phrase length the last step used, for the readouts, and the panel's, for a plan.
    private(set) var phraseBeats = PhraseLength.beats16.beats
    var tunedPhraseBeats = PhraseLength.beats16.beats
    /// What the dynamics read, the swell or after a comeback the fast intensity.
    private(set) var drive: Float = 0.5
    /// The beat of the last change of look.
    var lookBeat = Int.min / 2
    /// Whether the last frame had the director's orbs change at once.
    private var orbsAtOnce = false
    /// How long the breakdown now has lasted, for a build.
    private var breakdownSeconds: Float = 0
    /// The 16 beats after a drop's burst, where the bass pushes harder (ADR 0413).
    var afterDrop = AfterDrop(), turnAnswer = TurnAnswer(), arcAnswer = ArcAnswer()
    /// How much of Slow Body's share the part of the track takes, eased (plan item 29).
    var bodyWhen = BodyWhen(), crashAnswer = CrashAnswer(), momentAnswer = MomentAnswer()
    var style = EvolvingStyle(), synthSwell = SwellAnswer(), spaceAnswer = SpaceAnswer()
    /// The mids and highs, eased.
    private(set) var mids = Eased(0), highs = Eased(0)
    /// The character mixed with the part's (`part`, ADR 0461) as it shapes the kick, the shocks
    /// and the strobe, eased, so it doesn't jump; and a build, eased back after its drop.
    package private(set) var shown = TrackCharacter.Traits.neutral
    var part = PartTraits(), pulseAnswer = PulseAnswer(), acidRise = AcidRise()
    package private(set) var build = Eased(0)
    var lastPhrase: PhraseEvent?, wiring = DrawnWiring()
    private var driftSeconds: Float = 0
    private var driftRate: Float = 1
    private(set) var seconds: Float = 0
    /// Seconds into the track, for the log.
    package private(set) var trackSeconds: Float = 0
    /// When the last phrase's downbeat came, in `trackSeconds`, and how long the phrase before
    /// it ran: a clock that hasn't locked counts beats slower than its 120 BPM.
    var phraseAt: Float = 0
    var phraseSeconds: Float = 0
    private(set) var hueTurns: Float = 0
    /// Each eased toward its target: the hue jumps added up, the spin's and flow's signs, the
    /// spread a phrase added, and a clump's loosening.
    var hueJump = Eased(0)
    var paced = Paced(), sceneShift = SceneShift(), pressures = ScenePressures()
    var spin = Eased(1)
    var flow = Eased(1)
    var spreadShift = Eased(0)
    /// The intensity's push on the spread, eased over two beats.
    private var spreadPush = Eased(0)
    var stereo = StereoVisuals(), bassWeight = BassWeight(), bassNotes = BassNotes()
    var speedTrails = SpeedTrails(), freezing = SpreadingFreeze(), voicePuffs = VoicePuffs()
    var catching = CatchRelease(), resting = QuietRest(), lineStrands = LineStrands()
    var loud = LoudLead(), runUp = DropRunUp(), leadPart = LeadPart(), voiceLeads: Float = 0
    var voice = VoiceFigure(), gritAnswer = GritAnswer(), nearBreath = NearBreath()
    private var loosen = Eased(0), loosenFor: Float = 0
    package var detonation = Detonation(), impacts = Impacts(), sinceComet = Float.infinity,
        accent: Float = 0
    private var clumpedFor: Float = 0
    var sinceBurst: Float = .infinity
    private var sinceDrop: Float = .infinity
    /// The highest the swell has been lately, outside a breakdown: how intense the music
    /// before one was.
    private var peak: Float = 0
    /// Low onsets a second outside a breakdown, over `peakSeconds`, held in one.
    private var kickRate: Float = 0
    /// Drops heard on this track, for the character.
    private var drops = 0
    /// The character as last logged.
    var loggedTraits = TrackCharacter.Traits.neutral
    private var comeback: Float = 0
    var comebackAim: Float = 0
    /// The fast intensity a beat apart over the last `lullBeats`, newest first, for a return.
    var beatFast = [Float](repeating: 1, count: Self.lullBeats)
    private var sinceSample: Float = 0
    /// The pulse on the beat or the heard kick, and the seconds since the last low onset.
    var beatKick: Float = 0
    private var sinceLow: Float = .infinity
    private var quietFor: Float = 0
    var idlePhrases = 0
    package private(set) var isIdle = true
    private var lastOnsets = SIMD3<Float>.zero
    /// The level and bands eased over `heardSeconds`; nil until the first step.
    private var heard: LiveFeatures?
    /// The seeks the position had counted at the last step.
    private var seeks = 0
    /// The beats the grid's phase is moved by, toward the live low onsets.
    private(set) var gridNudge = 0.0
    /// A drop out of a rest waiting for the music, and the quietest level since a drop was
    /// last announced (`due(_:level:at:)`).
    var restWait: SongPlan.Event?
    var restLevel = Float.infinity
    /// Seconds since the log last said the map held a live burst back.
    private var sinceHeldBurst = Float.infinity
    private var wasTapped = false
    var wasLocked = false
    var wasBreakdown = false
    /// -1 quiet, 0 between, 1 loud, as last logged.
    var zone = 0
    var wasCalm = false
    var random: SeededRandom
    /// The seed the track's picks start from, which each section's look is drawn from.
    var trackSeed: UInt32
    var scoreFollow = ScoreFollow(), bassLead = BassLead(), partLeads = PartLeads()
    /// Each wanderer's two rates and phases.
    private var rates = SIMD16<Float>.zero
    private var rates2 = SIMD16<Float>.zero
    private var phases = SIMD16<Float>.zero
    private var phases2 = SIMD16<Float>.zero

    /// `log` carries over from a director this one replaces.
    package init(seed: UInt32 = 1, log: DirectorLog = DirectorLog()) {
        (random, trackSeed) = (SeededRandom(seed: seed), seed)
        ambience = Ambience(seed: seed)
        field = FieldTakeover(seed: seed)
        macro = MacroEvents(seed: seed)
        dropMoves = DropMoves(seed: seed)
        cuts = CameraCuts(seed: seed)
        sleep = IdleSleep(seed: seed)
        orchestrator = ParameterOrchestrator(seed: seed)
        looks.reseed(seed)
        self.log = log
        for index in 0..<Self.wanderers {
            rates[index] =
                Self.slowestWander + (Self.fastestWander - Self.slowestWander) * random.next()
            rates2[index] = rates[index] * (1.7 + random.next())
            phases[index] = 2 * .pi * random.next()
            phases2[index] = 2 * .pi * random.next()
        }
    }

    /// A new track: the beat clock, the intensity's range, the cues and the calm start
    /// measuring over; what is shown eases from where it was. A `seed` starts the picks over from it.
    package mutating func startTrack(_ track: VisualizedTrack?, seed: UInt32? = nil) {
        if let seed {
            (random, trackSeed) = (SeededRandom(seed: seed), seed)
            ambience.reseed(seed)
            field.reseed(seed)
            cuts.reseed(seed)
            orchestrator.startTrack(seed: seed)
            looks.reseed(seed)
        }
        macro.startTrack(seed: seed)
        dropMoves.startTrack(seed: seed)
        (recall, schemeWalk, speedFall) = (LookRecall(), SchemeWalk(), SpeedFall())
        leadIn.startTrack()
        layers.startTrack()
        shapes.startTrack(seed: seed)
        swarm.reset()
        intensity.startTrack()
        cues = SongCues()
        (plan, restWait, part) = (nil, nil, PartTraits())
        // The last track's tempo, onsets and lulls say nothing of this one.
        clock = BeatClock()
        (lookBeat, lookArrival) = (Int.min / 2, nil)
        gridNudge = 0
        beatFast = [Float](repeating: 1, count: Self.lullBeats)
        sinceSample = 0
        sinceBurst = .infinity
        comebackAim = 0
        character.start(track)
        contrast.startTrack()
        sleep.trackChanged(seed: seed, hadTrack: seconds > 0)
        (pendingTrackLook, opening) = (true, nil)
        impacts.startTrack()
        trackSeconds = 0
        (phraseAt, phraseSeconds) = (0, 0)
        restartMelody()
        peak = 0
        kickRate = 0
        drops = 0
        note("track: " + (track?.description ?? "nothing playing"))
        if let prior = character.prior {
            let names = character.families.map(\.rawValue).joined(separator: ", ")
            note("character from the tags (\(names)): \(prior.description)")
        } else {
            note("character: no genre known, from the sound")
        }
        loggedTraits = character.traits
        drawCast(seed: seed)
    }

    /// The step for a frame of `dt` seconds with `features`, the last `occupancy`, `lit` share
    /// of the frame counted, a new count's `focus` figure, and the panel's values `base`; `position`, the seconds into the track played now, lets it
    /// plan from the map, and `seeks`, the seeks counted, says when it jumped. The position is
    /// what the output has taken, ahead of what is heard by the device's latency, so Map Lead
    /// moves it back.
    package mutating func step(
        features live: LiveFeatures, occupancy: Float?, lit: Float? = nil, dt: Float,
        base: TuningValues, focus: FocusFigure? = nil, position reported: Double? = nil,
        seeks: Int = 0
    ) -> Direction {
        findDrops(base)
        let base = leaned(base, live, at: reported, dt: dt)  // ADRs 0476, 0598
        let position = reported.map { $0 - Double(base.float(.mapLead)) }
        if let position, lookArrival?.change != looks.changes {
            lookArrival = (looks.changes, position - Double(sinceLook))
        }
        let jumped = seeks != self.seeks
        (self.seeks, gridNudge) = (seeks, jumped ? 0 : gridNudge)
        let live = timed(live, at: position, sought: jumped, base: base, dt: dt)
        if jumped {
            restartMelody()
            cuts.sought()
            field.sought()
            dropMoves.sought()
        }
        var features = soloed(live, at: position, dt: dt)
        if let heard {
            let share = 1 - exp(-dt / Self.heardSeconds)
            features.level = heard.level + (live.level - heard.level) * share
            features.bands = heard.bands + (live.bands - heard.bands) * share
        }
        heard = features
        var direction = Direction(base: base)
        let uncovered = position.map { plan?.covers($0) == false } ?? false
        let planning = plan != nil && position != nil && base.isOn(.planFromMap) && !uncovered
        if planning != wasPlanning {
            wasPlanning = planning
            note(planning ? "planning from the map" : SongPlan.live(uncovered: uncovered))
        }
        if planning, scoreFollow.pastCover, !jumped { plan?.rejoin() }  // ADR 0427
        scoreFollow.pastCover = uncovered
        let grid = planning ? position.flatMap { plan?.grid(at: $0) } : nil
        // Apply the learned kick phase nudge to the plan's position as well as the beat clock so
        // planned drops, section boundaries and camera cuts land on the audible beat.
        let mappedPosition = position.map { position in
            position + (grid.map { gridNudge * $0.beatSeconds } ?? 0)
        }
        var planned = SongPlan.Step()
        if planning, let mappedPosition {
            planned = plan!.advance(
                to: mappedPosition, dt: dt, leadBeats: base.float(.planLead),
                breaks: base.float(.breakIntensity), sought: jumped
            ).told(spoken, sinceLook)
            if planned.sought { note(String(format: "at %.1f s in the map", mappedPosition)) }
        }
        let gridBeat = mappedPosition.flatMap { mappedPosition in
            grid.flatMap { _ in plan?.beat(at: mappedPosition) }
        }
        heldBack = planning && mappedPosition.map { plan!.holdsBack(at: $0) } == true
        let tapped = features.isTapped
        let onsets = tapped ? features.onsets : .zero
        // The first step tapped only notes the onsets: a pulse still decaying from before
        // isn't a new one.
        var rises = 0
        var lowRose = false
        if tapped && wasTapped {
            for group in 0..<3 where FlockEvents.isOnset(onsets[group], after: lastOnsets[group]) {
                rises += 1
                if group == 0 { lowRose = true }
            }
        }
        lastOnsets = onsets
        wasTapped = tapped
        // A low onset near a grid beat nudges the grid's phase toward it, slowly and only so
        // far: the map's beats can sit off the sound by the device's latency or the
        // analysis's, and a reported position by more.
        if lowRose, let gridBeat {
            let off = gridBeat - gridBeat.rounded()
            if abs(off) < Self.nudgeReach, abs(off) > Self.nudgeDeadband {
                let gap = off - (off > 0 ? Self.nudgeDeadband : -Self.nudgeDeadband)
                gridNudge = min(
                    max(gridNudge - gap * Self.nudgeShare, -Self.nudgeReach), Self.nudgeReach)
            }
        }
        let low = Orbs.lowMean(features.bands)
        tunedPhraseBeats = base.choice(.phraseLength, as: PhraseLength.self).beats
        phraseBeats = tunedPhraseBeats
        if dt > 0 {
            quietFor = !tapped || features.level < SongCues.silentLevel ? quietFor + dt : 0
        }
        isIdle = !tapped || quietFor >= Self.idleSeconds
        // With a grid the beat is the map's from its first beat; the live onsets still say
        // whether a kick is sounding.
        var began =
            if let grid, let gridBeat {
                clock.follow(
                    beat: gridBeat, beatSeconds: Float(grid.beatSeconds),
                    sought: planned.sought && !planned.first, dt: dt)
            } else {
                clock.advance(lowOnset: onsets[0], isTapped: tapped && !isIdle, dt: dt)
            }
        let beat = clock.beatSeconds
        // Where the deep map's bars are sure its phrases are the director's (99v-a), and a
        // phrase runs as many of the clock's beats as fit in it.
        let phrases = planning ? plan?.phrases(at: mappedPosition) : nil
        if let phrases {
            phraseBeats = max(Int((phrases.seconds / Double(beat)).rounded()), 1)
        }
        if dt > 0 {
            sinceLow = lowRose ? 0 : sinceLow + dt
            beatKick *= exp(-dt / pulsePeriod.pulseSeconds)
        }
        let cue = cues.advance(
            low: low, level: features.level, lowOnset: lowRose, isTapped: tapped,
            beatSeconds: beat, dt: dt)
        plan?.fierceLever = base.float(.fierceParts)
        intensity.advance(
            level: features.level, low: low, onsets: rises, isTapped: tapped, beatSeconds: beat,
            mapped: knownIntensity(mappedPosition, planning, base), dt: dt)
        character.advance(
            TrackCharacter.Heard(
                onsetRate: intensity.onsetRate, isLocked: clock.isLocked, bpm: clock.bpm,
                level: tapped ? features.level : 0, low: tapped ? low : 0,
                span: intensity.span, drops: drops),
            fast: intensity.fast, slowing: base.float(.calmSlowing), beatSeconds: beat,
            isIdle: isIdle, mapped: knownTraits(mappedPosition, planning, base), dt: dt)
        if dt > 0 {
            seconds += dt
            trackSeconds += dt
            sinceBurst += dt
            sinceHeldBurst += dt
            sinceDrop += dt
            sinceLook += dt
            swellAim *= exp(-dt / Self.swellSeconds)
            swell += (swellAim - swell) * SongCues.share(dt, Self.swellRiseSeconds)
            loosenFor = max(loosenFor - dt, 0)
            accent *= exp(-dt / (0.25 * beat))
            comebackAim *= exp(-dt / (Self.comebackBeats * beat))
            // It takes the aim within a tenth of a second, so a second comeback while one is
            // handing back doesn't jump the values.
            comeback =
                comeback < comebackAim
                ? comeback + (comebackAim - comeback) * SongCues.share(dt, Self.comebackRiseSeconds)
                : comebackAim
        }
        noteChanges()
        // The peak is the track's own: not the last track's settling swell, nor in its first
        // seconds, while the smoothed level still carries the last track's tail.
        if dt > 0, !cues.isBreakdown {
            kickRate =
                kickRate * exp(-dt / Self.peakSeconds) + (lowRose ? 1 / Self.peakSeconds : 0)
        }
        if dt > 0, !cues.isBreakdown, trackSeconds >= Self.easeInSeconds,
            let swell = intensity.measuredSwell
        {
            peak = max(swell, peak * exp(-dt / Self.peakSeconds))
        }
        let fast = intensity.fast
        let orchestratedNow = orchestrator.current(base: base)
        let burstAt = orchestratedNow.burstIntensity
        let traits = stepPart(at: planning ? mappedPosition : nil, base: base, beat: beat, dt: dt)
        // Hard music cuts on phrases; a calm track gets no comets.
        let hardCut = TrackCharacter.smooth(traits.hardness, LookDirector.hardCuts)
        let intense =
            !isIdle && fast >= orchestratedNow.cometIntensity
            && traits.calm < LookDirector.calmLooks

        var event: Event?
        // Where drops matter, a drop's burst is the largest there is, with the thump.
        let heavy = TrackCharacter.smooth(traits.drops, Self.dropHeavy)
        let dropLed = plan?.dropLed == true
        // A planned drop is sized by its rank, the largest drop the largest burst, and leaves
        // the plainly different look of its section at once, with its move (`DropMoves`).
        func burst(_ reason: BurstReason, planned: SongPlan.Event? = nil) {
            let soft = planned?.found == .swell ? 1 - SlowChange.softens * gentle : 1
            let size = planned.map { $0.size * soft * (dropLed ? Self.dropLedBurst : 1) } ?? 1
            let heavy = planned?.heavy(heavy) ?? heavy
            direction.burst =
                orchestratedNow.directorBurst * (reason == .drop ? 1 + heavy : 1) * size
            afterDrop.burst(reason == .drop ? heavy * min(size, 1) : nil)
            if reason == .drop { release.start(gathered: wound.value) }
            sinceBurst = 0
            event = .burst(reason)
            note(
                String(
                    format: "burst: %@, size %.2f, fast intensity %.2f",
                    planned?.description ?? reason.rawValue, direction.burst, fast))
            // The picture after a burst is another one: a new look over the scatter, a jump
            // of hue, and it stands for the next section's change. A section's downbeat that
            // just changed the look has done it. The orbs may change count at once under it.
            if let planned {
                playDrop(planned, over: dropLed ? beat : orchestratedNow.burstSeconds, base: base)
                orbsAtOnce = true
            } else if clock.beats - lookBeat >= Self.barBeats {
                // A macro-event's release keeps a look from starting under its fade.
                if changeForBurst(
                    over: orchestratedNow.burstSeconds, base: base, hidden: reason == .macro)
                {
                    orbsAtOnce = true
                }
            }
            hueJump.target +=
                orchestratedNow.directorShift * (0.25 + 0.2 * random.next()) * hueLead.free
        }
        let vouched =
            !planning
            || mappedPosition.map { vouches(at: $0, fast: fast, base) }
                == true
        // A drop's burst comes through a look's hold (rule 3); an entrance's waits for it.
        func mayBurst(drop: Bool = false) -> Bool {
            guard !isIdle, !macro.isActive, drop || !holdsLook,
                sinceBurst >= Float(Self.burstBeats) * beat
            else {
                return false
            }
            guard vouched else {
                if sinceHeldBurst >= Float(Self.burstBeats) * beat {
                    sinceHeldBurst = 0
                    note(
                        String(format: "live burst held back by the map, fast intensity %.2f", fast)
                    )
                }
                return false
            }
            return drop || !dropMoves.turns.holdsLive(seed: trackSeed)
        }

        // A rise of the music within about two beats: the beat coming back, a track starting
        // loud. The dynamics follow it at once; it bursts when what comes is intense.
        // Not in the director's or the track's first seconds: switched on mid-song, the rise
        // from nothing to the music playing isn't one, nor is a change of track.
        if !isIdle, seconds >= Self.easeInSeconds, trackSeconds >= Self.entranceSeconds,
            intensity.rise > base.float(.entranceRise),
            comebackAim < 0.5
        {
            comebackAim = 1
            event = .entrance
            note(String(format: "entrance, fast intensity %.2f", fast))
        }
        // A return bursts: the music comes back, within a few beats, from a lull that held
        // most of the last 16 beats, into intense music. A swell's top, a short dip, or a
        // build that rises over bars isn't one.
        // Sampled a beat apart in time: unlocked, the clock counts onsets as beats.
        let sampled = Self.sample(sinceSample + dt, every: beat)
        sinceSample = sampled.left
        if sampled.due {
            beatFast.removeLast()
            beatFast.insert(fast, at: 0)
        }
        if fast >= burstAt, seconds >= Self.easeInSeconds,
            trackSeconds >= Self.lullSeconds, traits.calm < LookDirector.calmLooks,
            fast - beatFast[Self.returnBeats] >= Self.returnJump,
            fast - lullLevel() >= Self.lullDepth, mayBurst()
        {
            comebackAim = 1
            event = .entrance
            burst(.entrance)
        }

        if let cue { note(cue.rawValue) }
        switch cue {
        case .drop:
            event = event ?? .cue(.drop)
            drops += 1
            comebackAim = 1
            if sinceDrop >= Self.dropBeats * beat {
                sinceDrop = 0
                // A drop starts a phrase in nearly all dance music, so the count moves to make
                // it one.
                // The map's grid already counts them, and its sure bars phrase them.
                if grid == nil, phrases == nil, clock.align(to: phraseBeats) { began = true }
            }
            let steady = kickRate * beat >= Self.steadyKick
            // An outro's kick after a fall of a few beats isn't a drop: the breakdown must
            // have held a while.
            let held = breakdownSeconds >= Self.heldBreakdownBeats * beat
            if peak >= burstAt && steady && held && traits.calm < LookDirector.calmLooks
                && mayBurst(drop: true)
            {
                burst(.drop)
            } else if sinceBurst > 0 && !macro.isActive {
                // Kick-light music can fall quiet and return every few beats: only a shock.
                direction.shock = orchestratedNow.directorBurst * Self.smallDrop
                note(
                    String(
                        format: "drop with no burst, intensity before it %.2f, kicks a beat %.2f",
                        peak, kickRate * beat))
            }
        case .surge:
            event = event ?? .cue(.surge)
            if intense && !macro.isActive && !holdsLook {
                fire(.comet, why: "surge", into: &direction, orchestrated: orchestratedNow)
            }
        case .soundAfterSilence:
            event = event ?? .cue(.soundAfterSilence)
            character.startOver()
            peak = 0
            kickRate = 0
        case nil: break
        }
        let fired = due(planned, level: features.level, at: mappedPosition)
        if let fake = planned.fake { noteFake(fake) }
        if let fired {
            comebackAim = 1
            switch fired.kind {
            case .drop: burst(.drop, planned: leaned(fired, at: mappedPosition, base))
            case .arrival:
                swellAim = max(swellAim, fired.size * base.float(.arrivalSwell))
                event = .swell
                note("swell: \(fired.description)")
            }
        }
        if let coming = planned.announced, let mappedPosition {
            let left = coming.seconds - mappedPosition
            note(
                grid.map {
                    "\(coming.description) in \(Int((left / $0.beatSeconds).rounded())) beats"
                } ?? String(format: "%@ in %.0f s", coming.description, left))
        }
        if let index = planned.entered, let plan {
            let section = plan.map.sections[index]
            note(
                String(
                    format: "section %d of %d: %@, intensity %.2f, %@", index + 1,
                    plan.map.sections.count, section.kind.rawValue, section.intensity,
                    plan.score.describe(index)))
        }
        let phrased = phrases == nil ? stepCycle(mappedPosition, began, base, dt) : planned.phrase
        // A macro-event's release is the only live burst while it runs, and a drop it ends on
        // brings its own (ADR 0259).
        let outlook =
            planning ? mappedPosition.map { plan!.macroOutlook(at: $0, beatSeconds: beat) } : nil
        let gathered = macro.step(
            MacroEvents.Moment(
                beatBegan: began, beats: clock.beats, phraseBeats: phraseBeats, beatSeconds: beat,
                trackSeconds: trackSeconds, outlook: outlook, beatsSinceBurst: sinceBurst / beat,
                fieldActive: field.isActive || impacts.staged.isRunning, isIdle: isIdle,
                jumped: jumped, dt: dt,
                phraseDownbeat: phrases != nil ? phrased : nil, isStruck: impacts.struck > 0),
            chance: shown.calm >= LookDirector.calmLooks || holdsLook || looks.auditioned
                ? 0 : orchestratedNow.macroEvents * answerBudget.quiet.rare * piano.lead.left)
        if let text = gathered.note { note(text) }
        direction.macro = gathered.frame
        if gathered.frame.release > 0, direction.burst == 0 { burst(.macro) }
        // A calm haze's banks gather the flock on purpose; they aren't a clump to loosen.
        let banked = ambience.frame.settle > 1 + (Ambience.bankSettle - 1) / 2
        // A shape holds each particle to its own place on it: thin as it is, that is no clump.
        // The mirror's planes do only as a field (ADR 0351); untreated it is the old fold.
        let holding = looks.shape.shapes.shown(fields: shapes.organic.isOn)
        let clumpLine = base.float(.clumpOccupancy) * max(1 - holding.weights.sum(), 0)
        // A macro-event gathers the flock on purpose too.
        if let occupancy, occupancy < clumpLine, !banked, !macro.isActive, dt > 0 {
            clumpedFor += dt
        } else if dt > 0 {
            clumpedFor = 0
        }

        // Calm music eases between looks over two bars, hard music over half of one.
        let lookEase = Float(Self.barBeats) * beat * (1 + traits.calm) * (1 - 0.5 * hardCut)
        stepCast(planning: planning)
        openTrack(planning: planning, beat: beat, calm: traits.calm, base: base, event: &event)
        // With the map a look changes where a section starts, unless the drop that opens it
        // changes it, or a takeover holds the picture; then a phrase within the section
        // changes it.
        let lookDue = plan?.sectionLooks != nil ? planned.sectionLook : planned.entered
        if let index = lookDue, plan?.opensWithDrop(index) != true,
            sinceLook >= Float(Self.barBeats) * beat, !holdsLook,
            !dropMoves.acts.holdsLook(at: clock.beats),
            changeSectionLook(index, over: lookEase, base: base, hidden: takenOver)
        {
            event = event ?? .look(looks.look.formation)
        }
        recordLook(due: lookDue, sought: planned.sought, position: mappedPosition)
        if followSeek(planned, position: mappedPosition, over: lookEase, base: base, dt: dt) {
            event = event ?? .look(looks.look.formation)
        }
        let withinSection =
            traits.calm > LookDirector.calmLooks
            ? Float.infinity
            : Self.slowestLook - (Self.slowestLook - Self.fastestLook) * traits.pace
        if began || phrased {
            onBeat(
                &direction, event: &event, base: base,
                moment: BeatMoment(
                    began: began, phrase: phrased, phraseSpan: phrases.map { Float($0.seconds) },
                    beat: beat, lookEase: lookEase,
                    withinSection: withinSection,
                    hardCut: hardCut, planning: planning, mappedPosition: mappedPosition,
                    intense: intense, traits: traits, orchestrated: orchestratedNow))
        }
        // A calm look holds no longer than the hold, then part of it changes by a slow fade:
        // never inside the last change's fade, nor where a section's change is due within it.
        // On sure bars it waits for a phrase's downbeat, at most a phrase.
        let (calmFade, driftMingles, window) = drift(beat: beat, base: base)
        let driftDue = max(
            looks.outOfAim(fixed: LookFrame.fixedLook(base))
                ? 0 : ambience.frame.hold * arcAnswer.dwell, calmFade + Self.driftMargin)
        if Ambience.isCalm(traits.calm), !holdsLook, looks.mingle == nil, sinceLook >= driftDue,
            phrased || phrases.map({ sinceLook >= driftDue + Float($0.seconds) }) ?? true,
            !(planning
                && mappedPosition.map { plan!.sectionStarts(after: $0, within: Double(window)) }
                    == true)
        {
            changeLook(.drift, over: calmFade, base: base, mingle: driftMingles)
            event = event ?? .look(looks.look.formation)
        }
        if clumpedFor >= Self.clumpSeconds, began || isIdle {
            clumpedFor = 0
            if intense && !holdsLook {
                fire(.comet, why: Self.unclump, into: &direction, orchestrated: orchestratedNow)
                event = .unclump(.comet)
            } else {
                loosenFor = Self.loosenSeconds
                note("unclump: spread")
                event = .unclump(.spread)
            }
        }
        loosen.target = loosenFor > 0 ? Self.loosenSpread : 0
        let heardBeats = grid == nil ? Self.kickHeardBeats : Self.gridKickHeardBeats
        let kicked = began && sinceLow < heardBeats * beat
        let kickFires = stepPulse(
            &direction, features: features, lowRose: lowRose, kicked: kicked, beat: beat, dt: dt)
        if let event, event != .bar { lastEvent = event }
        direction.event = event

        // What the dynamics read: the swell, or after a comeback the fast intensity.
        drive = intensity.swell + (max(fast, intensity.swell) - intensity.swell) * comeback
        stepQuick(dt: dt)
        let (drifting, own, bodyCalm) = stepBody(outlook?.kind, base: base, dt: dt, beat: beat)
        let pace = own * (1 + QuickFeel.faster * quick)
        let speedDrive = max(speedFall.step(drive, dt: dt) - Self.calmField * bodyCalm, 0)

        // The drift.
        let quiet: Float = cues.isBreakdown ? 0.4 : 1
        let wander = exp2(0.7 * sin(0.07 * seconds + phases[15]))
        let rateTarget =
            base.float(.driftRate) * (0.4 + 1.2 * intensity.value) * quiet * wander * drifting
            * (0.6 + 0.8 * (character.traits.pace * (1 - traits.calm) + traits.pace * traits.calm))
        driftRate += (rateTarget - driftRate) * SongCues.share(dt, Self.rateSeconds)
        driftSeconds += dt * driftRate
        hueTurns += dt * driftRate / Self.hueTurnSeconds * hueLead.free * answerBudget.quiet.hueTurn
        hueTurns -= hueTurns.rounded(.down)
        let ease = SongCues.share(dt, 0.5 * beat)
        hueJump.step(ease)
        spin.step(ease)
        flow.step(ease)
        spreadShift.step(SongCues.share(dt, beat))
        loosen.step(SongCues.share(dt, 1))
        // Coming back from a quiet part, a look's ease runs in two beats.
        looks.step(
            dt: dt, fastest: comeback > 0.5 ? LookEase.comebackCap(looks, beat, base) : nil,
            hidden: takenOver)
        holdFixedLook(over: Float(Self.barBeats) * beat, base: base)
        breakdownSeconds = cues.isBreakdown ? breakdownSeconds + dt : 0
        // Where drops matter, a build gathers, dims and slows the flock toward its drop, and
        // lets go over a beat after it.
        // With the map the build is the preparation for the next planned event, which rises
        // over a beat, so a map arriving partway through one doesn't snap it.
        if planning {
            build.target = max(planned.prepare, entranceAnswer.kit.gathering)
        } else {
            build.target = min(breakdownSeconds / (Self.buildBeats * beat), 1) * heavy
            build.value = build.target > build.value ? build.target : build.value
        }
        build.step(SongCues.share(dt, beat))
        let shownShare = SongCues.share(dt, 2)
        shown.hardness += (traits.hardness - shown.hardness) * shownShare
        shown.calm += (traits.calm - shown.calm) * shownShare
        let shownCut = TrackCharacter.smooth(shown.hardness, LookDirector.hardCuts)
        afterDrop.step(dt: dt, beat: beat)
        (mids.target, highs.target) = arcAnswer.levels(features)
        mids.step(SongCues.share(dt, 1))
        highs.step(SongCues.share(dt, 1))

        let contrastFrame = contrast.step(
            level: spoken.evened(live.level), isTapped: tapped, isIdle: isIdle, dt: dt)
        if contrastFrame.changeLook && sinceLook >= Float(Self.barBeats) * beat {
            changeLook(.section, over: max(2 * beat, 1), base: base)
            if direction.event == nil {
                let shift = Event.look(looks.look.formation)
                direction.event = shift
                lastEvent = shift
            }
        }
        if contrastFrame.shock > 0 {
            note(String(format: "contrast surge, shock %.2f", contrastFrame.shock))
        }
        let fade = min(seconds / Self.easeInSeconds, 1)
        let wind = stepWind(
            planning ? mappedPosition.map { plan!.windDown(at: $0) } ?? 0 : 0, dt: dt, beat: beat)
        let depth = base.float(.driftDepth) * fade
        let stereoSpread = stepStereo(
            &direction, features: features, base: base, fade: fade, dt: dt)
        stepVoice(
            &direction, features: features, at: planning ? position : nil, fade: fade, dt: dt)
        func w(_ index: Int) -> Float {
            (sin(rates[index] * driftSeconds + phases[index]) + 0.5
                * sin(rates2[index] * driftSeconds + phases2[index])) / 1.5 * wiring.free(index)
        }
        func octaves(_ index: Int, _ reach: Float) -> Float { exp2(depth * reach * w(index)) }
        // The view's own, one slow wave each on the plain clock (ADR 0466).
        let eye = depth * Self.viewSway(rates, phases, at: seconds)
        // A second wanderer from each, a quarter turn on.
        func w2(_ index: Int) -> Float {
            (cos(rates[index] * driftSeconds + phases[index]) + 0.5
                * cos(rates2[index] * driftSeconds + phases2[index])) / 1.5
        }
        // -1 at the quietest, 1 at the most intense, eased in from the start.
        let loud = (2 * drive - 1) * fade
        func dynamic(_ tune: Tune) -> Float { base.float(tune) * loud }
        // A loud part keeps only a fifth of its look's tightening: the vortex's and the
        // shells' attraction and spin and weak flow packed hard techno into a clump. The
        // formations' own forces stay whole.
        var lookShape = looks.shape
        let shaped = lookShape.mixed(with: LookShape(), Self.loudShare(loud))
        // Quiet fills the picture: the field is fully spread up to `Self.fullField`'s low end,
        // eases to none at its top, and a loud part's tightening goes on from there.
        // A calm track's field holds that much further up: its loud parts stay a field, and
        // as slow as a quieter track's.
        let fieldDrive = max(drive - Self.calmField * bodyCalm, 0)
        spreadPush.target =
            ((1 - TrackCharacter.smooth(fieldDrive, Self.fullField)) - max(2 * fieldDrive - 1, 0))
            * fade
        spreadPush.step(SongCues.share(dt, 2 * beat))
        // The intensity's whitening comes in with the drift.
        let whitening = intensity.value * fade
        let white = base.float(.intensityWhite)
        func clamped(_ tune: Tune, _ value: Float) -> Float {
            min(max(value, Float(tune.range.lowerBound)), Float(tune.range.upperBound))
        }
        let rawSpread = clamped(
            .spread,
            base.float(.spread) + shaped.spread + spreadShift.value + loosen.value
                + ambience.frame.spread
                + depth * 0.2 * w(0) + base.float(.dynamicSpread) * spreadPush.value
                - Self.buildGather * build.value + Self.swellSpread * swell
                + Self.windDownSpread * wind + stereoSpread)
        direction.spread = clamped(
            .spread, rawSpread - DynamicContrast.surgeSpreadPull * contrastFrame.surge)
        direction.topSpeed = clamped(
            .topSpeed,
            base.float(.topSpeed) * shaped.pace * octaves(1, 0.5)
                * exp2(base.float(.dynamicSpeed) * (2 * speedDrive - 1) * fade)
                * pace * (1 - Self.buildSlow * build.value) * exp2(Self.swellSpeed * swell)
                * (1 - Self.windDownSpeed * wind)
                * exp2(DynamicContrast.surgeSpeedStops * contrastFrame.surge))
        if base.isOn(.softLimits) {
            CalmForces.apply(
                &direction,
                calming: pace * (1 - Self.buildSlow * build.value) * exp2(Self.swellSpeed * swell)
                    * (1 - Self.windDownSpeed * wind), base: base)
        }
        direction.lowestSpeed = clamped(.lowestSpeed, base.float(.lowestSpeed) * pace)
        direction.speedSpread = reachSpread(
            orchestratedNow.speedSpread, fade: fade, calm: bodyCalm, base: base, dt: dt)
        direction.flowSpeed = clamped(.flowSpeed, base.float(.flowSpeed) * pace)
        direction.pathSpeed = clamped(
            .pathSpeed, base.float(.pathSpeed) * shaped.pace * octaves(2, 0.7) * pace)
        direction.orbAttraction = clamped(
            .orbAttraction, base.float(.orbAttraction) * shaped.attraction * octaves(3, 0.8))
        direction.orbSpin = clamped(
            .orbSpin, base.float(.orbSpin) * shaped.spin * octaves(4, 0.8) * pace)
        direction.flowStrength = clamped(
            .flowStrength, base.float(.flowStrength) * shaped.flow * octaves(5, 0.6))
        // The mids make the stirring finer, the highs the streaks longer.
        direction.flowScale = clamped(
            .flowScale,
            base.float(.flowScale) * octaves(6, 0.6)
                * exp2(0.8 * wiring.old * (mids.value - 0.5) * fade))
        direction.streakFrames = clamped(
            .streakFrames,
            base.float(.streakFrames) * octaves(7, 0.7) * exp2(dynamic(.dynamicStreak))
                * exp2(0.6 * (highs.value - 0.5) * fade * wiring.old)
                * exp2(DynamicContrast.surgeStreakStops * contrastFrame.surge))
        direction.cameraDistance = clamped(
            .cameraDistance,
            base.float(.cameraDistance)
                + (shaped.distance + 0.5 * (depth + eye[8])) * ambience.frame.distance
                + base.float(.dynamicDistance) * (1 - drive) * fade)
        direction.fieldOfView = clamped(.fieldOfView, base.float(.fieldOfView) * exp2(0.3 * eye[9]))
        let hue =
            base.float(.baseHue) + hueTurns + depth * 0.3 * w(11) * hueLead.free + hueJump.value
        direction.baseHue = hue - hue.rounded(.down)
        direction.hueBand = clamped(.hueBand, base.float(.hueBand) * octaves(12, 1))
        direction.hueStep = clamped(.hueStep, base.float(.hueStep) + depth * 0.08 * w(13))
        direction.saturation = clamped(
            .saturation, base.float(.saturation) + depth * 0.2 * w(14))
        direction.whiteHot = clamped(
            .whiteHot, base.float(.whiteHot) * (1 - 0.6 * white * whitening))
        direction.heat = clamped(
            .heat, base.float(.heat) + (1 - base.float(.heat)) * white * whitening)
        let hot = min(max((whitening - 0.4) / 0.6, 0), 1)
        direction.whiteness = white * 0.6 * hot * hot * (3 - 2 * hot)
        // Loud parts are brighter by the full stops; quiet ones dim by a third of them, since a
        // quiet part's wide field already carries its light.
        // A calm track doesn't dim at all, and one calm enough to slow gains up to
        // `calmLight`: the owner wants it to lean bright.
        // The calm lift and the ambience's together are capped, since a frame that never
        // reaches its lit share would hold the ambience's at its most.
        stepField(
            &direction, began: began, phrase: phrases != nil ? phrased : nil, kicked: kicked,
            beat: beat, dt: dt, base: base)
        direction.swarm = swarm.step(
            SwarmPhysics.Moment(
                kind: outlook?.kind, isBreakdown: cues.isBreakdown, build: build.value,
                calm: shown.calm, isIdle: isIdle, beatSeconds: beat, dt: dt, drive: drive,
                distinctBands: SwarmPhysics.distinctBands(features.bands, isTapped: tapped),
                macroActive: macro.isActive, hardness: shown.hardness, carried: bodyCalm)
        ).easedIn(fade)
        direction.orchestrated = orchestrate(
            base: base,
            moment: ParameterOrchestrator.Moment(
                dt: dt, driftRate: base.float(.driftRate), fade: fade,
                depth: base.float(.driftDepth), calm: shown.calm, hardness: shown.hardness,
                drive: drive, isBreakdown: cues.isBreakdown, build: build.value,
                sectionKind: outlook?.kind, holds: leadChannels.holds))
        looks.cells.apply(to: &direction)
        let gesturalPassage =
            piano.weight > 0.3 || (!isIdle && intensity.onsetRate < 1.2 && drive < 0.55)
        // The flock's pace, most of which the force scale carries with soft limits on
        // (ADR 0294): the slow trails, the wind and the banks follow it, not the ceiling.
        let flockPace = direction.topSpeed * (base.isOn(.softLimits) ? direction.forceScale : 1)
        direction.ambience = ambience.step(
            dt: dt, calm: shown.calm, body: bodyCalm, topSpeed: flockPace, lit: lit, base: base,
            field: direction.field, focus: focusHold.shown, windUp: wound.value,
            trailMoment: TrailGradation.Moment(
                calm: bodyCalm, drive: drive, isBreakdown: cues.isBreakdown,
                isGestural: gesturalPassage, sectionKind: outlook?.kind))
        direction.orbitSpeed = clamped(
            .orbitSpeed,
            base.float(.orbitSpeed) * octaves(10, 1.2) * own * direction.ambience.orbitSpeed)
        let calmStops = min(
            max(
                Self.calmLight * TrackCharacter.smooth(shown.calm, TrackCharacter.slowing) * fade
                    + log2(direction.ambience.light),
                contrastFrame.visibilityStops * fade),
            base.float(.calmLightCeiling))
        let lightStops =
            dynamic(.intensityLight)
            * (loud < 0
                ? Self.quietLightShare * (1 - shown.calm) * (1 - contrastFrame.quietGuard) : 1)
            + calmStops + DynamicContrast.surgeLightStops * contrastFrame.surge
        direction.light =
            exp2(lightStops) * (1 + 0.6 * base.float(.barAccent) * accent)
            * (1 - Self.buildDim * build.value)
            * exp2(Self.swellLight * swell - Self.windDownLight * wind)
        // A quiet part's shocks are weak, and its kick barely shows; a calm track has no
        // shocks to speak of, a hard one the hardest kick; a drop where drops matter thumps.
        let soft = 1 - 0.8 * shown.calm
        direction.shockScale = max(
            (1 - base.float(.dynamicShocks) * (1 - drive)) * soft, 0.85 * contrastFrame.surge)
        direction.shock = max(direction.shock * direction.shockScale, contrastFrame.shock)
        // The hardest kick is kept for the strongest section.
        direction.kick = max(
            drive * drive.squareRoot() * (0.6 + 0.6 * shown.hardness) * soft
                * (1 + QuickFeel.harder * quick)
                * (heldBack ? Self.heldKick : 1), afterDrop.kick, 0.5 * contrastFrame.surge)
        direction.orbCount =
            base.isOn(.directorOrbs) ? Float(looks.look.orbs) : base.float(.orbCount)
        driveShapes(
            &direction, &lookShape.shapes, features: features, dt: dt, beat: beat, began: began,
            kicked: lowRose, phrase: phrased, section: planned.entered != nil,
            lowOnset: direction.lowOnset ?? onsets[0], loud: loud, base: base)
        direction.look = LookFrame(
            shape: lookShape, geometry: looks.geometry, fromPalette: looks.fromPalette,
            palette: looks.look.palette, paletteShare: looks.paletteShare,
            arrangement: looks.look.arrangement,
            pairing: base.float(.orbPairing) * max(0, 1.4 * w2(12) - 0.4) * fade,
            selfStir: direction.orchestrated.selfStir,
            strobe: 1 + base.float(.strobe) * shownCut, orbsAtOnce: orbsAtOnce)
        direction.pumpMost = Direction.pumpMost(calm: shown.calm)
        orbsAtOnce = false
        stepCuts(
            &direction, dt: dt, began: began,
            downbeat: phrased || opens(planned.entered, fired: fired),
            sectionStart: opens(planned.entered, fired: fired), beat: beat, base: base,
            position: planning ? mappedPosition : nil, toDrop: planned.toDrop,
            resting: !live.isTapped || live.level < SongCues.silentLevel)
        if direction.camera.cut { note("camera cut") }
        followMelody(features, dt: dt, base: base)
        stepTrackers(features)
        direction.melodyHue = melody.hue
        direction.color = colorist.step(
            features, dt: dt, calm: shown.calm, keyColor: base.float(.keyColor),
            timbreColor: base.float(.timbreColor), elementColor: base.float(.elementColor))
        stepScheme(
            &direction, at: planning ? mappedPosition : nil, began: began, base: base, dt: dt)
        stepPiano(&direction, features: features, dt: dt, base: base)
        stepLeads(features, direction, planned, began, planning ? mappedPosition : nil, base, dt)
        direction.baseHue = leadHue(direction, features, base: base, dt: dt)
        direction.hueFree = hueLead.free
        direction.spin = spin.value
        direction.flow = flow.value
        let sleepFrame = sleep.step(isIdle: isIdle, dt: dt)
        IdleSleep.apply(
            to: &direction, frame: sleepFrame, base: base, loosen: loosen.value,
            surge: contrastFrame.surge)
        direction.setSwarmValues(base: base, speciesAllowed: speciesAllowed)
        paced.pace(&direction, dt: dt, drifting: base.float(.driftDepth) > 0)
        stepLeadIn(&direction, position: planning ? mappedPosition : nil, dt: dt, base: base)
        stepLayers(&direction, position: planning ? mappedPosition : nil, dt: dt, beat: beat)
        holdFocus(&direction, focus: focus, dt: dt, base: base)
        stepDropMove(&direction, base: base, dt: dt, beat: beat)
        stepDrumWaves(
            &direction, kickFires: kickFires, features: features, beat: beat, dt: dt, base: base)
        stepRise(&direction, base: base, dt: dt, beat: beat)
        stepBreath(&direction, base: base, dt: dt, beat: beat, gridded: grid != nil)
        stepAnswers(&direction, features, live, at: planning ? mappedPosition : nil, base, dt)
        return focused(direction, base: base, dt: dt)
    }
}
