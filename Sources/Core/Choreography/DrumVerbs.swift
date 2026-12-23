import Foundation

/// Each drum its own verb (ADR 0487, plan entry 4). The owner, round 7, Shackleton 0:43: "it
/// would be nice if they could be reflected in different ways (not just flashes of light)".
/// The kick, the snare, a tom, a clap and a crash each answer with one verb, drawn per track
/// from its seed as a permutation, so no two drums share a verb: light, a fast burst, a slow
/// bloom, pieces thrown off, or a step of hue. Each verb reuses a channel the director already
/// directs (rule 7): light is the drum's own light as before (the kick's and the snare's
/// flash, the clap's lit edges, the crash's wash), and a tom's flash; the burst a shock from
/// the low orb; the bloom the orbs' pull let go and drawn back over beats, so the body swells
/// under its own forces; thrown the build's release throw, each particle its own way; the
/// hue a turn of the base hue that eases back, by the hue's free share. A drum not on light
/// gives its light way to its verb. The drums' motions (the kick's wave, the snare's and the
/// toms' throws) and the hats' sparkle stay as they are. Hits come after the director's own
/// gating and are scaled by the budget of answers. Drum Verbs scales every verb and the
/// light given way; at 0 nothing changes. Values in, values out.
struct DrumVerbs {
    enum Drum: Int, CaseIterable { case kick, snare, tom, clap, crash }
    enum Verb: Int, CaseIterable { case light, burst, bloom, thrown, hue }

    /// This step's hits, each 0 to 1, the strength the director gave it, 0 for none: the
    /// kick's and the snare's before the budget's shares, a tom's and a clap's as thrown.
    struct Hits: Equatable {
        var kick: Float = 0
        var snare: Float = 0
        var tom: Float = 0
        var clap: Float = 0
    }

    /// The stream's salt, apart from the other answers'.
    static let salt: UInt32 = 0x0487_D5A1
    /// A whole hit's shock, a share of a burst's.
    static let burst: Float = 0.5
    /// How far a whole bloom lets go of the orbs' pull, and its rise and fall in beats.
    static let loosen: Float = 0.5
    static let bloomBeats: (rise: Float, fall: Float) = (0.35, 1.5)
    /// A whole throw's release, a share of a drop's, its rise in seconds and fall in beats.
    static let thrown: Float = 0.3
    static let throwRise: Float = 0.06
    static let throwBeats: Float = 0.5
    /// A whole hue step, a share of the wheel, its rise in seconds and fall in beats.
    static let hueTurn: Float = 0.08
    static let hueRise: Float = 0.1
    static let hueBeats: Float = 1
    /// The seconds a crash's light eases over when its share changes, and the panel's marker
    /// follows the verbs over.
    static let lightSeconds: Float = 0.25
    static let markerSeconds: Float = 0.4

    /// A level that rises toward its peak and follows it down: the shape of a verb that
    /// lasts.
    struct Swell: Equatable {
        private(set) var level: Float = 0
        private var peak: Float = 0

        mutating func hit(_ size: Float) { peak = max(peak, size) }

        mutating func step(rise: Float, fall: Float, dt: Float) {
            level += (peak - level) * SongCues.share(dt, rise)
            peak -= peak * SongCues.share(dt, fall)
            if level < 1e-4 && peak < 1e-4 { (level, peak) = (0, 0) }
        }
    }

    /// Each drum's verb, by `Drum`'s order.
    private(set) var verbs = Verb.allCases
    /// The way the hue steps, 1 or -1, drawn with the pairing; a new track's waits until the
    /// last step has eased out.
    private(set) var hueWay: Float = 1
    private var nextHueWay: Float = 1
    private var seed: UInt32?
    private(set) var lever: Float = 0
    private(set) var hits = Hits()
    /// The share of its wash a crash keeps, eased.
    private(set) var crashLight: Float = 1
    /// This step's shock, the bloom, the throw and the hue step.
    private(set) var shock: Float = 0
    private(set) var bloom = Swell()
    private(set) var throwing = Swell()
    /// How deep the throw goes: a crash's its outer shell alone (`CrashAnswer.reach`), any
    /// other drum's the whole body; a new track's waits until the last throw has eased out.
    private(set) var throwReach: Float = 1
    private(set) var hue = Swell()
    private var crashBefore: Float = 0
    /// The panel's marker: the largest verb that lasts, eased.
    private(set) var marker: Float = 0

    /// The verbs `seed` draws for the drums, by `Drum`'s order: a permutation.
    static func pairing(seed: UInt32) -> [Verb] {
        var random = SeededRandom(seed: seed ^ salt)
        var verbs = Verb.allCases
        for index in verbs.indices.reversed() where index > 0 {
            verbs.swapAt(index, min(Int(random.next() * Float(index + 1)), index))
        }
        return verbs
    }

    func verb(_ drum: Drum) -> Verb { verbs[drum.rawValue] }

    /// The share of its own light `drum` keeps: whole on light, one less the lever otherwise.
    func light(_ drum: Drum) -> Float { verb(drum) == .light ? 1 : 1 - lever }

    /// Follows the director: a new `seed` draws the pairing and the hue's way. Takes this
    /// step's `hits` at Drum Verbs `lever` and eases the crash's light by `dt`.
    mutating func hear(_ hits: Hits, seed: UInt32, lever: Float, dt: Float) {
        if seed != self.seed {
            self.seed = seed
            verbs = Self.pairing(seed: seed)
            var random = SeededRandom(seed: seed ^ Self.salt ^ 0x0000_00E1)
            nextHueWay = random.next() < 0.5 ? -1 : 1
        }
        (self.hits, self.lever) = (hits, lever)
        crashLight += (light(.crash) - crashLight) * SongCues.share(dt, Self.lightSeconds)
    }

    /// Steps `dt` at a beat `beat` long, the kick and the snare by the budget's shares
    /// `kickShare` and `snareShare`, the crash ringing at `crash`, 0 to 1. A crash bursts on
    /// its onset; on a verb that lasts it is followed as it rings.
    mutating func step(crash: Float, kickShare: Float, snareShare: Float, beat: Float, dt: Float) {
        shock = 0
        if hue.level == 0 { hueWay = nextHueWay }
        if throwing.level == 0 { throwReach = verb(.crash) == .thrown ? CrashAnswer.reach : 1 }
        let strengths: [Float] = [
            hits.kick * kickShare, hits.snare * snareShare, hits.tom, hits.clap, crash,
        ]
        for drum in Drum.allCases {
            let size = strengths[drum.rawValue] * lever
            guard size > 0 else { continue }
            switch verb(drum) {
            case .light: break
            case .burst:
                if drum != .crash || crashBefore == 0 { shock = max(shock, Self.burst * size) }
            case .bloom: bloom.hit(size)
            case .thrown: throwing.hit(size)
            case .hue: hue.hit(size)
            }
        }
        crashBefore = crash
        bloom.step(rise: Self.bloomBeats.rise * beat, fall: Self.bloomBeats.fall * beat, dt: dt)
        throwing.step(rise: Self.throwRise, fall: Self.throwBeats * beat, dt: dt)
        hue.step(rise: Self.hueRise, fall: Self.hueBeats * beat, dt: dt)
        let most = max(bloom.level, throwing.level, hue.level)
        marker += (most - marker) * SongCues.share(dt, Self.markerSeconds)
        if marker < 1e-4 && most == 0 { marker = 0 }
    }

    /// Answers on `direction`: the kick's, the snare's and a clap's light given way where
    /// their verbs are others, a tom's flash, and the verbs; sets the marker.
    func apply(to direction: inout Direction) {
        direction.drumVerbs = marker
        guard lever > 0 || marker > 0 else { return }
        if direction.flash.size > 0 {
            direction.flash.size *= light(direction.flash.fromSnare ? .snare : .kick)
        }
        if hits.clap > 0 { direction.snareTwist *= light(.clap) }
        if hits.tom > 0, verb(.tom) == .light, direction.flash.level > 0 {
            let size = FlashTravel.snareSize * lever * hits.tom
            if direction.flash.size == 0 { direction.flash.fromSnare = true }
            direction.flash.size = max(direction.flash.size, size)
        }
        if shock > 0 { direction.shock = max(direction.shock, shock) }
        if bloom.level > 0 {
            direction.orbAttraction = min(
                max(
                    direction.orbAttraction * (1 - Self.loosen * bloom.level),
                    Float(Tune.orbAttraction.range.lowerBound)),
                Float(Tune.orbAttraction.range.upperBound))
        }
        if throwing.level > 0 {
            direction.letOut(Self.thrown * throwing.level, reach: throwReach)
        }
        if hue.level > 0 {
            let turned =
                direction.baseHue + hueWay * Self.hueTurn * hue.level * direction.hueFree
            direction.baseHue = turned - turned.rounded(.down)
        }
    }
}

extension Director {
    /// Takes this step's drum hits for their verbs (`DrumVerbs`), after the kick's wave, the
    /// snare's sweep and the toms' and claps' throws are decided: `snared` for a snare the
    /// director threw, `tomClapped` for a tom or clap thrown in the sweep's place. Before the
    /// answers, so a crash's wash knows its share.
    mutating func hearDrums(
        _ direction: Direction, snared: Bool, tomClapped: Bool, giveWay: Float, dt: Float,
        base: TuningValues
    ) {
        let hit = KickWave.size(strength: 1, kick: direction.kick, giveWay: giveWay)
        let open = 1 - min(max(giveWay, 0), 1)
        let tomClap = heardSnare.tomClap
        let hits = DrumVerbs.Hits(
            kick: direction.kickWave > 0 ? hit : 0, snare: snared ? hit : 0,
            tom: tomClapped && tomClap.clap == 0 ? tomClap.tom * open : 0,
            clap: tomClapped ? tomClap.clap * open : 0)
        heardSnare.verbs.hear(hits, seed: trackSeed, lever: base.float(.drumVerbs), dt: dt)
    }

    /// Steps the drums' verbs and answers them on `direction`, after the budget of answers.
    @inline(never) mutating func stepDrumVerbs(_ direction: inout Direction, _ dt: Float) {
        heardSnare.verbs.step(
            crash: crashAnswer.crash, kickShare: answerBudget.share(.kick),
            snareShare: answerBudget.share(.snare), beat: clock.beatSeconds, dt: dt)
        heardSnare.verbs.apply(to: &direction)
    }
}
