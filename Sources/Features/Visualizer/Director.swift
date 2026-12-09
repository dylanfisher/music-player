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
struct Director {
    static let barBeats = 4
    static let sectionBeats = 64
    /// At most one burst in this many beats, in seconds at the beat's length, which a drop's
    /// realigning of the count or an unlocked clock counting onsets can't shorten.
    static let burstBeats = 32
    /// A drop moves the count to a phrase's downbeat at most once in this many beats; a drop
    /// with no burst is a shock this share of a burst's size.
    static let dropBeats: Float = 16
    static let smallDrop: Float = 0.3
    /// A drop bursts, decided on its own frame, when the music before the breakdown was
    /// intense, its peak, which falls over `peakSeconds` outside a breakdown and is held in
    /// one, reaching the burst's threshold; when it had a steady kick, at least `steadyKick`
    /// low onsets a beat over the `peakSeconds` before the breakdown, so the drop brings back
    /// a kick that was there, not a rare low hit in music without one; and when the track
    /// isn't calm. The onset itself has no size to judge: the analysis gives each one as 1.
    static let peakSeconds: Float = 16
    static let steadyKick: Float = 0.4
    /// The beats a breakdown must hold, past the four it takes to start, for its drop to
    /// burst: the hard reference track's outro falls for under one before its last kick.
    static let heldBreakdownBeats: Float = 2
    /// How long the flock must stay under the clump threshold before it's loosened, and for
    /// how long a loosening spread holds before it eases back.
    static let clumpSeconds: Float = 4
    static let loosenSeconds: Float = 6
    static let loosenSpread: Float = 0.6
    /// Silence this long, in seconds, is as idle as nothing tapped.
    static let idleSeconds: Float = 2
    /// What an idle phrase's downbeat can do: nothing that crosses the flock.
    static let idleEvents: [PhraseEvent] = [.hueJump, .flowFlip, .spread]
    /// What a phrase's downbeat can do when the music isn't intense enough for a comet.
    static let gentleEvents: [PhraseEvent] = [.hueJump, .spinFlip, .flowFlip, .spread]
    /// The drift's depth, the dynamics and the intensity's whitening come in over this many
    /// seconds from the director's start, so switching it on moves nothing in one frame.
    static let easeInSeconds: Float = 2
    /// A phrase's downbeat this soon after a burst, in beats, takes it as its event.
    static let mergeBeats: Float = 0.5
    /// After a comeback the dynamics read the fast intensity, handing back to the swell over
    /// this many beats.
    static let comebackBeats: Float = 4
    static let comebackRiseSeconds: Float = 0.1
    /// No entrance in a track's first seconds: the onsets' rate, started over with it and
    /// weighing as much as the level, climbs for about this long.
    static let entranceSeconds: Float = 10
    /// The drive between which the flock goes from a full field to none, so a quiet track's
    /// loudest part, which reads about 0.3, is still a wide field.
    static let fullField: ClosedRange<Float> = 0.3...0.6
    /// How far up a fully calm track's full field reaches past it: the owner's ambient tracks
    /// read up to 0.6 at their loudest and should stay a field that fills the frame.
    static let calmField: Float = 0.4
    /// How far a look's tightening (its pace, attraction, spin, flow, spread and distance, not
    /// its formation's own forces) is blended toward the ribbons at full intensity.
    static let loudMoodShare: Float = 0.8
    /// How much of the intensity's stops of light a quiet part dims by.
    static let quietLightShare: Float = 1.0 / 3
    /// The stops of light a fully calm track gains: its slow particles draw short lines, so
    /// the owner's ambient tracks drew a field near black at no dimming at all.
    static let calmLight: Float = 3
    /// A look's ease after a comeback runs in this many beats, no faster, so no value moves
    /// more than 3 of its spans a second.
    static let comebackLookBeats: Float = 2
    /// A section's downbeat this soon after a burst's change of look, in beats, keeps it.
    static let lookHoldBeats = sectionBeats / 2
    /// How long a takeover lasts before a phrase's downbeat gathers it, in beats, and how
    /// long the gathering takes.
    static let takeoverBeats = 16
    static let gatherBeats: Float = 2
    /// How long a dubstep build takes to gather and dim the flock fully, in beats, and how
    /// far it gathers, dims and slows it.
    static let buildBeats: Float = 8
    static let buildGather: Float = 0.5
    static let buildDim: Float = 0.5
    static let buildSlow: Float = 0.3
    /// The drops trait from which a build gathers and a drop gets the largest burst.
    static let dropHeavy: ClosedRange<Float> = 0.5...0.9
    /// The intensity under which a part is quiet and over which it is loud, for the log and
    /// the bar shocks, and how far back it must come to leave.
    static let quietIntensity: Float = 0.3
    static let loudIntensity: Float = 0.7
    static let zoneMargin: Float = 0.05
    /// How far a trait of the character moves before the log says so again.
    static let characterLogged: Float = 0.15
    /// How far back from `LookDirector.calmLooks` the calm must come for the log to call it
    /// over.
    static let calmLeaving: Float = 0.1
    /// The wanderers' rates on the drift clock, in radians a second at rate 1, so each
    /// value turns over in about 13 to 40 seconds.
    static let slowestWander: Float = 0.15
    static let fastestWander: Float = 0.5
    /// Seconds for one turn of the hue around the wheel at drift rate 1.
    static let hueTurnSeconds: Float = 150
    /// How long the drift's rate takes to follow the music.
    static let rateSeconds: Float = 2
    /// The beats after the last low onset over which the kick counts as heard, for the
    /// pulse on the beat.
    static let kickHeardBeats: Float = 2
    /// With the map's grid, a beat shows its kick only if one was heard within about a beat:
    /// the grid runs on through a breakdown, the kick doesn't. A quarter over a beat, so a
    /// kick heard a little before its beat still counts.
    static let gridKickHeardBeats: Float = 1.25
    /// How far, in beats, a low onset may be from a grid beat to nudge the grid's phase, the
    /// most the nudge goes, and the share of the gap each onset closes.
    static let nudgeReach = 0.25
    static let nudgeShare = 0.1
    /// A gap under this, about a frame and a half at 138 BPM, is the frame's own and moves
    /// nothing.
    static let nudgeDeadband = 0.03
    /// How fast the pulse on the beat decays, as the analysis's onsets do.
    static let beatKickSeconds: Float = 0.15
    /// How long the level and bands the director reads take to follow the music, whatever the
    /// panel's smoothing gives the flock: its values were tuned on input eased this much, and
    /// with none they'd jump with each frame's level (ADR 0248).
    static let heardSeconds: Float = 0.3
    /// The melody's palette comes in and goes over this many seconds.
    static let melodyFade: Float = 3
    /// A calm look's drift waits this long past the last change's crossfade.
    static let driftMargin: Float = 10
    /// The wanderers: one for each value moved, and the last for the drift's rate.
    static let wanderers = 16
    static let phraseEvents = PhraseEvent.allCases

    private(set) var clock = BeatClock()
    private(set) var cues = SongCues()
    private(set) var intensity = Intensity()
    private(set) var character = TrackCharacter()
    private(set) var log: DirectorLog
    private(set) var looks = LookDirector()
    /// What it adds over minutes: the calm haze, slow trails, tracers and the calm hold.
    private(set) var ambience = Ambience(seed: 1)
    /// The camera's cuts and pushes, and the melody's note and palette (ADR 0250).
    private var cuts = CameraCuts(seed: 1)
    private(set) var melody = Melody()
    /// The palette the melody's took over from, to go back to.
    private var beforeMelody = Palette.hues
    /// The plan from the song's map, once the app hands it over, for this track only.
    private(set) var plan: SongPlan?
    /// Whether the last step planned from the map, for the log.
    private var wasPlanning = false
    /// Whether the takeover is held back for the strongest section, this step.
    private var heldBack = false
    /// A planned swell, and the size it fades from.
    private var swell: Float = 0
    private var swellAim: Float = 0
    /// Seconds since the last change of look.
    private var sinceLook: Float = 0
    private(set) var lastEvent: Event?
    /// The phrase length the last step used, for the readouts.
    private(set) var phraseBeats = PhraseLength.beats16.beats
    /// What the dynamics read, the swell or after a comeback the fast intensity.
    private(set) var drive: Float = 0.5
    /// The beat of the last change of look.
    private var lookBeat = Int.min / 2
    /// Whether the last frame had the director's orbs change at once.
    private var orbsAtOnce = false
    /// How long the breakdown now has lasted, for a build.
    private var breakdownSeconds: Float = 0
    /// The kick a drop gives where drops matter, decaying over a beat.
    private var dropKick: Float = 0
    /// The mids and highs, eased.
    private var mids = Eased(0)
    private var highs = Eased(0)
    /// The character as it shapes the kick, the shocks and the strobe, eased, so a new track's
    /// character doesn't jump them; and a build, eased back after its drop.
    private var shown = TrackCharacter.Traits.neutral
    private var build = Eased(0)
    private var lastPhrase: PhraseEvent?
    private var driftSeconds: Float = 0
    private var driftRate: Float = 1
    private var seconds: Float = 0
    /// Seconds into the track, for the log.
    private var trackSeconds: Float = 0
    private var hueTurns: Float = 0
    /// Each eased toward its target: the hue jumps added up, the spin's and flow's signs, the
    /// spread a phrase added, and a clump's loosening.
    private var hueJump = Eased(0)
    private var spin = Eased(1)
    private var flow = Eased(1)
    private var spreadShift = Eased(0)
    /// The intensity's push on the spread, eased over two beats.
    private var spreadPush = Eased(0)
    private var loosen = Eased(0)
    private var loosenFor: Float = 0
    private var accent: Float = 0
    private var clumpedFor: Float = 0
    private var sinceBurst: Float = .infinity
    private var sinceDrop: Float = .infinity
    /// The highest the swell has been lately, outside a breakdown: how intense the music
    /// before one was.
    private var peak: Float = 0
    /// Low onsets a second outside a breakdown, over `peakSeconds`, held in one.
    private var kickRate: Float = 0
    /// Drops heard on this track, for the character.
    private var drops = 0
    /// The character as last logged.
    private var loggedTraits = TrackCharacter.Traits.neutral
    private var comeback: Float = 0
    private var comebackAim: Float = 0
    /// The fast intensity a beat apart over the last `lullBeats`, newest first, for a return.
    private var beatFast = [Float](repeating: 1, count: Self.lullBeats)
    private var sinceSample: Float = 0
    /// The pulse on the beat, and the seconds since the last low onset.
    private var beatKick: Float = 0
    private var sinceLow: Float = .infinity
    private var quietFor: Float = 0
    private var idlePhrases = 0
    private(set) var isIdle = true
    private var lastOnsets = SIMD3<Float>.zero
    /// The level and bands eased over `heardSeconds`; nil until the first step.
    private var heard: LiveFeatures?
    /// The seeks the position had counted at the last step.
    private var seeks = 0
    /// The beats the grid's phase is moved by, toward the live low onsets.
    private(set) var gridNudge = 0.0
    /// Seconds since the log last said the map held a live burst back.
    private var sinceHeldBurst = Float.infinity
    private var wasTapped = false
    private var wasLocked = false
    private var wasBreakdown = false
    /// -1 quiet, 0 between, 1 loud, as last logged.
    private var zone = 0
    private var wasCalm = false
    private var random: SeededRandom
    /// Each wanderer's two rates and phases.
    private var rates = SIMD16<Float>.zero
    private var rates2 = SIMD16<Float>.zero
    private var phases = SIMD16<Float>.zero
    private var phases2 = SIMD16<Float>.zero

    /// `log` carries over from a director this one replaces.
    init(seed: UInt32 = 1, log: DirectorLog = DirectorLog()) {
        random = SeededRandom(seed: seed)
        ambience = Ambience(seed: seed)
        cuts = CameraCuts(seed: seed)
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
    mutating func startTrack(_ track: VisualizedTrack?, seed: UInt32? = nil) {
        if let seed {
            random = SeededRandom(seed: seed)
            ambience.reseed(seed)
            cuts = CameraCuts(seed: seed)
        }
        intensity.startTrack()
        cues = SongCues()
        plan = nil
        // The last track's tempo, onsets and lulls say nothing of this one.
        clock = BeatClock()
        lookBeat = Int.min / 2
        gridNudge = 0
        beatFast = [Float](repeating: 1, count: Self.lullBeats)
        sinceSample = 0
        sinceBurst = .infinity
        comebackAim = 0
        character.start(track)
        trackSeconds = 0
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
    }

    /// The song's map for the track now (ADR 0249): from the next step with a position, the
    /// director plans from it.
    mutating func useMap(_ map: SongMap) {
        let made = SongPlan(map: map, families: character.families, phraseBeats: phraseBeats)
        plan = made
        note("map: " + made.summary)
    }

    /// Writes `text` to the log at the time and beat now.
    mutating func note(_ text: String) {
        log.add(text, seconds: trackSeconds, beat: clock.beats)
    }

    /// The step for a frame of `dt` seconds with `features`, the last `occupancy` and `lit`
    /// share of the frame counted, and the panel's values `base`; `position`, the seconds into the track played now, lets it
    /// plan from the map, and `seeks`, the seeks counted, says when it jumped. The position is
    /// what the output has taken, ahead of what is heard by the device's latency, so Map Lead
    /// moves it back.
    mutating func step(
        features live: LiveFeatures, occupancy: Float?, lit: Float? = nil, dt: Float,
        base: TuningValues, position reported: Double? = nil, seeks: Int = 0
    ) -> Direction {
        let position = reported.map { $0 - Double(base.float(.mapLead)) }
        let jumped = seeks != self.seeks
        self.seeks = seeks
        if jumped { gridNudge = 0 }
        var features = live
        if let heard {
            let share = 1 - exp(-dt / Self.heardSeconds)
            features.level = heard.level + (live.level - heard.level) * share
            features.bands = heard.bands + (live.bands - heard.bands) * share
        }
        heard = features
        var direction = Direction(base: base)
        let planning = plan != nil && position != nil && base.isOn(.planFromMap)
        if planning != wasPlanning {
            wasPlanning = planning
            note(planning ? "planning from the map" : "live, without the map")
        }
        var planned = SongPlan.Step()
        if planning, let position {
            planned = plan!.advance(
                to: position, dt: dt, leadBeats: base.float(.planLead), sought: jumped)
            if planned.sought { note(String(format: "at %.1f s in the map", position)) }
        }
        let grid = planning ? plan?.map.beats : nil
        let gridBeat = position.flatMap { position in
            grid.flatMap { _ in plan?.beat(at: position).map { $0 + gridNudge } }
        }
        heldBack = planning && position.map { plan!.holdsBack(at: $0) } == true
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
        var low: Float = 0
        for band in Orbs.lowBands { low += features.bands[band] }
        low /= Float(Orbs.lowBands.count)
        phraseBeats = base.choice(.phraseLength, as: PhraseLength.self).beats
        if dt > 0 {
            quietFor = !tapped || features.level < SongCues.silentLevel ? quietFor + dt : 0
        }
        isIdle = !tapped || quietFor >= Self.idleSeconds
        // With a grid the beat is the map's from its first beat; the live onsets still say
        // whether a kick is sounding.
        var began =
            if let grid, let gridBeat {
                clock.follow(
                    beat: gridBeat, beatSeconds: Float(grid.beatSeconds), sought: planned.sought)
            } else {
                clock.advance(lowOnset: onsets[0], isTapped: tapped && !isIdle, dt: dt)
            }
        let beat = clock.beatSeconds
        if dt > 0 {
            sinceLow = lowRose ? 0 : sinceLow + dt
            beatKick *= exp(-dt / Self.beatKickSeconds)
        }
        let cue = cues.advance(
            low: low, level: features.level, lowOnset: lowRose, isTapped: tapped,
            beatSeconds: beat, dt: dt)
        intensity.advance(
            level: features.level, low: low, onsets: rises, isTapped: tapped, beatSeconds: beat,
            range: planning ? plan?.range : nil, dt: dt)
        character.advance(
            TrackCharacter.Heard(
                onsetRate: intensity.onsetRate, isLocked: clock.isLocked, bpm: clock.bpm,
                level: tapped ? features.level : 0, low: tapped ? low : 0,
                span: intensity.span, drops: drops),
            fast: intensity.fast, slowing: base.float(.calmSlowing), beatSeconds: beat,
            isIdle: isIdle, mapped: planning ? plan?.traits : nil, dt: dt)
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
        let burstAt = base.float(.burstIntensity)
        let traits = character.traits
        // Hard music cuts on phrases; a calm track gets no comets.
        let hardCut = TrackCharacter.smooth(traits.hardness, LookDirector.hardCuts)
        let intense =
            !isIdle && fast >= base.float(.cometIntensity)
            && traits.calm < LookDirector.calmLooks

        var event: Event?
        func fire(_ kind: PhraseEvent, why: String) {
            switch kind {
            case .comet: direction.comet = base.float(.directorComet)
            case .hueJump:
                hueJump.target += base.float(.directorShift) * (0.25 + 0.2 * random.next())
            case .spinFlip: spin.target = -spin.target
            case .flowFlip: flow.target = -flow.target
            case .spread:
                spreadShift.target =
                    spreadShift.target > 0
                    ? 0 : base.float(.directorShift) * (0.55 + 0.3 * random.next())
            }
            note("\(why): \(kind.rawValue)")
        }
        // Where drops matter, a drop's burst is the largest there is, with the thump.
        let heavy = TrackCharacter.smooth(traits.drops, Self.dropHeavy)
        let dropLed = plan?.dropLed == true
        // A planned drop is sized by its rank, the largest drop the largest burst, and leaves
        // the plainly different look of its section at once: a takeover for the largest.
        func burst(_ reason: BurstReason, planned: SongPlan.Event? = nil) {
            let size = planned.map { $0.size * (dropLed ? Self.dropLedBurst : 1) } ?? 1
            direction.burst =
                base.float(.directorBurst) * (reason == .drop ? 1 + heavy : 1) * size
            if reason == .drop { dropKick = heavy * min(size, 1) }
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
                changeLook(
                    .burst, over: dropLed ? beat : base.float(.burstSeconds), base: base,
                    takeover: planned.size >= 1 ? true : nil)
                orbsAtOnce = true
            } else if clock.beats - lookBeat >= Self.barBeats {
                changeLook(.burst, over: base.float(.burstSeconds), base: base)
                orbsAtOnce = true
            }
            hueJump.target += base.float(.directorShift) * (0.25 + 0.2 * random.next())
        }
        // With the map, a live burst is one it vouches for (`SongPlan.allowsLiveBurst`); one
        // it holds back is logged, at most once a burst's spacing, so the owner can see it.
        let vouched =
            !planning || position.map { plan!.allowsLiveBurst(at: $0, fast: fast) } == true
        func mayBurst() -> Bool {
            guard !isIdle, sinceBurst >= Float(Self.burstBeats) * beat else { return false }
            guard vouched else {
                if sinceHeldBurst >= Float(Self.burstBeats) * beat {
                    sinceHeldBurst = 0
                    note(
                        String(format: "live burst held back by the map, fast intensity %.2f", fast)
                    )
                }
                return false
            }
            return true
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
            trackSeconds >= Self.lullSeconds, character.calm < LookDirector.calmLooks,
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
                // The map's grid already counts them.
                if grid == nil, clock.align(to: phraseBeats) { began = true }
            }
            let steady = kickRate * beat >= Self.steadyKick
            // An outro's kick after a fall of a few beats isn't a drop: the breakdown must
            // have held a while.
            let held = breakdownSeconds >= Self.heldBreakdownBeats * beat
            if peak >= burstAt && steady && held && character.calm < LookDirector.calmLooks
                && mayBurst()
            {
                burst(.drop)
            } else if sinceBurst > 0 {
                // Kick-light music can fall quiet and return every few beats: only a shock.
                direction.shock = base.float(.directorBurst) * Self.smallDrop
                note(
                    String(
                        format: "drop with no burst, intensity before it %.2f, kicks a beat %.2f",
                        peak, kickRate * beat))
            }
        case .surge:
            event = event ?? .cue(.surge)
            if intense { fire(.comet, why: "surge") }
        case .soundAfterSilence:
            event = event ?? .cue(.soundAfterSilence)
            character.startOver()
            peak = 0
            kickRate = 0
        case nil: break
        }
        if let fired = planned.fired, !isIdle {
            comebackAim = 1
            switch fired.kind {
            case .drop: burst(.drop, planned: fired)
            case .arrival:
                swellAim = max(swellAim, fired.size * base.float(.arrivalSwell))
                event = .swell
                note("swell: \(fired.description)")
            }
        }
        if let coming = planned.announced, let position {
            let left = coming.seconds - position
            note(
                grid.map {
                    "\(coming.description) in \(Int((left / $0.beatSeconds).rounded())) beats"
                } ?? String(format: "%@ in %.0f s", coming.description, left))
        }
        if let index = planned.entered, let plan {
            let section = plan.map.sections[index]
            note(
                String(
                    format: "section %d of %d: %@, intensity %.2f", index + 1,
                    plan.map.sections.count, section.kind.rawValue, section.intensity))
        }
        if let occupancy, occupancy < base.float(.clumpOccupancy), dt > 0 {
            clumpedFor += dt
        } else if dt > 0 {
            clumpedFor = 0
        }

        // Calm music eases between looks over two bars, hard music over half of one.
        let lookEase = Float(Self.barBeats) * beat * (1 + traits.calm) * (1 - 0.5 * hardCut)
        // With the map a look changes where a section starts, unless the drop that opens it
        // changes it.
        if let index = planned.entered,
            plan?.events.contains(where: { $0.section == index && $0.isDrop }) != true,
            sinceLook >= Float(Self.barBeats) * beat
        {
            changeLook(.section, over: lookEase, base: base)
            event = event ?? .look(looks.look.formation)
        }
        let withinSection =
            traits.calm > LookDirector.calmLooks
            ? Float.infinity
            : Self.slowestLook - (Self.slowestLook - Self.fastestLook) * traits.pace
        if began {
            let count = clock.beats
            if looks.look.formation == .takeover, count % phraseBeats == 0,
                count - lookBeat >= Self.takeoverBeats
            {
                // A takeover ends on a downbeat, gathering to a shape that fills the frame;
                // a calm track's takeover gathers over its slow ease, with no snap.
                let calm = traits.calm > LookDirector.calmLooks
                changeLook(.gather, over: calm ? lookEase : Self.gatherBeats * beat, base: base)
                event = event ?? .look(looks.look.formation)
            } else if planning {
                // A long section changes look within it on a phrase's downbeat, at the pace's
                // rate: hard music one axis, the rest its formation.
                if count % phraseBeats == 0, sinceLook >= withinSection {
                    changeLook(hardCut > 0.5 ? .cut : .section, over: lookEase, base: base)
                    event = event ?? .look(looks.look.formation)
                }
            } else if count % Self.sectionBeats == 0 && count - lookBeat >= Self.lookHoldBeats {
                changeLook(.section, over: lookEase, base: base)
                event = event ?? .look(looks.look.formation)
            } else if hardCut > 0.5, count % phraseBeats == 0, count - lookBeat >= phraseBeats {
                // Hard music cuts on phrases: a new formation every other one, one other axis
                // on the rest.
                let reason: LookDirector.Reason =
                    (count / phraseBeats) % 2 == 0 ? .section : .cut
                changeLook(reason, over: beat, base: base)
                event = event ?? .look(looks.look.formation)
            }
            if count % phraseBeats == 0 {
                idlePhrases += 1
                // Idle, every other phrase does nothing.
                if !isIdle || idlePhrases % 2 == 1 {
                    if !isIdle && sinceBurst < Self.mergeBeats * beat {
                        // The drop's burst, on this downbeat or just before it, is its event.
                        event = event ?? .cue(.drop)
                    } else {
                        // With the map, a comet lands on the first phrase of an intense
                        // section, and only there: a hard track's every phrase had been
                        // a chance of one, a dozen in a track.
                        let opens = planning && position.map { plan!.opensSection(at: $0) } == true
                        let choices =
                            isIdle
                            ? Self.idleEvents
                            : intense && !planning ? Self.phraseEvents : Self.gentleEvents
                        let kind =
                            planning && intense && opens && lastPhrase != .comet
                            ? .comet : random.pick(from: choices, avoiding: lastPhrase)
                        fire(kind, why: "phrase")
                        lastPhrase = kind
                        if event == nil || event == .look(looks.look.formation) {
                            event = .phrase(kind)
                        }
                    }
                }
            } else if count % Self.barBeats == 0 && !isIdle && drive >= Self.quietIntensity {
                direction.shock = base.float(.barAccent) * (1 - traits.calm)
                accent = 1
                event = event ?? .bar
            }
        }
        // A calm look holds no longer than the hold, then part of it changes by a slow fade:
        // never inside the last change's fade, nor where a section's change is due within it.
        let calmFade = base.float(.ambientFade)
        if Ambience.isCalm(traits.calm),
            sinceLook >= max(ambience.frame.hold, calmFade + Self.driftMargin),
            !(planning
                && position.map { plan!.sectionStarts(after: $0, within: Double(calmFade)) }
                    == true)
        {
            changeLook(.drift, over: calmFade, base: base)
            event = event ?? .look(looks.look.formation)
        }
        if clumpedFor >= Self.clumpSeconds, began || isIdle {
            clumpedFor = 0
            if intense {
                fire(.comet, why: "unclump")
                event = .unclump(.comet)
            } else {
                loosenFor = Self.loosenSeconds
                note("unclump: spread")
                event = .unclump(.spread)
            }
        }
        loosen.target = loosenFor > 0 ? Self.loosenSpread : 0
        let heardBeats = grid == nil ? Self.kickHeardBeats : Self.gridKickHeardBeats
        if began && sinceLow < heardBeats * beat { beatKick = 1 }
        if clock.isLocked && !isIdle { direction.lowOnset = beatKick }
        if let event, event != .bar { lastEvent = event }
        direction.event = event

        // What the dynamics read: the swell, or after a comeback the fast intensity.
        drive = intensity.swell + (max(fast, intensity.swell) - intensity.swell) * comeback
        let pace = character.paceScale

        // The drift.
        let quiet: Float = cues.isBreakdown ? 0.4 : 1
        let wander = exp2(0.7 * sin(0.07 * seconds + phases[15]))
        let rateTarget =
            base.float(.driftRate) * (0.4 + 1.2 * intensity.value) * quiet * wander * pace
            * (0.6 + 0.8 * traits.pace)
        driftRate += (rateTarget - driftRate) * SongCues.share(dt, Self.rateSeconds)
        driftSeconds += dt * driftRate
        hueTurns += dt * driftRate / Self.hueTurnSeconds
        hueTurns -= hueTurns.rounded(.down)
        let ease = SongCues.share(dt, 0.5 * beat)
        hueJump.step(ease)
        spin.step(ease)
        flow.step(ease)
        spreadShift.step(SongCues.share(dt, beat))
        loosen.step(SongCues.share(dt, 1))
        // Coming back from a quiet part, a look's ease runs in two beats.
        looks.step(dt: dt, fastest: comeback > 0.5 ? Self.comebackLookBeats * beat : nil)
        if looks.hold(LookFrame.fixedLook(base), over: Float(Self.barBeats) * beat) {
            note("look: \(looks.look.description), from the panel")
        }
        breakdownSeconds = cues.isBreakdown ? breakdownSeconds + dt : 0
        // Where drops matter, a build gathers, dims and slows the flock toward its drop, and
        // lets go over a beat after it.
        // With the map the build is the preparation for the next planned event, which rises
        // over a beat, so a map arriving partway through one doesn't snap it.
        if planning {
            build.target = planned.prepare
        } else {
            build.target = min(breakdownSeconds / (Self.buildBeats * beat), 1) * heavy
            build.value = build.target > build.value ? build.target : build.value
        }
        build.step(SongCues.share(dt, beat))
        let shownShare = SongCues.share(dt, 2)
        shown.hardness += (traits.hardness - shown.hardness) * shownShare
        shown.calm += (traits.calm - shown.calm) * shownShare
        let shownCut = TrackCharacter.smooth(shown.hardness, LookDirector.hardCuts)
        dropKick *= exp(-dt / beat)
        var mid: Float = 0
        for band in Orbs.groups[1] { mid += features.bands[band] }
        var high: Float = 0
        for band in Orbs.groups[2] { high += features.bands[band] }
        mids.target = tapped ? mid / Float(Orbs.groups[1].count) : 0
        highs.target = tapped ? high / Float(Orbs.groups[2].count) : 0
        mids.step(SongCues.share(dt, 1))
        highs.step(SongCues.share(dt, 1))

        let fade = min(seconds / Self.easeInSeconds, 1)
        let wind = planning ? position.map { plan!.windDown(at: $0) } ?? 0 : 0
        let depth = base.float(.driftDepth) * fade
        func w(_ index: Int) -> Float {
            (sin(rates[index] * driftSeconds + phases[index]) + 0.5
                * sin(rates2[index] * driftSeconds + phases2[index])) / 1.5
        }
        func octaves(_ index: Int, _ reach: Float) -> Float { exp2(depth * reach * w(index)) }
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
        let lookShape = looks.shape
        let shaped = lookShape.mixed(with: LookShape(), Self.loudMoodShare * max(loud, 0))
        // Quiet fills the picture: the field is fully spread up to `Self.fullField`'s low end,
        // eases to none at its top, and a loud part's tightening goes on from there.
        // A calm track's field holds that much further up: its loud parts stay a field, and
        // as slow as a quieter track's.
        let fieldDrive = max(drive - Self.calmField * shown.calm, 0)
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
        direction.spread = clamped(
            .spread,
            base.float(.spread) + shaped.spread + spreadShift.value + loosen.value
                + depth * 0.2 * w(0) + base.float(.dynamicSpread) * spreadPush.value
                - Self.buildGather * build.value + Self.swellSpread * swell
                + Self.windDownSpread * wind)
        direction.topSpeed = clamped(
            .topSpeed,
            base.float(.topSpeed) * shaped.pace * octaves(1, 0.5)
                * exp2(base.float(.dynamicSpeed) * (2 * fieldDrive - 1) * fade)
                * pace * (1 - Self.buildSlow * build.value) * exp2(Self.swellSpeed * swell)
                * (1 - Self.windDownSpeed * wind))
        direction.lowestSpeed = clamped(.lowestSpeed, base.float(.lowestSpeed) * pace)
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
            base.float(.flowScale) * octaves(6, 0.6) * exp2(0.8 * (mids.value - 0.5) * fade))
        direction.streakFrames = clamped(
            .streakFrames,
            base.float(.streakFrames) * octaves(7, 0.7) * exp2(dynamic(.dynamicStreak))
                * exp2(0.6 * (highs.value - 0.5) * fade))
        direction.cameraDistance = clamped(
            .cameraDistance,
            base.float(.cameraDistance)
                + (shaped.distance + depth * (0.5 + 0.5 * w(8))) * ambience.frame.distance
                + base.float(.dynamicDistance) * (1 - drive) * fade)
        direction.fieldOfView = clamped(.fieldOfView, base.float(.fieldOfView) * octaves(9, 0.3))
        direction.orbitSpeed = clamped(
            .orbitSpeed, base.float(.orbitSpeed) * octaves(10, 1.2) * pace)
        let hue = base.float(.baseHue) + hueTurns + depth * 0.3 * w(11) + hueJump.value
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
        direction.ambience = ambience.step(
            dt: dt, calm: shown.calm, topSpeed: direction.topSpeed, lit: lit, base: base)
        let calmStops = min(
            Self.calmLight * TrackCharacter.smooth(shown.calm, TrackCharacter.slowing) * fade
                + log2(direction.ambience.light), base.float(.calmLightCeiling))
        let lightStops =
            dynamic(.intensityLight) * (loud < 0 ? Self.quietLightShare * (1 - shown.calm) : 1)
            + calmStops
        direction.light =
            exp2(lightStops) * (1 + 0.6 * base.float(.barAccent) * accent)
            * (1 - Self.buildDim * build.value)
            * exp2(Self.swellLight * swell - Self.windDownLight * wind)
        // A quiet part's shocks are weak, and its kick barely shows; a calm track has no
        // shocks to speak of, a hard one the hardest kick; a drop where drops matter thumps.
        let soft = 1 - 0.8 * shown.calm
        direction.shockScale = (1 - base.float(.dynamicShocks) * (1 - drive)) * soft
        direction.shock *= direction.shockScale
        // The hardest kick is kept for the strongest section.
        direction.kick = max(
            drive * drive.squareRoot() * (0.6 + 0.6 * shown.hardness) * soft
                * (heldBack ? Self.heldKick : 1), dropKick)
        direction.orbCount =
            base.isOn(.directorOrbs) ? Float(looks.look.orbs) : base.float(.orbCount)
        direction.look = LookFrame(
            shape: lookShape, geometry: looks.geometry, fromPalette: looks.fromPalette,
            palette: looks.look.palette, paletteShare: looks.paletteShare,
            arrangement: looks.look.arrangement,
            pairing: base.float(.orbPairing) * max(0, 1.4 * w2(12) - 0.4) * fade,
            selfStir: base.float(.selfStir) * exp2(depth * 1.2 * w2(13)),
            strobe: 1 + base.float(.strobe) * shownCut, orbsAtOnce: orbsAtOnce)
        orbsAtOnce = false
        direction.camera = cuts.step(
            dt: dt,
            moment: CameraCuts.Moment(
                downbeat: began && clock.beats % phraseBeats == 0 || planned.entered != nil,
                sectionStart: planned.entered != nil,
                burst: direction.burst > 0 || direction.comet > 0,
                beatsSinceBurst: sinceBurst / beat, preparation: build.value,
                hardness: shown.hardness, calm: shown.calm), rate: base.float(.cameraCuts))
        if direction.camera.cut { note("camera cut") }
        followMelody(features, dt: dt, base: base)
        direction.melodyHue = melody.hue
        direction.spin = spin.value
        direction.flow = flow.value
        return direction
    }

    /// Changes the look for `reason`, eased over `seconds`.
    private mutating func changeLook(
        _ reason: LookDirector.Reason, over seconds: Float, base: TuningValues,
        takeover: Bool? = nil
    ) {
        looks.change(
            reason, traits: character.traits, fixed: LookFrame.fixedLook(base), over: seconds,
            takeover: takeover ?? (heldBack ? false : nil), random: &random)
        lookBeat = clock.beats
        sinceLook = 0
        note("look: \(looks.look.description), \(reason.rawValue)")
    }

    /// Hears the melody, and brings its palette in or takes it out as `Melody` asks, unless
    /// the panel fixes the palette.
    private mutating func followMelody(_ features: LiveFeatures, dt: Float, base: TuningValues) {
        let inUse = looks.look.palette == .melody
        let change = melody.step(
            features, dt: dt, order: base.choice(.melodyOrder, as: Melody.Order.self),
            inUse: inUse, perHour: base.float(.melodyColor))
        guard let change, LookFrame.fixedLook(base).palette == .director else { return }
        if change == .enter {
            beforeMelody = looks.look.palette
            looks.usePalette(.melody, over: Self.melodyFade)
        } else {
            looks.usePalette(beforeMelody, over: Self.melodyFade)
        }
        note(
            String(
                format: "melody palette %@, confidence %.2f", change == .enter ? "in" : "out",
                melody.confidence))
    }

    /// N in the window: the next look, every axis the director picks, over a beat.
    mutating func nextLook(base: TuningValues) {
        changeLook(.hand, over: clock.beatSeconds, base: base)
    }

    /// Logs what changed since the last step: the tempo lock, a breakdown, the intensity
    /// crossing into or out of quiet and loud, and the calm.
    private mutating func noteChanges() {
        if clock.isLocked != wasLocked {
            wasLocked = clock.isLocked
            note(
                wasLocked ? String(format: "tempo locked at %.1f BPM", clock.bpm) : "tempo unlocked"
            )
        }
        if cues.isBreakdown != wasBreakdown {
            wasBreakdown = cues.isBreakdown
            note(wasBreakdown ? "breakdown starts" : "breakdown ends")
        }
        let value = drive
        let now =
            switch zone {
            case -1: value > Self.quietIntensity + Self.zoneMargin ? 0 : -1
            case 1: value < Self.loudIntensity - Self.zoneMargin ? 0 : 1
            default: value < Self.quietIntensity ? -1 : value > Self.loudIntensity ? 1 : 0
            }
        if now != zone {
            if zone == -1 { note("out of quiet") }
            if zone == 1 { note("out of loud") }
            if now == -1 { note(String(format: "quiet, intensity %.2f", value)) }
            if now == 1 { note(String(format: "loud, intensity %.2f", value)) }
            zone = now
        }
        if character.traits.distance(to: loggedTraits) >= Self.characterLogged {
            loggedTraits = character.traits
            note("character from the sound: \(loggedTraits.description)")
        }
        let isCalm =
            character.calm > LookDirector.calmLooks - (wasCalm ? Self.calmLeaving : 0)
        if isCalm != wasCalm {
            wasCalm = isCalm
            note(String(format: isCalm ? "calm %.2f, slowing" : "calm over, %.2f", character.calm))
        }
    }

    /// How far the flock is gathered, dimmed and slowed for a drop, 0 to 1.
    var preparation: Float { build.value }

    /// The fast intensity `lullHeld` of the last `lullBeats` beats stayed under.
    private func lullLevel() -> Float { Self.ranked(Self.lullHeld - 1, in: beatFast) }
}
