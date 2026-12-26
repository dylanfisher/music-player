import Analysis
import Foundation
import simd

/// Spoken word (ADR 0598). The owner, on a talk: "right now it is doing big drastic drops
/// constantly, when really it should be a simpler, more cohesive, almost storytelling like figure or
/// shape". How far the sound is speech alone, 0 to 1, comes from the map's stored labels
/// (`course(of:)`), so a spoken passage in a song counts there, and a talk over music is in between.
/// As it rises, what music has and talk doesn't falls away by as much: drops, bursts and the rest of
/// the events, the drums heard in the consonants, and what lives outside the body (`left`). And the
/// flock draws into one body (`SpokenBodyShaders`), taller than wide, that stirs while words come,
/// leans as a phrase goes on, stands up and tightens in a pause, and takes another posture over
/// minutes. With no map, or one with no labels, nothing says it is speech, and there is none. Under
/// Spoken Word; at 0 nothing changes. Values in, values out.
package struct SpokenWord: Equatable, Sendable {
    /// What the renderer takes, in the flock's radii.
    package struct Frame: Equatable, Sendable, CustomStringConvertible {
        /// How far the flock is the one body, 0 for not at all.
        package var amount: Float = 0
        /// Half its height, and its radius halfway up.
        package var height: Float = 0
        package var radius: Float = 0
        /// How far its top leans, across the world's ground, and how far its middle bows the other
        /// way.
        package var lean = SIMD2<Float>.zero
        package var bow: Float = 0
        /// How strongly the words move its surface, 0 to 1, and how far that has run up it, in
        /// radians, which stands still in a pause.
        package var stir: Float = 0
        package var run: Float = 0

        package init() {}

        package var description: String {
            amount == 0
                ? "no talk"
                : "talk \(amount) height \(height) radius \(radius) lean \(lean) stir \(stir)"
        }
    }

    /// The seconds either side a second's share is read over: a label's own window is 3 s and
    /// falls in a pause between sentences.
    static let window = 4
    /// How far speech stands over singing, rapping and humming, from which it counts and at which it counts
    /// whole: on two talks it stood at 0.8, and on no music track over 0.2.
    static let speaks: ClosedRange<Float> = 0.35...0.65
    /// What music with it takes away at most, and the score from which it does; and the strength of
    /// drums or a bass, which take all.
    static let musicCut: Float = 0.6
    static let music: ClosedRange<Float> = 0.3...0.8
    static let beat: ClosedRange<Float> = 0.05...0.35
    /// The seconds it eases over.
    static let seconds: Float = 3
    /// The traits of speech, which the track's give way to: calm and slow, under the calm whose
    /// haze fills the frame.
    static let traits = TrackCharacter.Traits(hardness: 0, pace: 0.1, drops: 0, calm: 0.58)
    /// The seconds a look holds in speech alone, and the size under which a planned event is none.
    static let holdSeconds: Float = 80
    static let leastEvent: Float = 0.2

    /// Where between its quietest and its loudest lately the voice's level counts as words, the
    /// least there is between the two, since the level is a loudness and a room's noise in a pause
    /// stands at a third of a voice; the seconds that level is eased over, and both close over.
    static let speaking: ClosedRange<Float> = 0.25...0.6
    static let leastRange: Float = 0.15
    static let levelSeconds: Float = 0.08
    static let loudestSeconds: Float = 12
    /// The seconds the words' stir rises and falls over, a phrase gathers and lets go over, and a
    /// pause tightens the body and lets it out over.
    static let stirSeconds = (up: Float(0.12), down: Float(0.45))
    static let phraseSeconds = (up: Float(1.8), down: Float(0.7))
    static let pauseSeconds = (up: Float(0.5), down: Float(0.35))
    /// How fast the words run up the body, in radians a second.
    static let runs: Float = 2.4
    /// How far a phrase stretches it, and a pause tightens it, as shares of its size.
    static let stretch: Float = 0.24
    static let tighten: Float = 0.2
    /// The pause at which a posture may be drawn again, the fewest seconds and the seconds about it
    /// lasts, and those the body takes to it.
    static let breakSeconds: Float = 0.7
    static let leastPosture: Float = 25
    static let postureSeconds: Float = 60
    static let settleSeconds: Float = 9
    /// The seconds the lean takes to a new phrase's.
    static let leanSeconds: Float = 1.2
    /// What a posture and a phrase draw.
    static let heights: ClosedRange<Float> = 0.58...0.84
    static let girths: ClosedRange<Float> = 0.36...0.54
    static let bows: ClosedRange<Float> = -0.3...0.3
    static let leans: ClosedRange<Float> = 0.25...0.6
    private static let salt: UInt32 = 0x0598_7A1C

    /// How far each second of `map` is speech alone.
    static func course(of map: SongMap) -> [Float] {
        guard let sounds = map.sounds else { return [] }
        let layers = map.layers
        let scores = (0..<sounds.seconds).map { second in
            let at = Double(second) + 0.5
            func score(_ label: String) -> Float { sounds.score(label, at: at) }
            return SIMD3(
                score(SoundLabels.speech) - (SoundLabels.performed.map(score).max() ?? 0),
                score(SoundLabels.music),
                max(layers?.drums?.strength(at: at) ?? 0, layers?.bass?.strength(at: at) ?? 0))
        }
        return scores.indices.map { second in
            let near = scores[max(second - window, 0)...min(second + window, scores.count - 1)]
            let mean = near.reduce(.zero, +) / Float(near.count)
            return TrackCharacter.smooth(mean.x, speaks)
                * (1 - musicCut * TrackCharacter.smooth(mean.y, music))
                * (1 - TrackCharacter.smooth(mean.z, beat))
        }
    }

    private(set) var frame = Frame()
    /// How far the sound is speech alone now, eased, times the lever.
    private(set) var share: Float = 0
    /// The lever, as the last step read it.
    private(set) var lever: Float = 0
    /// What it leaves to everything that answers music.
    var left: Float { 1 - share }

    private var level: Float = 0
    private var loudest: Float = 0
    private var quietest: Float = 0
    /// The words' stir, how far into a phrase it is and how far into a pause, each 0 to 1.
    private var stir: Float = 0
    private(set) var phrase: Float = 0
    private(set) var pause: Float = 0
    private var silent: Float = 0
    private var posture = Frame()
    private var sincePosture: Float = .infinity
    private var way = SIMD2<Float>.zero
    private var draws: UInt32 = 0
    private var seed: UInt32?

    private mutating func random(_ seed: UInt32) -> SeededRandom {
        draws &+= 1
        return SeededRandom(seed: seed ^ Self.salt ^ (draws &* 0x9E37_79B9))
    }

    /// Steps `dt` toward how far it is speech alone, `alone`, under Spoken Word `lever`, with the
    /// sound heard at `heard`.
    mutating func step(alone: Float, lever: Float, heard: Float, seed: UInt32, dt: Float) {
        self.lever = lever
        let target = lever * alone
        guard target > 0 || share > 0 else {
            if frame != Frame() { frame = Frame() }
            return
        }
        share += (target - share) * SongCues.share(dt, Self.seconds)
        if target == 0, share < 1e-3 {
            (self, self.lever) = (SpokenWord(), lever)
            return
        }
        func ease(_ value: inout Float, _ goal: Float, _ over: (up: Float, down: Float)) {
            value += (goal - value) * SongCues.share(dt, goal > value ? over.up : over.down)
        }
        level += (heard - level) * SongCues.share(dt, Self.levelSeconds)
        loudest = max(level, loudest * exp(-dt / Self.loudestSeconds))
        quietest = min(
            level, quietest + (loudest - quietest) * SongCues.share(dt, Self.loudestSeconds))
        let said = TrackCharacter.smooth(
            (level - quietest) / max(loudest - quietest, Self.leastRange), Self.speaking)
        let was = silent
        silent = said < 0.2 ? silent + dt : 0
        if seed != self.seed || was >= Self.breakSeconds && silent == 0 { begin(seed) }
        sincePosture += dt
        ease(&stir, said, Self.stirSeconds)
        ease(&phrase, said, Self.phraseSeconds)
        ease(&pause, silent > 0.15 ? 1 : 0, Self.pauseSeconds)
        frame.amount = share
        frame.stir = stir
        frame.run = (frame.run + Self.runs * stir * dt).truncatingRemainder(dividingBy: 200 * .pi)
        let size = (1 + Self.stretch * phrase) * (1 - Self.tighten * pause)
        let settle = SongCues.share(dt, Self.settleSeconds)
        posture.height += (goal.height - posture.height) * settle
        posture.radius += (goal.radius - posture.radius) * settle
        posture.bow += (goal.bow - posture.bow) * settle
        frame.height = posture.height * size
        frame.radius =
            posture.radius * (1 - 0.5 * Self.stretch * phrase) * (1 - Self.tighten * pause)
        frame.bow = posture.bow
        frame.lean += (way * phrase - frame.lean) * SongCues.share(dt, Self.leanSeconds)
    }

    /// The posture it is on the way to.
    private var goal = Frame()

    /// A phrase begins after a pause: it leans its own way, and may bring another posture.
    private mutating func begin(_ seed: UInt32) {
        var random = random(seed)
        func drawn(_ range: ClosedRange<Float>) -> Float {
            range.lowerBound + (range.upperBound - range.lowerBound) * random.next()
        }
        let angle = 2 * .pi * random.next()
        way = drawn(Self.leans) * SIMD2(cos(angle), sin(angle))
        let isNew = seed != self.seed
        self.seed = seed
        guard
            isNew
                || sincePosture >= Self.leastPosture
                    && random.next() > exp(-sincePosture / Self.postureSeconds)
        else { return }
        sincePosture = 0
        goal.height = drawn(Self.heights)
        goal.radius = drawn(Self.girths)
        goal.bow = drawn(Self.bows)
        if isNew { posture = goal }
    }

    /// `traits` as far as they are music's.
    func spoken(_ traits: TrackCharacter.Traits, by share: Float? = nil) -> TrackCharacter.Traits {
        let share = share ?? self.share
        return share > 0 ? traits.mixed(with: Self.traits, share) : traits
    }

    /// What answers music, and falls away as it is speech. Every one is none at 0.
    static let answersMusic: [Tune] = [
        .directorBurst, .directorComet, .macroEvents, .fieldTakeovers, .chainDetonation, .slam,
        .collision, .snap, .flyby, .cannon, .hardForms, .breakIntensity, .entranceAnswer,
        .turnAnswer, .snareBarrage, .crashAnswer, .momentAnswer, .echoAnswer, .acidRise, .loudLead,
        .dropRunUp, .arrivalSwell, .buildRise, .buildRelease, .bassReturn, .kickWave, .snareTwist,
        .hatSparkle, .onsetKick, .shockKick, .minorShocks, .excitationWaves, .beatPulse, .thump,
        .strobe, .cellExplode, .cellEscape, .chainLightning, .escapeStrands, .largerWorld,
        .wideCanvas, .swimmerShowings, .tracerShowings, .cellSplit, .ikebana, .pianoNotes,
        .riftPunch, .bassNotes, .leadLine, .lineStrands, .pulseAnswer, .swellAnswer, .swellStir,
        .wobbleRock, .rhythmAnswer, .partShare, .cameraCuts, .litShare, .barAccent,
    ]
    /// How far the level moves the picture, which keeps a part in speech.
    static let dynamic: [Tune] = [
        .dynamicSpread, .dynamicSpeed, .dynamicDistance, .dynamicStreak, .intensityLight,
        .intensityWhite,
    ]
    static let dynamicCut: Float = 0.75
    /// The forces that would pull the one body into several, a form's on its shape and the orbs',
    /// and how far they give way.
    static let parting: [Tune] = [.formationPull, .orbAttraction]
    static let partingCut: Float = 0.5
    /// How far the camera stands back for the whole of the body (`CameraFloor.fill`).
    static let wider: Float = 0.6
    /// How much more the level must rise for an entrance.
    static let steadier: Float = 0.6

    /// The levers `base` as far as they answer music.
    func leant(_ base: TuningValues) -> TuningValues {
        guard share > 0 else { return base }
        var leant = base
        let left = Double(left)
        for tune in Self.answersMusic { leant[tune] = base[tune] * left }
        for tune in Self.dynamic {
            leant[tune] = base[tune] * (1 - Double(Self.dynamicCut * share))
        }
        for tune in Self.parting {
            leant[tune] = base[tune] * (1 - Double(Self.partingCut * share))
        }
        leant[.entranceRise] = base[.entranceRise] + Double(Self.steadier * share)
        return leant
    }

    /// The level `heard`, its pauses filled in as far as it is speech, so the word after one is no
    /// surge.
    func evened(_ heard: Float) -> Float { heard + (max(loudest, heard) - heard) * share }

    /// Whether it is speech more than music, whose clock has no phrases to answer.
    var leads: Bool { share > 0.5 }

    /// Whether the look on screen, `since` seconds old, is still to be told on.
    func holdsLook(_ since: Float) -> Bool { since < Self.holdSeconds * share }
}

extension SongPlan.Step {
    /// This step as far as it is music: the pauses of a talk are no breakdowns and the words after
    /// them no drops, and its sections change the look only as often as `spoken` lets them, on a look
    /// `since` seconds old.
    func told(_ spoken: SpokenWord, _ since: Float) -> Self {
        guard spoken.share > 0 else { return self }
        var told = self
        func heard(_ event: SongPlan.Event?) -> SongPlan.Event? {
            guard var event, event.size * spoken.left >= SpokenWord.leastEvent else { return nil }
            event.size *= spoken.left
            return event
        }
        (told.fired, told.announced, told.fake) = (heard(fired), heard(announced), heard(fake))
        if heard(fired) == nil, fired != nil || announced != nil { told.toDrop = nil }
        told.prepare *= spoken.left
        if spoken.share > 0.5 { (told.bassReturn, told.toDrop) = (nil, nil) }
        if spoken.holdsLook(since) { (told.entered, told.sectionLook) = (nil, nil) }
        return told
    }
}

extension Director {
    /// The levers `base` the frame is directed by at the map's position `reported`, nil with none:
    /// leant by the track's whole (`ArcAnswer`) and by how far it is speech (`SpokenWord`), stepped
    /// here on the sound as heard, `live`. Out of line, so `step`'s frame stays small.
    @inline(never) mutating func leaned(
        _ base: TuningValues, _ live: LiveFeatures, at reported: Double?, dt: Float
    ) -> TuningValues {
        let leant = arcAnswer.step(base, plan: plan, at: reported, dt: dt)
        var alone: Float = 0
        if let reported, base.isOn(.planFromMap), let course = plan?.spoken, !course.isEmpty {
            let second = Int(max(reported - Double(base.float(.mapLead)), 0))
            alone = course[min(second, course.count - 1)]
        }
        spoken.step(
            alone: alone, lever: base.float(.spokenWord), heard: live.isTapped ? live.level : 0,
            seed: trackSeed, dt: dt)
        return spoken.leant(leant)
    }

    /// Takes from `direction` what music gave it and gives it the body speech tells with: last of
    /// the answers. Out of line, so `step`'s frame stays small.
    @inline(never) func speak(_ direction: inout Direction, onset: Float) {
        guard spoken.share > 0 else { return }
        let left = spoken.left
        direction.kick *= left
        direction.kickWave *= left
        direction.snareTwist *= left
        direction.shock *= left
        direction.shockScale *= left
        direction.lowOnset = (direction.lowOnset ?? onset) * left
        direction.voice.w *= left
        direction.body.apart *= left
        // Framed whole: no nearer than the body asks, and a little wider.
        direction.body.nearer *= left
        direction.body.hardness *= left
        direction.body.aim *= left
        // The figure is what is looked at (`FigureView`), or the two would add up.
        direction.camera.subject.share *= left
        direction.body.wider = max(direction.body.wider, SpokenWord.wider * spoken.share)
        direction.spoken = spoken.frame
    }
}
