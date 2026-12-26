import Analysis

/// The early sketch (ADR 0529): what a partial map still says past where the director plans from
/// it. Its sections and events stop at the cover, but the kind of music and the range of its
/// intensity so far are a better guess for the next bars than a live measure starting over, and
/// the beat clock counts on from the plan's beats, so the phrases to move on go on too. A longer
/// map takes over as it always does (ADR 0427).
extension SongPlan {
    /// How long past the cover the sketch stands: longer than a slow link takes to hand on the
    /// next partial map. A fetch that stopped leaves the live director after it.
    static let sketchSeconds = 30.0

    /// Whether `seconds` is past what a partial map covers and within its sketch.
    func sketches(_ seconds: Double) -> Bool {
        !covers(seconds)
            && seconds < map.durationSeconds - Self.partialMarginSeconds + Self.sketchSeconds
    }
}

extension Director {
    /// The map's intensity at `position` where the plan knows the music, `planning` from it or in
    /// its sketch; nil where it is measured live.
    func knownIntensity(
        _ position: Double?, _ planning: Bool, _ base: TuningValues
    ) -> Intensity.Mapped? {
        knows(position, planning, base) ? position.flatMap { plan?.intensity(at: $0) } : nil
    }

    /// The map's traits, where `knownIntensity` gives its intensity.
    func knownTraits(
        _ position: Double?, _ planning: Bool, _ base: TuningValues
    ) -> TrackCharacter.Traits? {
        knows(position, planning, base) ? plan.map { spoken.spoken($0.traits) } : nil
    }

    private func knows(_ position: Double?, _ planning: Bool, _ base: TuningValues) -> Bool {
        planning || base.isOn(.planFromMap) && position.map { plan?.sketches($0) } == true
    }
}
