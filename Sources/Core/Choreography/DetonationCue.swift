import Analysis
import Foundation

/// When the director starts a chain of detonations and what sets each off (ADR 0540): a fill or
/// the end of a roll the map has, whose end is the last blast, or with or without a map a dense
/// run of drums, as a breakbeat's or a fill's nobody mapped. The drums' hits, never the hats',
/// each blow a pocket. After a chain the drums go `rests` bars without another. Values in,
/// values out.
struct DetonationCue {
    /// The hits in the last `runBeats` beats that are a run, and in a section the map reads as a
    /// breakbeat: four on the floor under a clap is two or three.
    static let runBeats: Float = 2
    static let runHits = 5
    static let breakbeatHits = 4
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
    /// The chance a mapped fill is a chain, the bars of a roll before its end that are one, and
    /// the bars from one chain to the next, drawn.
    static let fillChance: Float = 0.75
    static let rollBars: Double = 1
    static let rests: ClosedRange<Float> = 6...14
    static let salt: UInt32 = 0x0540_C0E5

    /// What a step reads of the music.
    struct Moment {
        var drums: DrumReading
        /// How loud the music is (`LiveFeatures.level`).
        var level: Float = 1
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
    }

    private var ages: [Float] = []
    /// The loudest level a drum has been heard at, forgotten slowly.
    private var loudest: Float = 0
    private var rest: Float = 0
    private var random = SeededRandom(seed: 1)
    private var seed: UInt32?
    private var end: Double?
    /// The seconds from the running chain's start to it.
    private var length: Double = 0
    /// The last fill or roll drawn for, by its start, and whether it is a chain.
    private var drawn: (start: Double, isChain: Bool)?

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
        guard dt > 0, moment.lever > 0 else { return call }
        rest = max(rest - dt, 0)
        loudest = max(loudest - Self.forgets * dt, 0)
        for index in ages.indices { ages[index] += dt }
        ages.removeAll { $0 > Self.runBeats * moment.beat }
        let size = Self.hit(moment.drums)
        if size > 0, ages.last.map({ $0 >= Self.againSeconds }) ?? true {
            loudest = max(loudest, moment.level)
            call.hit = (0.35 + 0.65 * size) * force(moment.level)
            ages.append(0)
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
        if let fill, let position = moment.position {
            if drawn?.start != fill.start {
                drawn = (fill.start, random.next() < Self.fillChance)
            }
            // A fill nearly over has no room for a chain.
            if drawn?.isChain == true, fill.end - position >= Double(moment.beat) {
                (call.starts, call.hasEnd, end) = (true, true, fill.end)
                length = fill.end - position
                call.left = Float(length)
            }
        } else if rest <= 0,
            ages.count >= (moment.isBreakbeat ? Self.breakbeatHits : Self.runHits)
        {
            call.starts = true
        }
        if call.starts {
            let bars =
                Self.rests.lowerBound
                + (Self.rests.upperBound - Self.rests.lowerBound) * random.next()
            rest = bars * Float(Director.barBeats) * moment.beat / max(min(moment.lever, 1), 0.1)
        }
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
    /// How far the other drums' answers give way to a whole chain.
    static let held: Float = 0.75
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
        let toDrop = position.flatMap { at in
            plan?.events.first { $0.isDrop && $0.seconds > at }.map { Float($0.seconds - at) }
        }
        let free =
            !isIdle && !detonation.isBusy && shown.calm < LookDirector.calmLooks
            && direction.burst == 0 && min(sinceBurst, sinceComet) >= clear
            && toDrop ?? .infinity > clear + Detonation.settleSeconds
            && max(leadIn.build.value, build.value) < 0.3 && heldShare(direction) < 0.2
            && answerBudget.quiet.hold < QuietBuild.bars && !heardSnare.barrage.isRunning
            && !dropMoves.turns.waits(seed: trackSeed)
            && max(direction.cannon.amount, direction.cellSplit.amount) < 0.2
        let feel = position.flatMap { at in plan?.map.deep.flatMap { RhythmAnswer.feel($0, at: at) }
        }
        let call = detonationCue.step(
            DetonationCue.Moment(
                drums: features.isTapped ? features.drums : .none, level: features.level,
                moments: plan?.map.deep?.moments ?? [], position: position,
                isBreakbeat: feel?.rhythm == .breakbeat, free: free, beat: beat,
                seed: trackSeed, lever: lever),
            isRunning: detonation.isRunning, dt: dt)
        if call.starts {
            note(call.hasEnd ? "detonations through the fill" : "detonations on a run of drums")
        }
        let share = max(answerBudget.share(.tomClap), answerBudget.share(.snare))
        detonation.step(
            starts: call.starts, hasEnd: call.hasEnd, hit: call.hit * share, ends: call.ends,
            left: call.left, seed: trackSeed, beat: beat, lever: lever, dt: dt)
        direction.detonation = detonation.frame
        guard detonation.frame.amount > 0 else { return }
        let open = 1 - Detonation.held * detonation.frame.amount
        direction.kickWave *= open
        direction.kick *= open
        direction.snareTwist *= open
        direction.shock *= open
    }
}
