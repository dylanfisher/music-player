import Analysis
import Foundation

/// Keeps the picture from staying put (ADR 0246). Each frame it reads the features, the
/// occupancy and the step, and gives the values the renderer should use, moved around the
/// panel's, and the events to start. Values in, values out: no AppKit or Metal, no clock of its
/// own, and its only randomness comes from a seeded hash, so the same inputs give the same run.
///
/// Under it, a `BeatClock` counts beats, bars of 4, phrases and sections of 64; `SongCues`
/// finds breakdowns, drops, surges and sound after silence; `Intensity` says how intense this
/// part of the song is. On it: every phrase's downbeat fires something, never what the last
/// one did; a section's downbeat changes the mood, eased over a bar; a bar's downbeat gets a
/// small accent; between them the values wander on a clock whose own rate wanders, faster
/// when the music is intense and slow in a breakdown; intensity raises the light and the
/// white; and a flock clumped for four seconds is broken up on the next beat. With nothing
/// tapped, or silence for a couple of seconds, it is calm: the tempo lock is released, the
/// drift goes on, and only gentle phrase events fire, half as often.
struct Director {
    enum Mood: String, CaseIterable {
        case ribbons, field, vortex, shells
    }

    /// What a phrase's downbeat can do.
    enum PhraseEvent: String, CaseIterable {
        case comet, burst
        case hueJump = "hue jump"
        case spinFlip = "spin flip"
        case flowFlip = "flow flip"
        case spread
    }

    enum Event: Equatable, CustomStringConvertible {
        case phrase(PhraseEvent)
        case cue(SongCues.Cue)
        case unclump(PhraseEvent)
        case mood(Mood)
        case bar

        var description: String {
            switch self {
            case .phrase(let event): "phrase: \(event.rawValue)"
            case .cue(let cue): cue.rawValue
            case .unclump(let event): "unclump: \(event.rawValue)"
            case .mood(let mood): "mood: \(mood.rawValue)"
            case .bar: "bar"
            }
        }
    }

    /// How a mood moves the values: the spread it adds, and what the pace, the orbs'
    /// attraction and spin and the flow are multiplied by, and the camera distance it adds;
    /// a field brings the camera in, so the field fills the picture.
    struct MoodShape: Equatable {
        var spread: Float
        var pace: Float
        var attraction: Float
        var spin: Float
        var flow: Float
        var distance: Float

        static func of(_ mood: Mood) -> MoodShape {
            switch mood {
            case .ribbons:
                MoodShape(spread: 0, pace: 1, attraction: 1, spin: 1, flow: 1, distance: 0)
            case .field:
                MoodShape(spread: 1, pace: 0.7, attraction: 1, spin: 1, flow: 1, distance: -0.6)
            case .vortex:
                MoodShape(spread: 0, pace: 1.3, attraction: 1.6, spin: 2.2, flow: 0.4, distance: 0)
            case .shells:
                MoodShape(
                    spread: 0.1, pace: 0.9, attraction: 2.5, spin: 0.3, flow: 0.5, distance: 0.3)
            }
        }

        func mixed(with other: MoodShape, _ share: Float) -> MoodShape {
            func mix(_ a: Float, _ b: Float) -> Float { a + (b - a) * share }
            return MoodShape(
                spread: mix(spread, other.spread), pace: mix(pace, other.pace),
                attraction: mix(attraction, other.attraction), spin: mix(spin, other.spin),
                flow: mix(flow, other.flow), distance: mix(distance, other.distance))
        }
    }

    static let barBeats = 4
    static let sectionBeats = 64
    /// A drop's burst and the move of the count happen at most once in this many beats; a
    /// drop sooner is a shock this share of a burst's size.
    static let dropBeats: Float = 16
    static let smallDrop: Float = 0.3
    /// How long the flock must stay under the clump threshold before an event breaks it up.
    static let clumpSeconds: Float = 4
    /// Silence this long, in seconds, is as calm as nothing tapped.
    static let calmSeconds: Float = 2
    /// What a calm phrase's downbeat can do: nothing that bursts or crosses the flock.
    static let calmEvents: [PhraseEvent] = [.hueJump, .flowFlip, .spread]
    /// The drift's depth and the intensity's whitening come in over this many seconds from the
    /// director's start, so switching it on moves nothing in one frame.
    static let easeInSeconds: Float = 2
    /// A phrase's downbeat this soon after a drop's burst, in beats, takes that burst as its
    /// event.
    static let mergeBeats: Float = 0.5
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
    private(set) var mood = Mood.ribbons
    /// The mood before this one, which the next change avoids too, so three changes go
    /// through all four.
    private var lastMood = Mood.ribbons
    private(set) var lastEvent: Event?
    /// The phrase length the last step used, for the readouts.
    private(set) var phraseBeats = PhraseLength.beats16.beats
    private var fromShape = MoodShape.of(.ribbons)
    /// How far the change to `mood` has eased, 0 to 1.
    private var moodProgress: Float = 1
    private var lastPhrase: PhraseEvent?
    private var unclumpsWithComet = false
    private var driftSeconds: Float = 0
    private var driftRate: Float = 1
    private var seconds: Float = 0
    private var hueTurns: Float = 0
    /// Each eased toward its target: the hue jumps added up, the spin's and flow's signs, and
    /// the spread a phrase added.
    private var hueJump = Eased(0)
    private var spin = Eased(1)
    private var flow = Eased(1)
    private var spreadShift = Eased(0)
    private var accent: Float = 0
    private var clumpedFor: Float = 0
    private var sinceBurst: Float = .infinity
    private var sinceDrop: Float = .infinity
    private var quietFor: Float = 0
    private var calmPhrases = 0
    private(set) var isCalm = true
    private var lastOnsets = SIMD3<Float>.zero
    private var wasTapped = false
    private var drawn: UInt32 = 0
    private let seed: UInt32
    /// Each wanderer's two rates and phases.
    private var rates = SIMD16<Float>.zero
    private var rates2 = SIMD16<Float>.zero
    private var phases = SIMD16<Float>.zero
    private var phases2 = SIMD16<Float>.zero

    init(seed: UInt32 = 1) {
        self.seed = seed
        for index in 0..<Self.wanderers {
            rates[index] =
                Self.slowestWander + (Self.fastestWander - Self.slowestWander) * random01()
            rates2[index] = rates[index] * (1.7 + random01())
            phases[index] = 2 * .pi * random01()
            phases2[index] = 2 * .pi * random01()
        }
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
        for band in Orbs.bands[0] { low += features.bands[band] }
        low /= Float(Orbs.bands[0].count)
        phraseBeats = base.choice(.phraseLength, as: PhraseLength.self).beats
        if dt > 0 {
            quietFor = !tapped || features.level < SongCues.silentLevel ? quietFor + dt : 0
        }
        isCalm = !tapped || quietFor >= Self.calmSeconds
        var began = clock.advance(lowOnset: onsets[0], isTapped: tapped && !isCalm, dt: dt)
        let cue = cues.advance(
            low: low, level: features.level, lowOnset: lowRose, isTapped: tapped,
            beatSeconds: clock.beatSeconds, dt: dt)
        intensity.advance(level: features.level, low: low, onsets: rises, isTapped: tapped, dt: dt)
        let beat = clock.beatSeconds
        if dt > 0 {
            seconds += dt
            sinceBurst += dt
            sinceDrop += dt
            accent *= exp(-dt / (0.25 * beat))
        }

        var event: Event?
        func fire(_ kind: PhraseEvent) {
            switch kind {
            case .burst:
                direction.burst = base.float(.directorBurst)
                sinceBurst = 0
            case .comet: direction.comet = base.float(.directorComet)
            case .hueJump: hueJump.target += base.float(.directorShift) * (0.25 + 0.2 * random01())
            case .spinFlip: spin.target = -spin.target
            case .flowFlip: flow.target = -flow.target
            case .spread:
                spreadShift.target =
                    spreadShift.target > 0
                    ? 0 : base.float(.directorShift) * (0.55 + 0.3 * random01())
            }
        }

        switch cue {
        case .drop:
            event = .cue(.drop)
            if sinceDrop >= Self.dropBeats * beat {
                sinceDrop = 0
                fire(.burst)
                // A drop starts a phrase in nearly all dance music, so the count moves to make
                // it one.
                if clock.align(to: phraseBeats) { began = true }
            } else {
                // Kick-light music can fall quiet and return every few beats: only a shock.
                direction.shock = max(direction.shock, base.float(.directorBurst) * Self.smallDrop)
            }
        case .surge:
            fire(.comet)
            event = .cue(.surge)
        case .soundAfterSilence:
            fire(.burst)
            event = .cue(.soundAfterSilence)
        case nil: break
        }

        if let occupancy, occupancy < base.float(.clumpOccupancy), dt > 0 {
            clumpedFor += dt
        } else if dt > 0 {
            clumpedFor = 0
        }

        if began {
            let count = clock.beats
            if count % Self.sectionBeats == 0 {
                fromShape = shape
                let next = pick(from: Self.moods, avoiding: mood, lastMood)
                lastMood = mood
                mood = next
                moodProgress = 0
                event = event ?? .mood(mood)
            }
            if count % phraseBeats == 0 {
                calmPhrases += 1
                // Calm, every other phrase does nothing.
                if !isCalm || calmPhrases % 2 == 1 {
                    let kind: PhraseEvent
                    if !isCalm && sinceBurst < Self.mergeBeats * beat {
                        kind = .burst
                    } else {
                        kind = pick(
                            from: isCalm ? Self.calmEvents : Self.phraseEvents,
                            avoiding: lastPhrase)
                        fire(kind)
                    }
                    lastPhrase = kind
                    if event == nil || event == .mood(mood) { event = .phrase(kind) }
                }
            } else if count % Self.barBeats == 0 && !isCalm {
                direction.shock = base.float(.barAccent)
                accent = 1
                event = event ?? .bar
            }
        }
        if clumpedFor >= Self.clumpSeconds, began || isCalm {
            let kind: PhraseEvent = unclumpsWithComet ? .comet : .burst
            unclumpsWithComet.toggle()
            fire(kind)
            clumpedFor = 0
            event = .unclump(kind)
        }
        if let event, event != .bar { lastEvent = event }
        direction.event = event

        // The drift.
        let quiet: Float = cues.isBreakdown ? 0.4 : 1
        let wander = exp2(0.7 * sin(0.07 * seconds + phases[15]))
        let rateTarget =
            base.float(.driftRate) * (0.4 + 1.2 * intensity.value) * quiet * wander
        driftRate += (rateTarget - driftRate) * SongCues.share(dt, Self.rateSeconds)
        driftSeconds += dt * driftRate
        hueTurns += dt * driftRate / Self.hueTurnSeconds
        hueTurns -= hueTurns.rounded(.down)
        let ease = SongCues.share(dt, 0.5 * beat)
        hueJump.step(ease)
        spin.step(ease)
        flow.step(ease)
        spreadShift.step(SongCues.share(dt, beat))
        moodProgress = min(moodProgress + dt / (Float(Self.barBeats) * beat), 1)

        let fade = min(seconds / Self.easeInSeconds, 1)
        let depth = base.float(.driftDepth) * fade
        func w(_ index: Int) -> Float {
            (sin(rates[index] * driftSeconds + phases[index]) + 0.5
                * sin(rates2[index] * driftSeconds + phases2[index])) / 1.5
        }
        func octaves(_ index: Int, _ reach: Float) -> Float { exp2(depth * reach * w(index)) }
        let shaped = shape
        let heat = intensity.value
        // The intensity's whitening comes in with the drift.
        let whitening = heat * fade
        let white = base.float(.intensityWhite)
        func clamped(_ tune: Tune, _ value: Float) -> Float {
            min(max(value, Float(tune.range.lowerBound)), Float(tune.range.upperBound))
        }
        direction.spread = clamped(
            .spread, base.float(.spread) + shaped.spread + spreadShift.value + depth * 0.2 * w(0))
        direction.topSpeed = clamped(
            .topSpeed, base.float(.topSpeed) * shaped.pace * octaves(1, 0.5) * (0.8 + 0.4 * heat))
        direction.pathSpeed = clamped(
            .pathSpeed, base.float(.pathSpeed) * shaped.pace * octaves(2, 0.7))
        direction.orbAttraction = clamped(
            .orbAttraction, base.float(.orbAttraction) * shaped.attraction * octaves(3, 0.8))
        direction.orbSpin = clamped(.orbSpin, base.float(.orbSpin) * shaped.spin * octaves(4, 0.8))
        direction.flowStrength = clamped(
            .flowStrength, base.float(.flowStrength) * shaped.flow * octaves(5, 0.6))
        direction.flowScale = clamped(.flowScale, base.float(.flowScale) * octaves(6, 0.6))
        direction.streakFrames = clamped(
            .streakFrames, base.float(.streakFrames) * octaves(7, 0.7))
        direction.cameraDistance = clamped(
            .cameraDistance,
            base.float(.cameraDistance) + shaped.distance + depth * (0.5 + 0.5 * w(8)))
        direction.fieldOfView = clamped(.fieldOfView, base.float(.fieldOfView) * octaves(9, 0.3))
        direction.orbitSpeed = clamped(.orbitSpeed, base.float(.orbitSpeed) * octaves(10, 1.2))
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
        direction.light =
            exp2(base.float(.intensityLight) * (2 * heat - 1))
            * (1 + 0.6 * base.float(.barAccent) * accent)
        direction.spin = spin.value
        direction.flow = flow.value
        return direction
    }

    /// The tempo, the beat, bar and phrase, then the mood, the intensity and the last event, as
    /// two lines for the panel's readouts: with the longest event on one line the panel would
    /// have to widen.
    var readout: [String] {
        let beats = clock.beats
        return [
            String(
                format: "%.1f BPM%@  beat %d bar %d phrase %d", clock.bpm,
                clock.isLocked ? " locked" : "", beats % Self.barBeats + 1,
                beats / Self.barBeats + 1, beats / phraseBeats + 1),
            String(
                format: "%@  intensity %.2f%@", mood.rawValue, intensity.value,
                lastEvent.map { "  last \($0)" } ?? ""),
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
        var left = min(Int(random01() * Float(allowed)), allowed - 1)
        for choice in choices where choice != avoiding && choice != alsoAvoiding {
            if left == 0 { return choice }
            left -= 1
        }
        preconditionFailure("nothing left to pick from \(choices.count) choices")
    }

    private mutating func random01() -> Float {
        drawn &+= 1
        var x = (drawn &+ seed &* 0x68E3_1DA4) &* 0x9E37_79B9
        x ^= x >> 16
        x &*= 0x7FEB_352D
        x ^= x >> 15
        x &*= 0x846C_A68B
        x ^= x >> 16
        return Float(x) / 4_294_967_296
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
