import Analysis
import Foundation

/// When a chain of detonations goes off and what sets each off (ADR 0540). The drums heat the
/// flock, never the hats: each by its strength, how loud it is against the whole track and how
/// well the part suits one (`fits`), and the heat leaks away over a few beats, so only drums that
/// come thick and loud build it up. On each hit a hot flock may go off, by chance, and the hotter
/// it is the further a blast is likely to spread. A fill or a roll the map has only helps, and may
/// lend its end to the last blast. Values in, values out.
struct DetonationCue {
    /// What a whole hit heats the flock, the beats the heat leaks away over, and what a mapped fill
    /// or a breakbeat adds. Four on the floor under a clap keeps it under `hot`'s start.
    static let heats: Float = 0.13
    static let coolBeats: Float = 2
    static let fillHeat: Float = 0.2
    static let breakbeatHeat: Float = 0.08
    /// The heat a hit may set the flock off from, and at which it is as likely as it gets.
    static let hot: ClosedRange<Float> = 0.4...0.9
    static let chance: Float = 0.3
    /// How likely a blast sets off another, cool and hot.
    static let spreads: ClosedRange<Float> = 0.3...0.9
    /// A hit this soon after another is the same one, a kick with its snare.
    static let againSeconds: Float = 0.07
    /// How far under the track's loudest drums, on the level's dB scale, a hit is softest: 14 dB.
    /// The tracker's strength says how sharply a drum rises over what is round it, which a quiet
    /// fill does as well as a loud one.
    static let softest: Float = 0.2
    /// The size of the softest hit, and how fast the loudest is forgotten, in the level's scale a
    /// second: 7 dB a minute.
    static let leastForce: Float = 0.3
    static let forgets: Float = 0.1 / 60
    /// The chance a chain in a mapped fill keeps its end, the bars of a roll before its end that
    /// are one, and the bars from one chain to the next, drawn.
    static let endChance: Float = 0.6
    static let rollBars: Double = 1
    static let rests: ClosedRange<Float> = 3...16
    /// How far a build and an intro suit a chain, against any other part; the track's hardness and
    /// the drums' strength in the part from which it suits one at all, and at which as well as it
    /// may; and how well a part must for its drums to heat the flock as they are (ADR 0593).
    static let suitsBuild: Float = 0.35
    static let suitsIntro: Float = 0.7
    static let hardness: ClosedRange<Float> = 0.1...0.5
    static let drums: ClosedRange<Float> = 0.1...0.35
    static let suited: ClosedRange<Float> = 0...0.2
    static let salt: UInt32 = 0x0540_C0E5

    /// What a step reads of the music.
    struct Moment {
        var drums: DrumReading
        /// How loud the music is (`LiveFeatures.level`).
        var level: Float = 1
        /// How loud the whole track gets, by its map, 0 with none.
        var loudest: Float = 0
        /// How well the part suits a chain, 0 to 1 (`DetonationCue.fits`).
        var fits: Float = 1
        /// The fills and rolls of the map, and where in it the music is, nil with none.
        var moments: [DeepMap.Moment] = []
        var position: Double?
        var isBreakbeat = false
        /// Whether a chain may start: nothing else has the flock.
        var free: Bool
        var beat: Float
        var seed: UInt32
        var lever: Float
    }

    /// This step's hit, 0 to 1, whether a chain starts, whether its end is known, and whether it
    /// is now.
    struct Call: Equatable {
        var hit: Float = 0
        var starts = false
        var hasEnd = false
        var ends = false
        /// The seconds to its known end.
        var left: Float?
        /// How likely each blast is to set off another.
        var spread: Float = 0
    }

    /// Since the last hit, and how hot the flock is.
    private var sinceHit = Float.infinity
    private(set) var heat: Float = 0
    /// The loudest level a drum has been heard at, forgotten slowly.
    private var loudest: Float = 0
    private var rest: Float = 0
    /// How well the part suited a chain at the last step.
    private(set) var fits: Float = 0
    private var random = SeededRandom(seed: 1)
    private var seed: UInt32?
    private var end: Double?
    /// The seconds from the running chain's start to it.
    private var length: Double = 0

    /// How well a part of `kind`, nil for none known, of a track this hard suits a chain, with
    /// drums as strong as `drums`, nil where no map tells. None does on a soft track or with no
    /// drums of its own, whether a drop's verb or the drums heard would start the chain: the
    /// tracker hears some toms or claps in a piano's notes.
    static func fits(_ kind: SongSection.Kind?, hardness: Float, drums: Float? = nil) -> Float {
        let part: Float = kind == .build ? suitsBuild : kind == .intro ? suitsIntro : 1
        return part * TrackCharacter.smooth(hardness, Self.hardness)
            * (drums.map { TrackCharacter.smooth($0, Self.drums) } ?? 1)
    }

    /// The end of the stretch at `position` that is a chain's: a whole fill, a roll's last bar.
    static func end(_ moments: [DeepMap.Moment], at position: Double, beat: Float)
        -> (start: Double, end: Double)?
    {
        for moment in moments where moment.kind == .fill || moment.kind == .roll {
            guard let end = moment.endSeconds else { continue }
            let bars = rollBars * Double(Director.barBeats) * Double(beat)
            let start = moment.kind == .roll ? max(end - bars, moment.seconds) : moment.seconds
            if start <= position, position < end { return (start, end) }
        }
        return nil
    }

    mutating func step(_ moment: Moment, isRunning: Bool, dt: Float) -> Call {
        var call = Call()
        if moment.seed != seed {
            self = Self()
            (seed, random) = (moment.seed, SeededRandom(seed: moment.seed ^ Self.salt))
        }
        fits = moment.fits
        guard dt > 0, moment.lever > 0 else { return call }
        rest = max(rest - dt, 0)
        loudest = max(loudest - Self.forgets * dt, 0)
        sinceHit += dt
        heat *= exp(-dt / (Self.coolBeats * moment.beat))
        let size = Self.hit(moment.drums)
        if size > 0, sinceHit >= Self.againSeconds {
            loudest = max(loudest, moment.level, moment.loudest)
            call.hit =
                (0.35 + 0.65 * size) * force(moment.level) * (0.35 + 0.65 * moment.fits)
            heat += Self.heats * call.hit * TrackCharacter.smooth(moment.fits, Self.suited)
            sinceHit = 0
        }
        if isRunning {
            if let end {
                let left = moment.position.map { end - $0 } ?? 0
                // Over at its end, or where a seek back leaves the end further than a chain runs.
                call.ends = left <= 0 || left > length + 1
                call.left = Float(max(left, 0))
                // The last pocket has time to gather before the end.
                if left < Double(Detonation.gatherSeconds) { call.hit = 0 }
            }
            return call
        }
        end = nil
        guard moment.free, call.hit > 0 else { return call }
        let fill = moment.position.flatMap {
            Self.end(moment.moments, at: $0, beat: moment.beat)
        }
        let hotter =
            heat + (fill == nil ? 0 : Self.fillHeat * moment.fits)
            + (moment.isBreakbeat ? Self.breakbeatHeat * moment.fits : 0)
        let hot = TrackCharacter.smooth(hotter, Self.hot)
        guard rest <= 0, random.next() < Self.chance * hot else { return call }
        call.starts = true
        call.spread =
            Self.spreads.lowerBound
            + (Self.spreads.upperBound - Self.spreads.lowerBound) * hot
        // A fill nearly over has no room for a chain to its end.
        if let fill, let position = moment.position,
            fill.end - position >= Double(moment.beat), random.next() < Self.endChance
        {
            (call.hasEnd, end) = (true, fill.end)
            length = fill.end - position
            call.left = Float(length)
        }
        heat = 0
        let bars =
            Self.rests.lowerBound
            + (Self.rests.upperBound - Self.rests.lowerBound) * random.next()
        rest = bars * Float(Director.barBeats) * moment.beat / max(min(moment.lever, 1), 0.1)
        return call
    }

    /// How hard a drum at `level` hits against the track's loudest, `leastForce` to 1.
    private func force(_ level: Float) -> Float {
        let soft = min(max((loudest - level) / Self.softest, 0), 1)
        return 1 - (1 - Self.leastForce) * soft
    }

    /// The strongest drum heard, 0 for none.
    static func hit(_ drums: DrumReading) -> Float {
        var size = max(drums.tom, drums.clap)
        if drums.snareConfidence >= DrumReading.heard { size = max(size, drums.snare) }
        if drums.kickConfidence >= DrumReading.heard { size = max(size, drums.kick) }
        return min(max(size, 0), 1)
    }
}

extension Detonation {
    /// The bars after a burst or a comet with no chain, and before a drop.
    static let clearBars: Float = 2
    /// How far the other drums' answers give way to a whole chain: at 0.75 the drums that heated it
    /// went missing under it.
    static let held: Float = 0.4
}

extension Director {
    /// Steps the chain of detonations on `direction` at the map's `position`, nil with none
    /// (`Detonation`), after the budget of answers, whose share of the toms' and claps' or the
    /// snare's sizes it, and gives the other drums' answers way by it. None starts in calm
    /// music, over or soon after a burst or a comet, in a build, or where a takeover, a
    /// macro-event, a cannon, a split or a barrage has the flock. A burst lets a chain go; a
    /// comet of a phrase's waits it out.
    @inline(never) mutating func stepDetonation(
        _ direction: inout Direction, _ features: LiveFeatures, at position: Double?,
        _ base: TuningValues, _ dt: Float
    ) {
        let (beat, lever) = (clock.beatSeconds, base.float(.chainDetonation))
        let clear = Detonation.clearBars * Float(Self.barBeats) * beat
        if direction.burst > 0 { detonation.giveWay() }
        if detonation.isRunning || direction.detonation.amount > 0.5, direction.comet > 0,
            !heardSnare.barrage.isRunning
        {
            direction.comet = 0
            note("comet held back by the detonations")
        }
        sinceComet = direction.comet > 0 ? 0 : sinceComet + dt
        let free =
            hasFreeFlock(direction, clear: clear) && !detonation.isBusy && !impacts.isBusy
            && impacts.coming == 0
            && shown.calm < LookDirector.calmLooks
            && secondsToDrop(position) > clear + Detonation.settleSeconds
            && max(leadIn.build.value, build.value) < 0.3
            && answerBudget.quiet.hold < QuietBuild.bars
        let feel = position.flatMap { at in plan?.map.deep.flatMap { RhythmAnswer.feel($0, at: at) }
        }
        let kind = position.flatMap { at in
            plan.flatMap {
                $0.map.sections.isEmpty ? nil : $0.map.sections[$0.map.section(at: at)].kind
            }
        }
        let call = detonationCue.step(
            DetonationCue.Moment(
                drums: features.isTapped ? features.drums : .none, level: features.level,
                loudest: plan?.loudest ?? 0,
                fits: DetonationCue.fits(
                    kind, hardness: character.traits.hardness,
                    drums: position.flatMap { at in
                        plan?.map.layers?.drums?.strength(at: at)
                    }),
                moments: plan?.map.deep?.moments ?? [], position: position,
                isBreakbeat: feel?.rhythm == .breakbeat, free: free, beat: beat,
                seed: trackSeed, lever: lever),
            isRunning: detonation.isRunning, dt: dt)
        if call.starts {
            impacts.picks.used(.chain, size: 0.6)
            note(call.hasEnd ? "detonations through the fill" : "detonations off the drums")
        }
        let share = max(answerBudget.share(.tomClap), answerBudget.share(.snare))
        detonation.step(
            starts: call.starts, hasEnd: call.hasEnd, hit: call.hit * share, ends: call.ends,
            left: call.left, spread: call.spread, seed: trackSeed, beat: beat, lever: lever, dt: dt)
        direction.detonation = detonation.frame
        guard detonation.frame.amount > 0 else { return }
        let open = 1 - Detonation.held * detonation.frame.amount
        direction.kickWave *= open
        direction.kick *= open
        direction.snareTwist *= open
        direction.shock *= open
    }
}
