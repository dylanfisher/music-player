import Analysis
import Foundation

/// How big a hit is among the hits around it and in its track, so that a big one lands (ADR 0592).
/// The owner, on "Love Alive" at 1:14, whose hardest hit nothing answered since a burst had just
/// come and its section is a slow build: "let it hit anyway", "we should still have impact on big
/// hits", "lean a bit more towards reactive behaviors".
///
/// A drum well over the ones lately heard keeps most of its whole share of the answers for its own
/// length (`lift`); the track's hardest by the map is known ahead. How far either counts, and how
/// far the budget's floors open, is `power`: how loud, hard and drummed the music is in itself, so
/// a quiet piano's loudest note is no big hit. Values in, values out.
///
/// To tune the reaction back down, lower these first, in this order: `lightFloor`, `sooner`, `floor`,
/// then `whole`. At `AnswerBudget`'s own two floors, and 0 for the others, the budget is as it was.
struct BigHits {
    /// The least share a held-back light, and any other held-back answer, eases to where the
    /// music's power is whole; at none they are `AnswerBudget.lightFloor` and `AnswerBudget.floor`.
    static let lightFloor: Float = 0.2
    static let floor: Float = 0.45
    /// How much lower a part's energy opens the budget there (`AnswerBudget.opens`).
    static let sooner: Float = 0.05
    /// The share of its whole answer a hit that stands out wholly keeps.
    static let whole: Float = 0.9
    /// How many times as strong as the hits around it a drum must be to stand out, and how strong
    /// in itself.
    static let stands: ClosedRange<Float> = 1.3...2
    static let strengths: ClosedRange<Float> = 0.25...0.5
    /// How much each drum heard moves what counts as around it, that before any is heard, and the
    /// seconds without one it takes to go back there.
    static let follows: Float = 0.15
    static let usual: Float = 0.35
    static let forgets: Float = 8
    /// A hit's own length: the seconds it is held whole, and those the hold then comes back over.
    static let holdSeconds: Float = 0.1
    static let fallSeconds: Float = 0.12
    /// The bars before a drop in which none is lifted, as the music cools down.
    static let clearBars: Float = 2
    /// The hardness, the drums' usual strength and the calm that music with hard hits has.
    static let hards: ClosedRange<Float> = 0.1...0.35
    static let drummed: ClosedRange<Float> = 0.1...0.4
    static let calms: ClosedRange<Float> = 0.35...0.65
    /// The answers a hit lifts: the drums' own, their light, and a moment's and a crash's.
    static let lifted: Set<AnswerBudget.Answer> = [
        .kick, .snare, .tomClap, .light, .outline, .crash, .moment,
    ]

    /// How loud the track gets in itself, its loudest tenth's, once a map is laid.
    var loud: Float = 0
    /// How loud, hard and drummed the music is in itself, 0 to 1.
    private(set) var power: Float = 0
    /// The share a hit that stands out keeps now, 0 for none.
    private(set) var lift: Float = 0
    private var peak: Float = 0
    private var since = Float.infinity
    /// What the kick, the snare, the tom and the clap were lately.
    private var around = SIMD4<Float>(repeating: usual)

    /// How loud `map` is in its loudest tenth, on the scale of all music.
    static func loud(_ map: SongMap) -> Float {
        let mixes = stride(from: 0, to: map.durationSeconds, by: 1).map { at in
            let frame = map.frame(at: at)
            return IntensityMix.mix(level: frame.level, low: frame.low, onsetRate: frame.onsetRate)
        }.sorted()
        return mixes.isEmpty ? 0 : IntensityMix.absolute(mixes[mixes.count * 9 / 10])
    }

    /// How hard or how drummed music is in itself, whichever is more, however loud or calm.
    static func driven(hardness: Float, drums: Float) -> Float {
        max(
            TrackCharacter.smooth(hardness, Self.hards),
            TrackCharacter.smooth(drums, Self.drummed))
    }

    /// Reads the music's power: how `loud` it is, by the map or the live reading, how hard or
    /// drummed, `drums` their usual strength where the map's layers say, and how calm.
    mutating func read(loud: Float, hardness: Float, drums: Float, calm: Float) {
        power =
            loud
            * Self.driven(hardness: hardness, drums: drums)
            * (1 - TrackCharacter.smooth(calm, Self.calms))
    }

    /// Steps `dt` on `drums`, the track's hardest hit or one out of its figure (`HitFigures`), as far
    /// as it stands out, `known` to strike now, 0 for none. Nothing is lifted where the music `cools` for a drop, or with the budget
    /// off.
    mutating func step(drums: DrumReading, known: Float, cools: Bool, isOn: Bool, dt: Float) {
        guard dt > 0 else { return }
        since += dt
        around += (SIMD4(repeating: Self.usual) - around) * SongCues.share(dt, Self.forgets)
        let sure = DrumReading.heard
        let heard = SIMD4(
            drums.kickConfidence >= sure ? drums.kick : 0,
            drums.snareConfidence >= sure ? drums.snare : 0, drums.tom, drums.clap)
        var stood = known
        for index in 0..<4 where heard[index] > 0 {
            stood = max(
                stood,
                TrackCharacter.smooth(heard[index] / around[index], Self.stands)
                    * TrackCharacter.smooth(heard[index], Self.strengths))
            around[index] += (heard[index] - around[index]) * Self.follows
        }
        let now = peak * exp(-max(since - Self.holdSeconds, 0) / Self.fallSeconds)
        let struck = isOn && !cools ? Self.whole * power * stood : 0
        if struck > now { (peak, since) = (struck, 0) }
        lift = isOn ? max(struck, now) : 0
    }

    /// `floor`, the least share of an answer, as far opened toward `opened` as the music has power.
    func opened(_ floor: Float, to opened: Float) -> Float { floor + (opened - floor) * power }
}

extension Director {
    /// Reads how big the hits heard are (`BigHits`), first of the drums' answers.
    mutating func stepBigHits(_ features: LiveFeatures, _ base: TuningValues, _ dt: Float) {
        let position = wasPlanning ? plan?.position : nil
        answerBudget.big.read(
            loud: position == nil ? intensity.loudness : answerBudget.big.loud,
            hardness: character.traits.hardness,
            drums: position == nil ? 0 : plan?.usualDrums ?? 0,
            calm: max(shown.calm, character.traits.calm))
        let bar = Float(Self.barBeats) * clock.beatSeconds
        answerBudget.big.step(
            drums: features.isTapped ? features.drums : .none,
            known: max(
                position.map { impacts.striking(at: $0, dt: Double(dt)) } ?? 0,
                heardSnare.figure.most),
            cools: secondsToDrop(position) < BigHits.clearBars * bar,
            isOn: base.float(.answerBudget) > 0, dt: dt)
    }

    /// Whether a drum's throw stays out for a burst or a comet (rule 8), or for the `beats` after a
    /// burst: the further a hit stands out the sooner it comes back, but not over the burst's own
    /// throw.
    func isCalmed(_ direction: Direction, beats: Float, beat: Float) -> Bool {
        let rest = beats * beat
        return direction.burst > 0 || direction.comet > 0
            || sinceBurst
                < max(rest * (1 - answerBudget.big.lift), min(Impacts.releaseSeconds, rest))
    }
}
