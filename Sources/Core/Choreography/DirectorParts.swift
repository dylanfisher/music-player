import Analysis
import Foundation

extension Director {
    /// A return (ADR 0248): the lull, what `lullHeld` of the last `lullBeats` beats' fast
    /// intensity stayed under, at least `lullDepth` under it now, and `returnJump` risen over
    /// the last `returnBeats`, not in a track's first `lullSeconds`, while its range is still
    /// being found. On the owner's tracks
    /// this is the hard reference track's kick back after its breakdown and the swelling one's returns from
    /// its valleys, and not a slow swell or a dip of a few seconds.
    static let lullBeats = 32
    static let lullHeld = 24
    static let lullDepth: Float = 0.2
    static let returnBeats = 4
    static let returnJump: Float = 0.2
    static let lullSeconds: Float = 30
    /// With the song's map (ADR 0249): a planned drop's burst where the genre is known for
    /// its drops is this much larger and cuts to its new look in a beat; the kick before the
    /// section the strongest material is held for is this share of its weight; a long
    /// section changes look on a phrase's downbeat after between `slowestLook` and
    /// `fastestLook` seconds, by the pace, and a calm track's never does.
    static let dropLedBurst: Float = 1.4
    static let heldKick: Float = 0.8
    static let slowestLook: Float = 120
    static let fastestLook: Float = 30
    /// A swell rises over `swellRiseSeconds` and fades over `swellSeconds`; at its full size
    /// it widens the spread by `swellSpread` and raises the light and top speed by the stops.
    static let swellRiseSeconds: Float = 1
    static let swellSeconds: Float = 6
    static let swellSpread: Float = 0.3
    static let swellLight: Float = 0.8
    static let swellSpeed: Float = 0.5
    /// Over a faded ending the top speed falls by up to this share, the light by up to this
    /// many stops, and the spread widens by up to this much.
    static let windDownSpeed: Float = 0.5
    static let windDownLight: Float = 1
    static let windDownSpread: Float = 0.3
    /// A look's spin past which the orbs' spin holds the flock together, the vortex's 2.2, so
    /// a phrase flips the flow rather than the spin.
    static let spinHeld: Float = 1.8

    /// The phrase event to fire for `kind` in a look of `spin`: a look the orbs' spin holds,
    /// the vortex, fell into the orbs while its orbit turned around, clumping each time it
    /// re-formed, so it flips its flow instead (ADR 0257).
    package static func held(_ kind: PhraseEvent, spin: Float) -> PhraseEvent {
        kind == .spinFlip && spin > spinHeld ? .flowFlip : kind
    }

    /// The spin a phrase's event is held against: the shape's, partway through a change, or
    /// the look's it changes to, whichever is larger, so a vortex that comes in on the
    /// phrase's own downbeat is already held.
    static func phraseSpin(_ looks: LookDirector) -> Float {
        max(looks.shape.spin, LookShape.of(looks.look).spin)
    }
}

extension Director {
    /// The value of `rank`, counted from 0 at the lowest, in `values`. By counting, since
    /// sorting a copy would allocate on the draw path.
    static func ranked(_ rank: Int, in values: [Float]) -> Float {
        for candidate in values {
            var below = 0
            var equal = 0
            for value in values {
                if value < candidate { below += 1 } else if value == candidate { equal += 1 }
            }
            if below <= rank && rank < below + equal { return candidate }
        }
        preconditionFailure("no value of rank \(rank) in \(values.count)")
    }

    /// A value that follows its target by a share each step.
    package struct Eased {
        package var value: Float
        package var target: Float

        package init(_ value: Float) {
            self.value = value
            target = value
        }

        package mutating func step(_ share: Float) { value += (target - value) * share }
    }

    /// The drifted values as shown. Each is the sum or product of the drift, a look's
    /// multiplier, a phrase's jump and the dynamics, which together can move faster than
    /// `fastestSpans`: at the drift's deepest and fastest, a vortex's spin of 2.2 carries
    /// Rotation past it. A value that would move faster eases into that pace rather than
    /// stopping at it. With no drift nothing is paced, so a drift depth of 0 leaves every value
    /// as the looks, jumps and dynamics give it.
    struct Paced {
        static let tunes: [Tune] = [
            .spread, .topSpeed, .pathSpeed, .orbAttraction, .orbSpin, .flowStrength, .flowScale,
            .streakFrames, .cameraDistance, .fieldOfView, .orbitSpeed, .hueBand, .hueStep,
            .saturation, .baseHue, .forceScale,
        ]
        /// The values the comeback moves faster (ADR 0247).
        static let comebackValues: Set<Tune> = [.topSpeed, .spread]

        var shown = SIMD16<Float>()
        var started = false
        var sinceComeback = Float.infinity

        /// Paces `direction`'s drifted values from what was shown, `dt` on, when `drifting`.
        mutating func pace(_ direction: inout Direction, dt: Float, drifting: Bool) {
            switch direction.event {
            case .entrance?, .cue(.drop)?, .burst?: sinceComeback = 0
            default: sinceComeback += dt
            }
            for (index, tune) in Self.tunes.enumerated() {
                let target = direction.value(of: tune)!
                guard started, drifting else {
                    shown[index] = target
                    continue
                }
                let span = Float(tune.range.upperBound - tune.range.lowerBound)
                let fast = Self.comebackValues.contains(tune) && sinceComeback < comebackWindow
                // A twentieth under the pace, so a value held at it stays under after rounding.
                let most = 0.95 * (fast ? comebackSpans : fastestSpans) * span * dt
                var gap = target - shown[index]
                // The hue goes around the wheel.
                if tune == .baseHue { gap -= gap.rounded() }
                let step = Self.eased(gap, most: most)
                // A whole step lands on the target itself, not on a sum that rounds off it.
                var next = target
                if step != gap {
                    next = shown[index] + step
                    if tune == .baseHue { next -= next.rounded(.down) }
                }
                shown[index] = next
                Self.set(tune, next, in: &direction)
            }
            started = true
        }

        private static func set(_ tune: Tune, _ value: Float, in direction: inout Direction) {
            switch tune {
            case .spread: direction.spread = value
            case .topSpeed: direction.topSpeed = value
            case .forceScale: direction.forceScale = value
            case .pathSpeed: direction.pathSpeed = value
            case .orbAttraction: direction.orbAttraction = value
            case .orbSpin: direction.orbSpin = value
            case .flowStrength: direction.flowStrength = value
            case .flowScale: direction.flowScale = value
            case .streakFrames: direction.streakFrames = value
            case .cameraDistance: direction.cameraDistance = value
            case .fieldOfView: direction.fieldOfView = value
            case .orbitSpeed: direction.orbitSpeed = value
            case .hueBand: direction.hueBand = value
            case .hueStep: direction.hueStep = value
            case .saturation: direction.saturation = value
            case .baseHue: direction.baseHue = value
            default: preconditionFailure("\(tune) isn't paced")
            }
        }

        /// A step toward `gap`: all of it up to three quarters of `most`, and past that a
        /// share that bends smoothly toward `most` and never reaches it, so a value held back
        /// has no corner where it is held.
        static func eased(_ gap: Float, most: Float) -> Float {
            let knee = 0.75 * most
            let size = abs(gap)
            guard size > knee else { return gap }
            let step = knee + (most - knee) * tanh((size - knee) / (most - knee))
            return gap < 0 ? -step : step
        }
    }
}

extension Director {
    /// Rule 8: whether something new holds off now, on a burst or comet in `direction`, within
    /// `CameraCuts.afterBurstBeats` of a burst, or while the flock gathers for a planned event,
    /// the moments a camera cut waits out too.
    func holdsCadence(_ direction: Direction) -> Bool {
        direction.burst > 0 || direction.comet > 0
            || sinceBurst < CameraCuts.afterBurstBeats * clock.beatSeconds
            || build.value >= CameraCuts.preparing
    }

    /// Whether a big accent may strike chain lightning (ADR 0258): not in calm music, which
    /// the strike was never meant for (rule 6), nor when the cadence holds (rule 8). A drop's
    /// strike belongs on its burst and isn't asked.
    package func lightsAccents(_ direction: Direction) -> Bool {
        shown.calm < LookDirector.calmLooks && !holdsCadence(direction)
    }

    /// Whether a hard form (`Formation.hard`) stands in music that isn't calm, the track's and
    /// the part's, where Praised Leanings lean toward it (ADR 0502's amendment).
    func leansHard(_ base: TuningValues) -> Bool {
        base.isOn(.praisedLeanings) && Formation.hard.contains(looks.look.formation)
            && max(character.traits.calm, shown.calm) < LookDirector.calmLooks
    }

    /// Steps the field takeover (ADR 0257) and a hard look's order (`LookOrder`), and writes the
    /// field's frame to `direction`. None starts,
    /// and none shakes on its bars, while the cadence holds; a macro-event, and the audition's
    /// mode (ADR 0449), take its chance.
    mutating func stepField(
        _ direction: inout Direction, began: Bool, phrase: Bool?, kicked: Bool, beat: Float,
        dt: Float, base: TuningValues
    ) {
        let excited = field.step(
            FieldTakeover.Moment(
                beatBegan: began, beats: clock.beats, phraseBeats: phraseBeats, beatSeconds: beat,
                kicked: kicked, calm: shown.calm, drive: drive, hardness: shown.hardness,
                isIdle: isIdle, blocked: holdsCadence(direction) || holdsLook, dt: dt,
                phraseDownbeat: phrase, hardForm: leansHard(base),
                struck: impacts.struck),
            chance: macro.isActive || looks.auditioned
                ? 0
                : orchestrator.current(base: base).fieldTakeovers * answerBudget.quiet.rare
                    * (1 - base.float(.drumPresence) * answerBudget.drumsLead),
            excitement: base.float(.fieldExcitement))
        if let text = excited.note { note(text) }
        direction.field = excited.frame
        // The other leaning of a hard form, before the swarm's step reads it.
        swarm.order.step(
            changes: looks.changes, seed: trackSeed, leans: leansHard(base), beat: beat, dt: dt)
        swarm.tearing = base.float(.filamentTear)
    }

    /// The whole track's hardness, the map's with one at `position`, since a quiet part's own
    /// reads soft (ADR 0461); 0 until the track has been heard.
    private func trackHardness(at position: Double?) -> Float {
        if position != nil, let plan { return plan.traits.hardness }
        return character.isMeasured ? character.traits.hardness : 0
    }

    /// Steps the camera's cuts (ADR 0250, 0316) on the shown formation and the beat the clock
    /// expects, and writes their frame to `direction`, the leads its patterns lock to as
    /// last heard (ADR 0365), the seconds `toDrop` the planned drop a build prepares for,
    /// whether the music rests, whether the track is in its opening and whether the look shown
    /// has a hard edge, for a stay after a run of cuts (ADR 0428).
    /// Out of `step`'s frame, whose stack a debug build fills.
    @inline(never)
    mutating func stepCuts(
        _ direction: inout Direction, dt: Float, began: Bool, downbeat: Bool, sectionStart: Bool,
        beat: Float, base: TuningValues, position: Double?, toDrop: Double?, resting: Bool
    ) {
        // The camera's plan where the track has a map and the director plans from it.
        let leanings = base.float(.praisedLeanings) > 0
        let camera = position.flatMap { _ in leanings ? plan?.camera : plan?.evenCamera }
        let riff = trackers.riff
        let counted = !riff.inSeconds
        let backbeat = position.flatMap { position in
            plan?.phrases(at: position)?.backbeat(
                at: position, beatSeconds: beat, stride: CameraPattern.Count.stride(beat))
        }
        let leads = CameraCuts.Leads(
            kick: trackers.pattern.fourOnTheFloorConfidence / DrumTracker.kickTrust,
            barBeat: backbeat?.beat, downbeat: backbeat?.confidence ?? 0,
            riff: counted ? riff.figureConfidence : 0,
            riffBeats: max(riff.changeBeats, riff.figureBeats),
            riffChanged: counted && riff.changed, toDrop: toDrop.map { Float($0) / beat },
            resting: resting)
        let moment = CameraCuts.Moment(
            beatBegan: began, barLine: began && clock.beats % Self.barBeats == 0,
            downbeat: downbeat, sectionStart: sectionStart,
            burst: direction.burst > 0 || direction.comet > 0,
            beatsSinceBurst: sinceBurst / beat, preparation: build.value,
            holding: holdsLook || cuts.explore.holding,
            // The tier follows the part's hardness, not the whole track's (ADR 0458), or a
            // dense break's (ADR 0489).
            hardness: partHardness(at: position),
            calm: shown.calm,
            formation: looks.look.formation, axis: looks.geometry.axis,
            beatSeconds: beat, turnCeiling: direction.orchestrated.cameraTurnCeiling,
            rollCeiling: direction.orchestrated.cameraRollCeiling,
            pace: direction.orchestrated.cameraPace
                * BodyPace(base, shown, bodyWhen.share).lengthens,
            toPreparation: position.flatMap {
                plan?.secondsToPreparation(at: $0, leadBeats: base.float(.planLead))
            }, beats: clock.beats,
            phraseBeats: phraseBeats,
            planned: position.flatMap { position in
                camera?.pick(
                    at: position, phraseSeconds: Double(phraseBeats) * Double(beat),
                    remembering: base.float(.cameraExplore) > 0)
            }, pull: camera?.pull(wind: scoreFollow.wind.value) ?? 0,
            sizes: leanings ? CameraShot.cutSizes : CameraShot.evenSizes, leads: leads,
            assembling: looks.mingle != nil && base.float(.lookBlend) > 0,
            travels: !macro.isActive && !field.isActive && !ikebana.holds
                && cuts.rare.seen.wide == 0,
            swings: !macro.isActive && !field.isActive && cuts.rare.seen.wide == 0,
            passes: cuts.rare.seen.reaches >= CameraRare.passReaches
                && looks.shape.inside < 0.3
                && CameraFloor.placeable(direction.look.shape, organic: direction.shapeOrganic)
                    > 0.9,
            toBuild: position.flatMap {
                plan?.secondsToAnyPreparation(at: $0, leadBeats: base.float(.planLead))
            },
            opening: OpeningMoves.left(at: position, plan: plan), breakStep: cameraBreakStep,
            nearBreakTop: nearBreakTop(at: position, lead: base.float(.planLead)),
            edge: holdsLook || looks.mingle != nil ? nil : CameraStay.hasEdge(looks.look),
            hold: direction.look.shape.formed
                * max(
                    base.float(.formClarity)
                        * ShapeOrganic.hardHold(
                            hardness: trackHardness(at: position), intensity: intensity.value),
                    shapes.organic.hardView.whole)
        ).expecting(clock, dt: dt)
        let energy = PartReading(plan: plan, position: position, live: intensity.value).energy
        // A track opens on its first look's own way, and the course has it from there.
        let settled = cuts.tierSeconds >= CameraCuts.settleSeconds
        cuts.course.share = settled ? min(base.float(.cameraExplore), 1) : 0
        cuts.course.energy = energy
        // With no map the live energy trails a break, whose own density says it then.
        let dense =
            position == nil
            ? TrackCharacter.smooth(breaks.measured, BreakIntensity.thresholds) : 0
        cuts.course.wild = CameraCourse.wild(energy, solo: max(breaks.solo, dense))
        let loops = base.float(.loopCuts)
        cuts.loop.orbited += base.isOn(.cameraOrbit) ? dt * direction.orbitSpeed : 0
        cuts.loop.heard = position.flatMap { position in
            guard loops > 0, let read = plan?.map.deep?.loops else { return nil }
            var draw = LoopDraw(loops: read, seed: cuts.seed)
            bringBack(&draw, base)
            return LoopCuts.Heard(draw: draw, seconds: position, share: loops)
        }
        cuts.course.pull = cuts.loop.hold
        (cuts.micro.share, cuts.arcs.share) = (base.float(.microCuts), base.float(.cameraArcs))
        cuts.rare.isOn = base.float(.cameraExplore) > 0
        cuts.explore.step(
            dt: dt, moment: moment,
            tier: ikebana.holds || cuts.rare.holds || cuts.loop.isOn || cuts.arcs.isOn
                ? nil : cuts.tier,
            depth: base.float(.cameraExplore),
            lean: CameraExplore.lean(
                pace: shown.pace, calm: shown.calm, partEnergy: energy,
                leanings: base.float(.praisedLeanings)))
        direction.camera = cuts.explore.applied(
            to: cuts.step(dt: dt, moment: moment, rate: base.float(.cameraCuts)))
        // The lens's wander lets go with the push: narrowed, it magnifies the figure as well.
        if cuts.still > 0 {
            direction.fieldOfView += (base.float(.fieldOfView) - direction.fieldOfView) * cuts.still
        }
        if let started = cuts.started { note(CameraCuts.startedNote + started.rawValue) }
        if let bars = cuts.loop.began { note(LoopCuts.note + "\(bars)") }
        if cuts.micro.began { note(MicroCuts.note) }
        if let chain = cuts.arcs.ended {
            note(CameraArcs.note + String(format: "%d, turned %.1f", chain.arcs, chain.turned))
        }
        if let ended = cuts.stay.ended { note(CameraStay.note + String(format: "%.1f s", ended)) }
        if let kind = cuts.rareStarted { note(CameraRare.note + "\(kind)") }
        if let recall = cuts.memory.brought { note(CameraMemory.note + recall.rawValue) }
        if cuts.riffTurned { note(CameraCuts.riffNote) }
    }
}
