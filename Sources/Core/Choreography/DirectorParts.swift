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

    /// Steps the field takeover (ADR 0257) and writes its frame to `direction`. None starts,
    /// and none shakes on its bars, while the cadence holds; a macro-event takes its chance.
    mutating func stepField(
        _ direction: inout Direction, began: Bool, kicked: Bool, beat: Float, dt: Float,
        base: TuningValues
    ) {
        let excited = field.step(
            FieldTakeover.Moment(
                beatBegan: began, beats: clock.beats, phraseBeats: phraseBeats, beatSeconds: beat,
                kicked: kicked, calm: shown.calm, drive: drive, hardness: shown.hardness,
                isIdle: isIdle, blocked: holdsCadence(direction) || holdsShape, dt: dt),
            chance: macro.isActive ? 0 : orchestrator.current(base: base).fieldTakeovers,
            excitement: base.float(.fieldExcitement))
        if let text = excited.note { note(text) }
        direction.field = excited.frame
    }
}
