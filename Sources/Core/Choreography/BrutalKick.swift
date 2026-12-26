import Analysis
import Foundation

/// A kick so heavy, in music with so little else, that it leads it, at any drive (ADR 0601). The
/// owner, on "Don't Laugh" at 1:54: "just punching the particles over and over would get repetitive,
/// though, so we should have a variety of ways to keep reflecting the intensity of the solo drum
/// while it lasts".
///
/// `lead` says how far, by degree: heavy lows on a hard track, struck by a kick heard on nearly
/// every beat, with little beside it but perhaps one line. As it rises the body's own punch grows,
/// and the kicks are answered by what roams outside the body too (`BackgroundAnswers`): it flashes, it
/// bursts outward, its trails stick until the next kick. How likely each is drifts over some bars,
/// each on its own, so they mix, trade places and leave some kicks bare. The body's light is left
/// alone: the owner didn't want its dense parts switched off at once ("Windowlicker", 2:14). Lone
/// Kick scales it; at 0 nothing changes. Values in, values out.
struct BrutalKick {
    /// The mean level of the low bands, and the tracker's kick strength, from which a kick is heavy
    /// and at which it wholly is. Music with loud drums and a bass lies about 0.78, a kick that
    /// fills the lows over 0.85.
    static let lows: ClosedRange<Float> = 0.78...0.9
    static let kicks: ClosedRange<Float> = 0.1...0.18
    static let hards: ClosedRange<Float> = 0.45...0.75
    static let calms: ClosedRange<Float> = 0.2...0.5
    /// How much else is heard, counted by `beside`, from which the kick leads less and at which not
    /// at all: one line, or some hats, leaves it whole.
    static let crowds: ClosedRange<Float> = 0.45...1.05
    /// The beats after its last kick that it still leads for, and falls by e over after.
    static let heldBeats: Float = 1.5
    /// The seconds the lows and the hits are read over, and the lead comes and goes in.
    static let readSeconds: Float = 2
    static let rateSeconds: Float = 4
    static let riseSeconds: Float = 2.5
    static let fallSeconds: Float = 1.2
    /// How much heavier the body's own punch gets.
    static let heavier: Float = 0.3
    /// The least lead that is answered outside the body.
    static let least: Float = 0.05
    private static let salt: UInt32 = 0x0601_B00B

    /// What sounds beside the kick, each 0 to 1 but the snares, a second's strength summed.
    struct Beside {
        var voice: Float = 0
        var hats: Float = 0
        var snares: Float = 0
        var line: Float = 0

        var sum: Float { 1.6 * voice + 0.7 * hats + 0.15 * snares + 0.35 * line }
    }

    private(set) var lead: Float = 0
    private(set) var answers = BackgroundAnswers()
    private var low: Float = 0
    private var strength: Float = 0
    private var kick: Float = 0
    private var snares: Float = 0
    private var sinceKick = Float.infinity
    private var seed: UInt32?

    /// How far a kick of strength `kick` over lows at `low` leads music of `hardness` with
    /// `beside` round it.
    static func leading(low: Float, kick: Float, hardness: Float, calm: Float, beside: Beside)
        -> Float
    {
        TrackCharacter.smooth(low, lows) * TrackCharacter.smooth(kick, kicks)
            * TrackCharacter.smooth(hardness, hards) * (1 - TrackCharacter.smooth(calm, calms))
            * (1 - TrackCharacter.smooth(beside.sum, crowds))
    }

    /// Hears one step: whether a kick is `heard` now, and `features`, with `voice` and `line` from
    /// the map.
    mutating func hear(
        heard: Bool, _ features: LiveFeatures, voice: Float, line: Float, hardness: Float,
        calm: Float, left: Float, seed: UInt32, beat: Float, dt: Float
    ) {
        if seed != self.seed {
            self = Self()
            self.seed = seed
            answers.follow(seed: seed ^ Self.salt)
        }
        guard dt > 0 else { return }
        let drums = features.isTapped ? features.drums : .none
        let heavy = features.isTapped ? Orbs.lowBands.reduce(0) { $0 + features.bands[$1] } : 0
        low +=
            (heavy / Float(Orbs.lowBands.count) - low) * SongCues.share(dt, Self.readSeconds)
        sinceKick = heard ? 0 : sinceKick + dt
        // A kick counts up to `HeardKick.agreeSeconds` after the tracker read it.
        if drums.kick > 0 { strength = drums.kick }
        if heard { kick += (strength - kick) * (kick == 0 ? 1 : 0.3) }
        let hits =
            (drums.snareConfidence >= DrumReading.heard ? drums.snare : 0) + drums.clap + drums.tom
        snares += (hits - snares * dt) / Self.rateSeconds
        let beats = sinceKick / max(beat, 0.1)
        let struck = exp(-max(beats - Self.heldBeats, 0))
        let target =
            struck * left
            * Self.leading(
                low: low, kick: kick, hardness: hardness, calm: calm,
                beside: Beside(
                    voice: voice, hats: features.accents.hatShare, snares: snares, line: line))
        lead +=
            (target - lead)
            * SongCues.share(dt, target > lead ? Self.riseSeconds : Self.fallSeconds)
        if lead < 1e-3, target < 1e-3 { lead = 0 }
    }

    /// The answers' step, `struck` by a kick that may be answered, `open` as far as nothing else
    /// holds the flock, the kick at `hit` in a loop.
    mutating func step(struck: Bool, open: Float, beat: Float, dt: Float, at hit: LoopHit? = nil) {
        answers.step(
            struck: struck, size: lead >= Self.least ? lead * open : 0, beat: beat, dt: dt, at: hit)
    }
}

/// What the kicks of `BrutalKick` do outside the body.
package struct BackgroundAnswers {
    /// What the renderer gives the particles that roam outside the body (`LargerWorld`), 0 for
    /// none.
    package struct Frame: Equatable, Sendable {
        /// How far the kick leads.
        package var lead: Float = 0
        /// How many times their own light those outside gain.
        package var flash: Float = 0
        /// Their push outward, an acceleration, and how hard their places draw them back.
        package var burst: Float = 0
        package var back: Float = 0
        /// The seconds of their way their streaks span, and the light of each of its pixels.
        package var trail: Float = 0
        package var trailLight: Float = 0
        /// The kick's own number, which picks who takes it.
        package var number: Float = 0

        package var isNone: Bool {
            flash == 0 && burst == 0 && back == 0 && trail == 0
        }
    }

    enum Answer: Int, CaseIterable { case flash, burst, trails }

    /// The share of the kicks nothing outside answers, where the kick leads a little and wholly.
    static let bare: ClosedRange<Float> = 0.15...0.35
    /// The bars over which how likely each answer is comes and goes.
    static let bars: ClosedRange<Float> = 3...9
    /// The most those outside gain of their own light.
    static let flash: Float = 2.5
    /// The speed a whole burst gives, in body radii a second, and the seconds it takes.
    static let speed: Float = 2.8
    static let burstSeconds: Float = 0.06
    /// How many times as hard a whole burst's places draw it back before the next kick.
    static let back: Float = 2
    static let trailSeconds: Float = 0.5
    static let trailLight: Float = 0.4

    private(set) var frame = Frame()
    private var random = SeededRandom(seed: 1)
    /// The draws a loop's kicks take again (ADR 0630).
    private var loop = LoopHits<(answers: [Float], idle: Float, number: Float)>(answer: 3)
    private var sizes = [Float](repeating: 0, count: Answer.allCases.count)
    private var rates = [SIMD2<Float>](repeating: .zero, count: Answer.allCases.count)
    private var phases = [SIMD2<Float>](repeating: .zero, count: Answer.allCases.count)
    private var passed: Float = 0
    private var age = Float.infinity
    /// The age of the flash now, whose light rises at most `DropVerbs.strobeRate` times a second.
    private var flashAge = Float.infinity
    private var flashSize: Float = 0

    mutating func follow(seed: UInt32) {
        random = SeededRandom(seed: seed)
        loop.clear()
        for index in rates.indices {
            let bars = Self.bars
            func rate() -> Float {
                2 * .pi
                    / (bars.lowerBound + (bars.upperBound - bars.lowerBound) * random.next())
            }
            rates[index] = SIMD2(rate(), 1.7 * rate())
            phases[index] = 2 * .pi * SIMD2(random.next(), random.next())
        }
    }

    /// How likely `answer` is now, 0 to 1.
    func leaning(_ answer: Answer) -> Float {
        let at = passed * rates[answer.rawValue] + phases[answer.rawValue]
        return 0.5 + 0.3 * sin(at.x) + 0.2 * sin(at.y)
    }

    /// What this kick of `size` at `hit` draws. How likely each answer is drifts on beneath a loop's.
    private mutating func strike(_ size: Float, at hit: LoopHit?) {
        // The same count of numbers each time, whatever they are.
        let own = (
            answers: (0..<sizes.count).map { _ in random.next() }, idle: random.next(),
            number: Float(Int(random.next() * 4095))
        )
        let draws = loop.take(own, at: hit)
        frame.number = draws.number
        age = 0
        let isBare =
            draws.idle < Self.bare.upperBound - (Self.bare.upperBound - Self.bare.lowerBound) * size
        for answer in Answer.allCases {
            let drawn = leaning(answer) + 0.4 * (draws.answers[answer.rawValue] - 0.5)
            sizes[answer.rawValue] = isBare ? 0 : size * TrackCharacter.smooth(drawn, 0.3...0.6)
        }
        let flash = sizes[Answer.flash.rawValue]
        if flash > 0, flashAge * DropVerbs.strobeRate >= 1 { (flashAge, flashSize) = (0, flash) }
    }

    mutating func step(
        struck: Bool, size: Float, beat: Float, dt: Float, at hit: LoopHit? = nil
    ) {
        guard dt > 0 else { return }
        if size == 0, age == .infinity { return }
        let beat = max(beat, 0.1)
        passed += dt / (Float(Director.barBeats) * beat)
        if struck, size > 0 { strike(size, at: hit) }
        let before = age
        age += dt
        flashAge += dt
        let beats = age / beat
        func fall(_ range: ClosedRange<Float>) -> Float { 1 - TrackCharacter.smooth(beats, range) }
        let flashed = flashAge / beat
        let shown = flashSize * TrackCharacter.smooth(flashAge, 0...0.03)
        frame.flash = Self.flash * shown * (1 - TrackCharacter.smooth(flashed, 0.12...0.6))
        // The whole speed however the steps fall.
        let push = { (age: Float) in TrackCharacter.smooth(age, 0...Self.burstSeconds) }
        let burst = sizes[Answer.burst.rawValue]
        frame.burst =
            Self.speed * burst * (push(age) - (before.isFinite ? push(before) : 0)) / dt
        frame.back =
            Self.back * burst * TrackCharacter.smooth(beats, 0.2...0.5) * fall(1.2...2)
        let trails = sizes[Answer.trails.rawValue]
        // Gone well before the next kick, so the dark round the body comes back between them.
        frame.trail = trails > 0 ? min(age, Self.trailSeconds) * fall(0.3...0.8) : 0
        frame.trailLight = Self.trailLight * trails * fall(0.15...0.7)
        if beats > 2.5 {
            (age, frame) = (.infinity, Frame())
            sizes = sizes.map { _ in 0 }
        }
    }
}

extension Director {
    /// The share of what may be outside that a kick leading wholly lets out: more fills the dark
    /// round the body.
    static let opened: Float = 0.55

    /// Hears how far the kick leads the music now, and gives the body's own punch its weight.
    mutating func hearBrutalKick(
        _ direction: inout Direction, heard: Bool, features: LiveFeatures, lever: Float,
        beat: Float, dt: Float
    ) {
        let position = wasPlanning ? plan?.position : nil
        func present(_ value: Float?, _ range: ClosedRange<Float>) -> Float {
            TrackCharacter.smooth(value ?? 0, range)
        }
        heardKick.brutal.hear(
            heard: heard, features,
            voice: present(
                position.flatMap { plan?.map.layers?.voice?.strength(at: $0) }, 0.1...0.35),
            line: position.flatMap { plan?.map.deep?.lead?.value(at: $0) } ?? 0,
            hardness: shown.hardness, calm: shown.calm, left: piano.lead.left * min(lever, 1),
            seed: trackSeed, beat: beat, dt: dt)
        direction.kick *= 1 + BrutalKick.heavier * heardKick.brutal.lead
    }

    /// Answers the kick outside the body, last of the answers: it opens the world out there wider
    /// while it leads, and stays out for a burst or a comet (rule 8).
    @inline(never) mutating func stepBrutalKick(
        _ direction: inout Direction, _ base: TuningValues, _ dt: Float
    ) {
        let beat = clock.beatSeconds
        let isCalm = isCalmed(direction, beats: afterDrop.waveCalmBeats, beat: beat)
        heardKick.brutal.step(
            struck: heardKick.struck && !isCalm,
            open: 1 - min(max(heldShare(direction, field: 0.5), 0), 1), beat: beat, dt: dt,
            at: heardKick.struck ? loopHit(base) : nil)
        let brutal = heardKick.brutal
        guard direction.largerWorld.weight > 0, brutal.lead > 0 else { return }
        direction.largerWorld.answers = brutal.answers.frame
        direction.largerWorld.answers.lead = brutal.lead
        direction.largerWorld.share = max(direction.largerWorld.share, Self.opened * brutal.lead)
        direction.largerWorld.space.share = max(
            direction.largerWorld.space.share, Self.opened * brutal.lead)
    }
}
