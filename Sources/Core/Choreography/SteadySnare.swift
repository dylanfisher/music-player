import Analysis

/// Steady snare: in a punchy, sparse drum passage every snare heard answers, at least at a plain
/// size. The owner, on "9 Samurai" at 0:14.7: "most do, then a few are skipped. its better to be
/// consistent and hit on all of them". A snare is otherwise sized by the director's kick, which
/// follows the mix, and one the tracker reports with a clap only lights the form's edges.
///
/// By degree: the drums heard, a part with little else, a hard track that isn't calm, and more of
/// the part counts as sparse as the next section nears. The calm after a burst or comet (rule 8)
/// and whatever holds the flock still hold the snare back. Values in, values out.
struct SteadySnare {
    /// The least throw, a share of Snare Twist, where the passage counts wholly.
    static let size: Float = 0.5
    /// The part's energy over which it stops counting as sparse.
    static let sparse: ClosedRange<Float> = 0.35...0.6
    /// The track's hardness over which it counts as hard.
    static let hard: ClosedRange<Float> = 0.35...0.6
    /// The bars before the next section over which it nears, and how much more energy still
    /// counts as sparse once it has.
    static let nearBars: ClosedRange<Float> = 4...12
    static let nearer: Float = 0.15

    /// This step's snare, its sense (`HeardSnare.step`), nil for none, and the part of the body
    /// it takes.
    var sense: Float?
    var part = SnareParts.Part.whole

    /// How far the passage counts, 0 to 1: drums `heard`, the part's `energy`, `barsLeft` to the
    /// next section, the track's `hardness` and `calm`.
    static func degree(
        heard: Float, energy: Float, barsLeft: Float, hardness: Float, calm: Float
    ) -> Float {
        let nearing = 1 - TrackCharacter.smooth(barsLeft, nearBars)
        return heard * (1 - TrackCharacter.smooth(energy - nearer * nearing, sparse))
            * TrackCharacter.smooth(hardness, hard)
            * (1 - TrackCharacter.smooth(calm, BigHits.calms))
    }
}

extension Director {
    /// Raises this step's snare, or clap, on `direction` to the passage's plain size, at the
    /// map's `position`, nil with none. After every stage that gives a snare way.
    @inline(never) mutating func stepSteadySnare(
        _ direction: inout Direction, at position: Double?, _ base: TuningValues
    ) {
        let lever = base.float(.steadySnare)
        let clapped = heardSnare.tomClap.clap > 0
        // A snare just after a clap was answered as the clap.
        let snared = heardSnare.steady.sense != nil && !heardSnare.tomClap.hushesSnare
        let beat = clock.beatSeconds
        guard lever > 0, snared || clapped,
            !isCalmed(direction, beats: CameraCuts.afterBurstBeats, beat: beat)
        else { return }
        let left = position.flatMap { at in
            plan.map { Float($0.map.sections[$0.map.section(at: at)].endSeconds - at) }
        }
        let degree =
            lever
            * SteadySnare.degree(
                heard: heardKick.presence.heard,
                energy: PartReading(plan: plan, position: position, live: intensity.value).energy,
                barsLeft: left.map { $0 / (Float(Self.barBeats) * beat) } ?? .infinity,
                hardness: character.traits.hardness,
                calm: max(shown.calm, character.traits.calm))
        let held = impacts.isRunning ? Self.slamHeld * impacts.amount : 0
        let least =
            SteadySnare.size * base.float(.snareTwist) * degree * (1 - min(heldShare(direction), 1))
            * piano.lead.left * (1 - held) * (1 - Detonation.held * direction.detonation.amount)
        guard abs(direction.snareTwist) < least else { return }
        let sense: Float =
            direction.snareTwist == 0
            ? heardSnare.steady.sense ?? 1 : direction.snareTwist < 0 ? -1 : 1
        direction.snareTwist = sense * least
        // A clap's part only lights the form's edges, which reads as a snare skipped.
        if clapped, degree > 0.5 { direction.snarePart = heardSnare.steady.part }
    }
}
