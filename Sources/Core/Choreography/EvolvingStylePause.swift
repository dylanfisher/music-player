import Analysis

/// The evolving style while playback is paused (plan item 25, ADR 0455). A paused track
/// begins no phrase, so the genome would hold; instead it drifts on its own clock: a mutation
/// step each `PausedDrift.stepSeconds`, eased over as long, drawn as a quiet phrase's step is,
/// with the sharpness floor and the homes as they stood at the pause. Values only: no
/// formation relay and no palette while paused. The drift has a random of its own, seeded
/// from the play's seed and the pause, and leaves the style's genome, random, recent genomes
/// and section memory alone, so on resume the evolution goes on as if there had been no
/// pause, once the drift's genome has eased back to it (`Snap`).
struct PausedDrift {
    /// The seconds between two steps while paused, each eased over as long: slow to medium
    /// slow, as the owner asked. A proposal, for the owner to overrule.
    static let stepSeconds: Float = 12

    /// The play's seed the drift began under; a new track's starts it again.
    let seed: UInt32
    private var random: SeededRandom
    private(set) var from: LookGenes
    private(set) var to: LookGenes
    private var startedAt: Float
    private var recent: [LookGenes]
    private var away: Int
    private let homes: [LookGenes]
    private let floor: Double
    private let aim: Double

    /// A drift from `genome`, on screen at the director's `seconds`, under the play's `seed`,
    /// after the style's `recent` genomes and `away` count, toward `homes`, at the music's
    /// `sharpness`. Its first step is taken at once.
    init(
        from genome: LookGenes, seconds: Float, seed: UInt32, recent: [LookGenes], away: Int,
        homes: [LookGenes], sharpness: Float
    ) {
        self.seed = seed
        // The pause's own stream: the play's seed mixed with the moment of the pause.
        random = SeededRandom(
            seed: (seed ^ UInt32(truncatingIfNeeded: Int(seconds * 1000))) &* 0x9E37_79B1)
        (from, to, startedAt) = (genome, genome, seconds - Self.stepSeconds)
        (self.recent, self.away, self.homes) = (recent, away, homes)
        floor = EvolvingStyle.floor(sharpness: sharpness)
        aim = EvolvingStyle.aim(sharpness: sharpness, kind: nil)
    }

    /// The drift's genome at the director's `seconds`.
    func shown(at seconds: Float) -> LookGenes {
        let share = Double(LookEase.share((seconds - startedAt) / Self.stepSeconds, slow: true))
        return share >= 1 ? to : LookGenes.between(from, to, share: share)
    }

    /// Takes a step once the last has eased in: a quiet phrase's, never a drop's.
    mutating func advance(at seconds: Float) {
        guard seconds - startedAt >= Self.stepSeconds else { return }
        let next =
            EvolvingStyle.mutation(
                of: to, recent: recent, away: &away, homes: homes, floor: floor, aim: aim,
                step: EvolvingStyle.stepSize(energy: 0), drop: false, random: &random) ?? to
        (from, to, startedAt) = (to, next, seconds)
        recent = Array((recent + [next]).suffix(EvolvingStyle.remembered))
    }
}

extension EvolvingStyle {
    /// The ease from the drift's genome back to the style's once playback resumes.
    struct Snap {
        /// The seconds the snap takes for each whole band the furthest gene has to go, so no
        /// value moves more than about half a band a second at the ease's steepest.
        static let perBand: Float = 4

        var from: LookGenes
        var startedAt: Float
        var length: Float
    }

    /// The genome on screen at the director's `seconds`: the drift's while paused, then the
    /// style's, eased to from the drift's over the snap; nil before the first phrase.
    func onScreen(at seconds: Float) -> LookGenes? {
        if let drift { return drift.shown(at: seconds) }
        guard let genome = shown(at: seconds) else { return nil }
        guard let snap, seconds - snap.startedAt < snap.length else { return genome }
        let share = Double(LookEase.share((seconds - snap.startedAt) / snap.length, slow: true))
        return LookGenes.between(snap.from, genome, share: share)
    }

    /// Ends the drift at `seconds`, easing back to the style's genome over `least` seconds or
    /// longer, as `Snap.perBand` asks for the furthest gene.
    mutating func endDrift(at seconds: Float, least: Float) {
        guard let drift else { return }
        let from = drift.shown(at: seconds)
        self.drift = nil
        guard let genome = shown(at: seconds) else { return }
        let gap =
            Tune.genes.filter { !Tune.lookAxes.contains($0) }.map {
                abs(Self.place(from[$0], of: $0) - Self.place(genome[$0], of: $0))
            }.max() ?? 0
        snap = Snap(from: from, startedAt: seconds, length: max(least, Float(gap) * Snap.perBand))
    }
}

extension Director {
    /// Hears each frame, before `evolvedNumbers(over:)` and `step`, whether playback is
    /// `paused`, with the values `base` the genome is laid over (ADR 0455). Paused, at
    /// Evolving Style over 0 and out of the audition, the genome drifts; a new track while
    /// paused starts the drift again from the genome on screen, with its homes. Otherwise a
    /// drift ends, easing back over the audition's key ease, N's beat (`LookEase.handBeats`),
    /// or longer where a gene has far to go. A seek while paused changes nothing here: the
    /// style's own state waits as it was. Out of line, so the renderer's frame stays small.
    @inline(never) package mutating func followPlayback(paused: Bool, base: TuningValues) {
        style.paused = paused
        let weight = Double(base.float(.evolvingStyle))
        if paused, weight > 0, !looks.auditioned {
            if style.drift?.seed != trackSeed { startDrift(base: base) }
            style.drift?.advance(at: seconds)
        } else {
            style.endDrift(at: seconds, least: LookEase.handBeats * clock.beatSeconds)
        }
        let shows =
            style.drift != nil || style.snap.map { seconds - $0.startedAt < $0.length } == true
        style.underneath =
            shows && weight > 0 && !looks.auditioned
            ? style.shown(at: seconds).map { Self.laid($0, over: base, weight: weight) } : nil
    }

    /// The orchestrator's step: on the values with the style's own genome while the drift or
    /// the snap shows, so its wanderers' state is a run's with no pause, then read over
    /// `base`, which the drift moves. Out of line, so `step`'s frame stays small.
    @inline(never) mutating func orchestrate(
        base: TuningValues, moment: ParameterOrchestrator.Moment
    ) -> ParameterOrchestrator.Values {
        let moment = arcAnswer.leant(moment)
        guard let underneath = style.underneath else {
            return orchestrator.step(base: base, moment: moment)
        }
        _ = orchestrator.step(base: underneath, moment: moment)
        return orchestrator.current(base: base)
    }

    /// Starts the drift from the genome on screen, none before the first phrase, with the
    /// homes and the sharpness of the music as they are now.
    @inline(never) private mutating func startDrift(base: TuningValues) {
        guard let genome = style.onScreen(at: seconds) else { return }
        let start = LookGenes.of(base, look: looks.look)
        let homes = promotedNear().map { home in
            home.numbers.reduce(start) { $0.with($1.key, $1.value) }
        }
        let sharpness = FocalShell.sharpness(
            hardness: shown.hardness, calm: shown.calm,
            onsets: intensity.onsetRate * clock.beatSeconds)
        style.drift = PausedDrift(
            from: genome, seconds: seconds, seed: trackSeed, recent: style.recent,
            away: style.away, homes: homes, sharpness: sharpness)
    }
}
