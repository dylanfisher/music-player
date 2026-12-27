import Analysis
import Foundation

/// Moment Answer (ADR 0473): the deep map's moments that nothing else answers, each with values
/// the director already drives, forces and light only (rule 17), timed from the map's position
/// so each lands on its time. The largest hit takes the kick's throw and the hit's light to the
/// tops of their ranges for that one hit, with a kick wave on it. Around the quietest point the
/// body is at its stillest and dimmest for `quietSeconds` each side, easing in and out over a
/// bar, but where the music comes back sooner the stillness lets go on it and a shift of the
/// scene, drawn as a section's turn is, answers it (`comesBack`). A fill stutters: a partial
/// snare throw on each of its beats, a growing piece of the body, never the whole, resolved by
/// a kick wave on the next bar's first beat. At a fake drop
/// the build's order is held where it was and slackens over the fake, and the kick and the
/// light are held back, so the jump isn't a release; the plan already fires nothing there
/// (`noteFake`), and where the real drop's build runs on through the fake the held order adds
/// nothing to it. Values in, values out. At Moment Answer 0 nothing changes.
struct MomentAnswer {
    /// The beats each side of the largest hit its lift eases over.
    static let hitBeats: Double = 0.5
    /// The seconds each side of the quietest point that are at their stillest.
    static let quietSeconds: Double = 2
    /// At the quietest: the shares taken off the top speed, the swarm's noise, the kick and
    /// the light.
    static let quietSpeed: Float = 0.5
    static let quietNoise: Float = 0.5
    static let quietKick: Float = 0.7
    static let quietLight: Float = 0.5
    /// How far the level rises from its lowest since the quietest point as the music comes back,
    /// over which the stillness lets go and over which the answer grows; the seconds it lets go
    /// over; and the least share of the answer, in music with no power of its own or far under the
    /// track's loudest.
    static let comesBack: ClosedRange<Float> = 0.1...0.35
    static let backSizes: ClosedRange<Float> = 0.05...0.5
    static let backSeconds: Float = 0.08
    static let leastBack: Float = 0.35
    /// A fill's first and last throw's size, a share of a heard snare's.
    static let fillSizes: ClosedRange<Float> = 0.5...1
    /// At a fake's hit: the shares taken off the kick and the light.
    static let fakeKick: Float = 0.5
    static let fakeLight: Float = 0.3
    /// A step of the position longer than this is a seek, which fires nothing.
    static let seekSeconds = 0.5

    /// The answers now, Moment Answer times each: the largest hit's lift, 0 to 1, the
    /// quietest's stillness, the fill's progress and the fake's held share.
    private(set) var hit: Float = 0
    private(set) var quiet: Float = 0
    private(set) var fill: Float = 0
    private(set) var fake: Float = 0
    /// This step's firings: a kick wave on the largest hit; a fill's throw, its size, 0 for
    /// none, and its sign; a kick wave on the beat after a fill.
    private(set) var hitFires = false
    private(set) var stutter: Float = 0
    private(set) var resolves = false
    /// The build's order held through a fake, its value as the fake began.
    private(set) var heldBuild: Float = 0
    private var buildBefore: Float = 0
    /// How far the music is back since the quietest point, 0 to 1, its lowest level since, and how
    /// large a return this step was, 0 for none.
    private(set) var back: Float = 0
    private(set) var returned: Float = 0
    private var lowest: Float = 1
    private var fillBeat: (start: Double, beat: Int)?
    private var sense: Float = 1
    private var last: Double?

    /// The largest of the answers, for the panel's marker.
    var marker: Float { max(hit, quiet, fill, fake) }

    /// Steps to `position` in the map, nil with none, among `moments`, at Moment Answer
    /// `lever`, a beat of `beat` seconds, the lead-in's `build` and the map's `level` now. The
    /// stillness holds on where the music `cools` for a drop.
    mutating func step(
        _ moments: [DeepMap.Moment], at position: Double?, lever: Float, beat: Double,
        build: Float, level: Float = 0, cools: Bool = false
    ) {
        (hitFires, stutter, resolves, returned) = (false, 0, false, 0)
        guard let position, lever > 0 else {
            (hit, quiet, fill, fake, last, fillBeat) = (0, 0, 0, 0, nil, nil)
            (back, lowest) = (0, 1)
            return
        }
        let before = last.flatMap { last in
            position > last && position - last <= Self.seekSeconds ? last : nil
        }
        last = position
        func crossed(_ seconds: Double) -> Bool {
            before.map { $0 < seconds && seconds <= position } ?? false
        }
        let bar = Double(Director.barBeats) * beat
        hit = 0
        quiet = 0
        for moment in moments {
            switch moment.kind {
            case .largestHit:
                let away = abs(position - moment.seconds) / (Self.hitBeats * beat)
                if away < 1 { hit = lever * Float(0.5 + 0.5 * cos(Double.pi * away)) }
                hitFires = hitFires || crossed(moment.seconds)
            case .quietest:
                let away = Float((abs(position - moment.seconds) - Self.quietSeconds) / bar)
                stepBack(
                    level, isAfter: position >= moment.seconds && away < 1, cools: cools,
                    dt: Float(before.map { position - $0 } ?? 0))
                quiet = max(quiet, lever * (1 - TrackCharacter.smooth(away, 0...1)) * (1 - back))
            default: continue
            }
        }
        stepFill(moments, at: position, lever: lever, beat: beat, crossed: crossed)
        let faking = moments.first { moment in
            moment.kind == .fakeDrop && moment.seconds <= position
                && position < moment.endSeconds ?? moment.seconds
        }
        if let faking, let end = faking.endSeconds {
            if fake == 0 { heldBuild = buildBefore }
            let into = Float((position - faking.seconds) / (end - faking.seconds))
            fake = lever * (1 - TrackCharacter.smooth(into, 0...1))
        } else {
            (fake, heldBuild, buildBefore) = (0, 0, build)
        }
    }

    /// Follows `level` after the quietest point, `isAfter`, for the music coming back.
    private mutating func stepBack(_ level: Float, isAfter: Bool, cools: Bool, dt: Float) {
        guard isAfter else {
            (back, lowest) = (0, 1)
            return
        }
        lowest = min(lowest, level)
        let rise = level - lowest
        guard !cools else { return }
        let was = back
        let aim = max(back, TrackCharacter.smooth(rise, Self.comesBack))
        back += (aim - back) * SongCues.share(dt, Self.backSeconds)
        if was < 0.5, back >= 0.5 { returned = TrackCharacter.smooth(rise, Self.backSizes) }
    }

    private mutating func stepFill(
        _ moments: [DeepMap.Moment], at position: Double, lever: Float, beat: Double,
        crossed: (Double) -> Bool
    ) {
        fill = 0
        for moment in moments where moment.kind == .fill {
            guard let end = moment.endSeconds else { continue }
            resolves = resolves || crossed(end)
            guard moment.seconds <= position, position < end else { continue }
            let progress = Float((position - moment.seconds) / (end - moment.seconds))
            fill = lever * max(progress, 1e-3)
            let index = Int((position - moment.seconds) / beat)
            guard fillBeat?.start != moment.seconds || fillBeat?.beat != index else { continue }
            fillBeat = (moment.seconds, index)
            sense = -sense
            let sizes = Self.fillSizes
            stutter =
                sense * lever
                * (sizes.lowerBound + (sizes.upperBound - sizes.lowerBound) * progress)
        }
    }

    /// The fill's part of the body: the look's own part where it takes one, else pieces, a
    /// share growing over the fill within `SnareParts.shares`; never the whole.
    static func part(_ look: SnareParts.Part, progress: Float) -> SnareParts.Part {
        let shares = SnareParts.shares
        let share = shares.lowerBound + (shares.upperBound - shares.lowerBound) * progress
        guard look.kind == .whole else {
            return SnareParts.Part(kind: look.kind, share: min(look.share, shares.upperBound))
        }
        return SnareParts.Part(kind: .pieces, share: share)
    }

    /// `value` times `factor`, held in `tune`'s range.
    static func scaled(_ value: Float, _ factor: Float, in tune: Tune) -> Float {
        min(max(value * factor, Float(tune.range.lowerBound)), Float(tune.range.upperBound))
    }

    /// `value` moved `share` of the way to the top of `tune`'s range.
    static func topped(_ value: Float, _ share: Float, in tune: Tune) -> Float {
        let top = Float(tune.range.upperBound)
        return min(value + (top - value) * share, top)
    }
}

extension Director {
    /// Answers the map's moments on `direction` at the map's `position`, nil with none
    /// (`MomentAnswer`): no wave nor throw within `CameraCuts.afterBurstBeats` of a burst or
    /// comet (rule 8), and each gives way to what holds the flock as the drums' answers do.
    @inline(never) mutating func stepMoments(
        _ direction: inout Direction, at position: Double?, base: TuningValues, beat: Float
    ) {
        let lever = answerBudget.lever(.moment, .momentAnswer, base)
        let build = leadIn.build.value
        let level = position.flatMap { plan?.map.frame(at: $0).level } ?? 0
        momentAnswer.step(
            plan?.map.deep?.moments ?? [], at: position, lever: lever, beat: Double(beat),
            build: build, level: level, cools: secondsToDrop(position) < Impacts.settleSeconds)
        let answer = momentAnswer
        if answer.returned > 0, base.float(.turnAnswer) > 0, direction.burst == 0,
            sinceBurst >= Impacts.settleSeconds, !takenOver
        {
            // As large as the music that comes back.
            let own = answerBudget.big.power * min(level / max(plan?.loudest ?? 1, 0.1), 1)
            let least = MomentAnswer.leastBack
            shiftScene(
                answer.returned * (least + (1 - least) * own), into: Int(position ?? 0),
                why: "the music comes back", base)
        }
        direction.moment = answer.marker
        guard answer.marker > 0 || answer.resolves else { return }
        let giveWay = heldShare(direction)
        let calmed = isCalmed(direction, beats: CameraCuts.afterBurstBeats, beat: beat)
        let wave = KickWave.size(strength: base.float(.kickWave), kick: 1, giveWay: giveWay)
        if answer.hit > 0 {
            for tune in [Tune.kickThrow, .hitLight] {
                direction.orchestrated[tune] = MomentAnswer.topped(
                    direction.orchestrated[tune], answer.hit, in: tune)
            }
            direction.kick = max(direction.kick, answer.hit)
        }
        if (answer.hitFires || answer.resolves) && !calmed {
            direction.kickWave = max(direction.kickWave, wave * lever)
        }
        if answer.quiet > 0 {
            let still = answer.quiet
            direction.topSpeed = MomentAnswer.scaled(
                direction.topSpeed, 1 - MomentAnswer.quietSpeed * still, in: .topSpeed)
            direction.scaleNoise(1 - MomentAnswer.quietNoise * still)
            direction.kick *= 1 - MomentAnswer.quietKick * still
            direction.light *= 1 - MomentAnswer.quietLight * still
        }
        if answer.fill > 0 {
            direction.snarePart = MomentAnswer.part(direction.snarePart, progress: answer.fill)
            // The fill's own hits throw on their own times in place of its beats: toms heard running,
            // and any drum the map holds there.
            if answer.stutter != 0, !calmed, direction.snareTwist == 0,
                !heardSnare.tomClap.rolling, !hasOwnHit(base, beat: Double(beat))
            {
                direction.snareTwist =
                    answer.stutter
                    * KickWave.size(
                        strength: base.float(.snareTwist), kick: 1, giveWay: giveWay)
                    * heardSnare.spray.scale
            }
        }
        if answer.fake > 0 {
            var held = DropLeadIn()
            held.build = Eased(max(answer.heldBuild * answer.fake - build, 0))
            held.apply(to: &direction, giveWay: giveWay)
            direction.kick *= 1 - MomentAnswer.fakeKick * answer.fake
            direction.light *= 1 - MomentAnswer.fakeLight * answer.fake
        }
    }
}
