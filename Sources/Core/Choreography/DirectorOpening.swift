/// A track's first look (99v0b), apart so the director's step stays short: picked at once, and
/// aimed again, once, by a map that comes while it still eases (ADR 0300).
extension Director {
    /// The director's looks and draws just before the track's first look, so a map that comes
    /// while the look eases can make the same change again from what the map knows. A class,
    /// so the director holds a reference, not a second `LookDirector`: its steps run near the
    /// edge of a test thread's stack (ADR 0288).
    final class Opening {
        let looks: LookDirector
        let random: SeededRandom
        /// The first look's change, as `LookDirector.changes` counts it.
        let change: Int

        init(looks: LookDirector, random: SeededRandom, change: Int) {
            (self.looks, self.random, self.change) = (looks, random, change)
        }
    }

    /// The track's first look, due at its first step, eased over two bars and more the calmer
    /// `calm` is, picked from the character so far, map or none. Without a map yet, a map
    /// that comes while it eases aims it again (`reaimOpening`); one there from the first step
    /// changes the opening no more than it did before ADR 0300.
    @inline(never) mutating func openTrack(
        planning: Bool, beat: Float, calm: Float, base: TuningValues, event: inout Event?
    ) {
        guard pendingTrackLook else {
            reaimOpening(planning: planning, beat: beat, base: base)
            return
        }
        pendingTrackLook = false
        let before = Opening(looks: looks, random: random, change: looks.changes + 1)
        let trackEase = Float(Self.barBeats) * beat * (2 + calm)
        changeLook(.track, over: trackEase, base: base, takeover: false)
        opening = planning ? nil : before
        event = event ?? .look(looks.look.formation)
    }

    /// The first look aimed again at the map's character, the first step `planning` while it
    /// still eases and no other change has come: the same change made again from the director
    /// as it was before it, with the draws it had, so it is the look the map would have
    /// opened on, and eased into from where the picture is, over the rest of the ease and at
    /// least a beat. Once the ease is done a map changes nothing at once: the director's
    /// cadence takes it up.
    @inline(never) mutating func reaimOpening(planning: Bool, beat: Float, base: TuningValues) {
        guard let opening else { return }
        // In the audition's mode the look is the owner's (ADR 0449).
        guard looks.changes == opening.change, looks.progress < 1, !looks.auditioned else {
            self.opening = nil
            return
        }
        guard planning, let plan else { return }
        self.opening = nil
        var picked = picker(opening.looks, measured: true, base: base)
        var draws = opening.random
        picked.change(
            .track, traits: character.withMap(plan.traits), fixed: LookFrame.fixedLook(base),
            over: looks.seconds, takeover: false, cast: castInUse(base), random: &draws)
        looks.reaim(at: picked, shortest: beat, random: &draws)
        note("first look aimed at the map: \(looks.look.description)")
    }
}
