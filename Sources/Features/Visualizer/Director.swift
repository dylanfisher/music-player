import Analysis
import Foundation

/// Keeps the picture from staying put (ADR 0246, ADR 0247). Each frame it reads the features,
/// the occupancy and the step, and gives the values the renderer should use, moved around the
/// panel's, and the events to start. Values in, values out: no AppKit or Metal, no clock of its
/// own, and its only randomness comes from a seeded hash, so the same inputs give the same run.
///
/// Under it, a `BeatClock` counts beats, bars of 4, phrases and sections of 64; `SongCues`
/// finds breakdowns, drops, surges and sound after silence; `Intensity` says how intense this
/// part of the song is, slowly and fast; `TrackCharacter` says how calm the whole track is. On it: a
/// burst only for a drop or an entrance into intense music, at most once in 32 beats, which
/// leaves the picture in another mood; every phrase's downbeat fires something else, never
/// what the last one did; a section's downbeat changes the mood; a bar's downbeat gets a small
/// accent; the intensity moves the spread, the speed, the camera, the streaks, the shocks and
/// the light, and the values wander on a clock whose own rate wanders; a calm track moves
/// slower; and a flock clumped for four seconds is loosened. With nothing tapped, or silence
/// for a couple of seconds, it is idle: the tempo lock is released, the drift goes on, and only
/// gentle phrase events fire, half as often. What it does goes in `log`.
struct Director {
    /// What a phrase's downbeat can do.
    enum PhraseEvent: String, CaseIterable {
        case comet
        case hueJump = "hue jump"
        case spinFlip = "spin flip"
        case flowFlip = "flow flip"
        case spread
    }

    /// What a burst was for.
    enum BurstReason: String {
        case drop, entrance
    }

    enum Event: Equatable, CustomStringConvertible {
        case phrase(PhraseEvent)
        case cue(SongCues.Cue)
        case entrance
        case burst(BurstReason)
        case unclump(PhraseEvent)
        case mood(Mood)
        case bar

        var description: String {
            switch self {
            case .phrase(let event): "phrase: \(event.rawValue)"
            case .cue(let cue): cue.rawValue
            case .entrance: "entrance"
            case .burst(let reason): "burst: \(reason.rawValue)"
            case .unclump(let event): "unclump: \(event.rawValue)"
            case .mood(let mood): "mood: \(mood.rawValue)"
            case .bar: "bar"
            }
        }
    }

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
    /// The drive between which the flock goes from a full field to none, so a quiet track's
    /// loudest part, which reads about 0.3, is still a wide field.
    static let fullField: ClosedRange<Float> = 0.3...0.6
    /// How far a mood is blended toward the ribbons at full intensity.
    static let loudMoodShare: Float = 0.8
    /// How much of the intensity's stops of light a quiet part dims by.
    static let quietLightShare: Float = 1.0 / 3
    /// A mood's ease after a comeback runs in this many beats, no faster, so no value moves
    /// more than 3 of its spans a second.
    static let comebackMoodBeats: Float = 2
    /// A section's downbeat this soon after a burst's change of mood, in beats, keeps it.
    static let moodHoldBeats = sectionBeats / 2
    /// The intensity under which a part is quiet and over which it is loud, for the log and
    /// the bar shocks, and how far back it must come to leave.
    static let quietIntensity: Float = 0.3
    static let loudIntensity: Float = 0.7
    static let zoneMargin: Float = 0.05
    /// How far a trait of the character moves before the log says so again.
    static let characterLogged: Float = 0.15
    /// The calm the log calls calm, and how far back it must come to leave.
    static let calmLogged: Float = 0.6
    /// The wanderers' rates on the drift clock, in radians a second at rate 1, so each
    /// value turns over in about 13 to 40 seconds.
    static let slowestWander: Float = 0.15
    static let fastestWander: Float = 0.5
    /// Seconds for one turn of the hue around the wheel at drift rate 1.
    static let hueTurnSeconds: Float = 150
    /// How long the drift's rate takes to follow the music.
    static let rateSeconds: Float = 2
    /// The wanderers: one for each value moved, and the last for the drift's rate.
    static let wanderers = 16
    static let moods = Mood.allCases
    static let phraseEvents = PhraseEvent.allCases

    private(set) var clock = BeatClock()
    private(set) var cues = SongCues()
    private(set) var intensity = Intensity()
    private(set) var character = TrackCharacter()
    private(set) var log: DirectorLog
    private(set) var mood = Mood.ribbons
    /// The mood before this one, which the next change avoids too, so three changes go
    /// through all four.
    private var lastMood = Mood.ribbons
    private(set) var lastEvent: Event?
    /// The phrase length the last step used, for the readouts.
    private(set) var phraseBeats = PhraseLength.beats16.beats
    /// What the dynamics read, the swell or after a comeback the fast intensity.
    private(set) var drive: Float = 0.5
    private var fromShape = MoodShape.of(.ribbons)
    /// How far the change to `mood` has eased, 0 to 1, and over how many seconds.
    private var moodProgress: Float = 1
    private var moodSeconds: Float = 2
    /// The beat of the last change of mood.
    private var moodBeat = Int.min / 2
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
    private var quietFor: Float = 0
    private var idlePhrases = 0
    private(set) var isIdle = true
    private var lastOnsets = SIMD3<Float>.zero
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
        self.log = log
        for index in 0..<Self.wanderers {
            rates[index] =
                Self.slowestWander + (Self.fastestWander - Self.slowestWander) * random.next()
            rates2[index] = rates[index] * (1.7 + random.next())
            phases[index] = 2 * .pi * random.next()
            phases2[index] = 2 * .pi * random.next()
        }
    }

    /// A new track: the intensity's range, the cues and the calm start measuring over; what
    /// is shown eases from where it was.
    mutating func startTrack(_ track: VisualizedTrack?) {
        intensity.startTrack()
        cues = SongCues()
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

    /// Writes `text` to the log at the time and beat now.
    mutating func note(_ text: String) {
        log.add(text, seconds: trackSeconds, beat: clock.beats)
    }

    /// The step for a frame of `dt` seconds with `features`, the last `occupancy` counted, and
    /// the panel's values `base`.
    mutating func step(
        features: LiveFeatures, occupancy: Float?, dt: Float, base: TuningValues
    ) -> Direction {
        var direction = Direction(base: base)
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
        var low: Float = 0
        for band in Orbs.lowBands { low += features.bands[band] }
        low /= Float(Orbs.lowBands.count)
        phraseBeats = base.choice(.phraseLength, as: PhraseLength.self).beats
        if dt > 0 {
            quietFor = !tapped || features.level < SongCues.silentLevel ? quietFor + dt : 0
        }
        isIdle = !tapped || quietFor >= Self.idleSeconds
        var began = clock.advance(lowOnset: onsets[0], isTapped: tapped && !isIdle, dt: dt)
        let beat = clock.beatSeconds
        let cue = cues.advance(
            low: low, level: features.level, lowOnset: lowRose, isTapped: tapped,
            beatSeconds: beat, dt: dt)
        intensity.advance(
            level: features.level, low: low, onsets: rises, isTapped: tapped, beatSeconds: beat,
            dt: dt)
        character.advance(
            TrackCharacter.Heard(
                onsetRate: intensity.onsetRate, isLocked: clock.isLocked, bpm: clock.bpm,
                level: tapped ? features.level : 0, low: tapped ? low : 0,
                span: intensity.span, drops: drops),
            fast: intensity.fast, slowing: base.float(.calmSlowing), beatSeconds: beat,
            isIdle: isIdle, dt: dt)
        if dt > 0 {
            seconds += dt
            trackSeconds += dt
            sinceBurst += dt
            sinceDrop += dt
            loosenFor = max(loosenFor - dt, 0)
            accent *= exp(-dt / (0.25 * beat))
            comeback *= exp(-dt / (Self.comebackBeats * beat))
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
        let intense = !isIdle && fast >= base.float(.cometIntensity)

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
        func burst(_ reason: BurstReason) {
            direction.burst = base.float(.directorBurst)
            sinceBurst = 0
            event = .burst(reason)
            note(String(format: "burst: %@, fast intensity %.2f", reason.rawValue, fast))
            // The picture after a burst is another one: a new mood over the scatter, a jump
            // of hue, and it stands for the next section's change. A section's downbeat that
            // just changed the mood has done it.
            if clock.beats - moodBeat >= Self.barBeats {
                changeMood(over: base.float(.burstSeconds), why: "after the burst")
            } else {
                moodSeconds = max(moodSeconds, base.float(.burstSeconds))
            }
            hueJump.target += base.float(.directorShift) * (0.25 + 0.2 * random.next())
        }
        func mayBurst() -> Bool { !isIdle && sinceBurst >= Float(Self.burstBeats) * beat }

        // A rise of the music within about two beats: the beat coming back, a track starting
        // loud. The dynamics follow it at once; it bursts when what comes is intense.
        // Not in the director's or the track's first seconds: switched on mid-song, the rise
        // from nothing to the music playing isn't one, nor is a change of track.
        if !isIdle, seconds >= Self.easeInSeconds, trackSeconds >= Self.easeInSeconds,
            intensity.rise > base.float(.entranceRise),
            comeback < 0.5
        {
            comeback = 1
            event = .entrance
            note(String(format: "entrance, fast intensity %.2f", fast))
            if mayBurst() && fast >= burstAt { burst(.entrance) }
        }

        if let cue { note(cue.rawValue) }
        switch cue {
        case .drop:
            event = event ?? .cue(.drop)
            drops += 1
            comeback = 1
            if sinceDrop >= Self.dropBeats * beat {
                sinceDrop = 0
                // A drop starts a phrase in nearly all dance music, so the count moves to make
                // it one.
                if clock.align(to: phraseBeats) { began = true }
            }
            let steady = kickRate * beat >= Self.steadyKick
            if mayBurst() && peak >= burstAt && steady && character.calm < Self.calmLogged {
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
        if let occupancy, occupancy < base.float(.clumpOccupancy), dt > 0 {
            clumpedFor += dt
        } else if dt > 0 {
            clumpedFor = 0
        }

        if began {
            let count = clock.beats
            if count % Self.sectionBeats == 0 && count - moodBeat >= Self.moodHoldBeats {
                changeMood(over: Float(Self.barBeats) * beat, why: "section")
                event = event ?? .mood(mood)
            }
            if count % phraseBeats == 0 {
                idlePhrases += 1
                // Idle, every other phrase does nothing.
                if !isIdle || idlePhrases % 2 == 1 {
                    if !isIdle && sinceBurst < Self.mergeBeats * beat {
                        // The drop's burst, on this downbeat or just before it, is its event.
                        event = event ?? .cue(.drop)
                    } else {
                        let choices =
                            isIdle
                            ? Self.idleEvents : intense ? Self.phraseEvents : Self.gentleEvents
                        let kind = pick(from: choices, avoiding: lastPhrase)
                        fire(kind, why: "phrase")
                        lastPhrase = kind
                        if event == nil || event == .mood(mood) { event = .phrase(kind) }
                    }
                }
            } else if count % Self.barBeats == 0 && !isIdle && drive >= Self.quietIntensity {
                direction.shock = base.float(.barAccent)
                accent = 1
                event = event ?? .bar
            }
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
        // Coming back from a quiet part, a mood's ease runs in two beats.
        let moodTime =
            comeback > 0.5 ? min(moodSeconds, Self.comebackMoodBeats * beat) : moodSeconds
        moodProgress = min(moodProgress + dt / max(moodTime, 1e-3), 1)

        let fade = min(seconds / Self.easeInSeconds, 1)
        let depth = base.float(.driftDepth) * fade
        func w(_ index: Int) -> Float {
            (sin(rates[index] * driftSeconds + phases[index]) + 0.5
                * sin(rates2[index] * driftSeconds + phases2[index])) / 1.5
        }
        func octaves(_ index: Int, _ reach: Float) -> Float { exp2(depth * reach * w(index)) }
        // -1 at the quietest, 1 at the most intense, eased in from the start.
        let loud = (2 * drive - 1) * fade
        func dynamic(_ tune: Tune) -> Float { base.float(tune) * loud }
        // A loud part keeps only a fifth of its mood's tightening: the vortex's and the
        // shells' attraction and spin and weak flow packed hard techno into a clump.
        let shaped = shape.mixed(with: .of(.ribbons), Self.loudMoodShare * max(loud, 0))
        // Quiet fills the picture: the field is fully spread up to `Self.fullField`'s low end,
        // eases to none at its top, and a loud part's tightening goes on from there.
        spreadPush.target =
            ((1 - TrackCharacter.smooth(drive, Self.fullField)) - max(loud, 0)) * fade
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
                + depth * 0.2 * w(0) + base.float(.dynamicSpread) * spreadPush.value)
        direction.topSpeed = clamped(
            .topSpeed,
            base.float(.topSpeed) * shaped.pace * octaves(1, 0.5) * exp2(dynamic(.dynamicSpeed))
                * pace)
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
        direction.flowScale = clamped(.flowScale, base.float(.flowScale) * octaves(6, 0.6))
        direction.streakFrames = clamped(
            .streakFrames,
            base.float(.streakFrames) * octaves(7, 0.7) * exp2(dynamic(.dynamicStreak)))
        direction.cameraDistance = clamped(
            .cameraDistance,
            base.float(.cameraDistance) + shaped.distance + depth * (0.5 + 0.5 * w(8))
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
        let lightStops = dynamic(.intensityLight) * (loud < 0 ? Self.quietLightShare : 1)
        direction.light = exp2(lightStops) * (1 + 0.6 * base.float(.barAccent) * accent)
        // A quiet part's shocks are weak, and its kick barely shows.
        direction.shockScale = 1 - base.float(.dynamicShocks) * (1 - drive)
        direction.shock *= direction.shockScale
        direction.kick = drive * drive.squareRoot()
        direction.spin = spin.value
        direction.flow = flow.value
        return direction
    }

    /// Changes the mood, never to this one or the last, eased over `seconds`.
    private mutating func changeMood(over seconds: Float, why: String) {
        fromShape = shape
        let next = pick(from: Self.moods, avoiding: mood, lastMood)
        lastMood = mood
        mood = next
        moodProgress = 0
        moodSeconds = seconds
        moodBeat = clock.beats
        note("mood: \(mood.rawValue), \(why)")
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
            wasCalm ? character.calm > Self.calmLogged - 0.1 : character.calm > Self.calmLogged
        if isCalm != wasCalm {
            wasCalm = isCalm
            note(String(format: isCalm ? "calm %.2f, slowing" : "calm over, %.2f", character.calm))
        }
    }

    /// The tempo, the beat, bar and phrase; the mood, the intensities and the calm; and the
    /// last event, as three lines for the panel's readouts, so the longest event keeps the
    /// panel at the width its other lines set.
    var readout: [String] {
        let beats = clock.beats
        return [
            String(
                format: "%.1f BPM%@  beat %d bar %d phrase %d", clock.bpm,
                clock.isLocked ? " locked" : "", beats % Self.barBeats + 1,
                beats / Self.barBeats + 1, beats / phraseBeats + 1),
            String(
                format: "%@  intensity %.2f fast %.2f  calm %.2f", mood.rawValue, intensity.value,
                intensity.fast, character.calm),
            "last " + (lastEvent?.description ?? "–"),
        ]
    }

    /// The mood's shape now, partway through a change.
    private var shape: MoodShape {
        let x = moodProgress
        return fromShape.mixed(with: .of(mood), x * x * (3 - 2 * x))
    }

    /// A seeded pick from `choices`, never `avoiding` or `alsoAvoiding`.
    private mutating func pick<Choice: Equatable>(
        from choices: [Choice], avoiding: Choice?, _ alsoAvoiding: Choice? = nil
    ) -> Choice {
        let allowed = choices.indices.reduce(0) { count, index in
            choices[index] == avoiding || choices[index] == alsoAvoiding ? count : count + 1
        }
        var left = min(Int(random.next() * Float(allowed)), allowed - 1)
        for choice in choices where choice != avoiding && choice != alsoAvoiding {
            if left == 0 { return choice }
            left -= 1
        }
        preconditionFailure("nothing left to pick from \(choices.count) choices")
    }

    /// A value that follows its target by a share each step.
    private struct Eased {
        var value: Float
        var target: Float

        init(_ value: Float) {
            self.value = value
            target = value
        }

        mutating func step(_ share: Float) { value += (target - value) * share }
    }
}
