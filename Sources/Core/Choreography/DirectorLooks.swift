import Foundation

/// The director's changes of look, apart so its step stays short.
extension Director {
    /// Changes the look for `reason`, eased over `seconds`, and returns whether it did. With
    /// `hidden`, while a macro-event or a field takeover holds the picture, the look would be
    /// broken as it starts: it waits, and nothing changes, nor the draws. `among` limits a new
    /// formation to those, `outside` keeps the camera out of the flock, and `massed` keeps
    /// the tracer palette from a drop that holds the flock in one mass, and a recall starts
    /// from `recalling` (`LookDirector.change`). It draws from `stream` where given, a
    /// section's own, and leaves the director's draws as they were. A change the director
    /// doesn't cut on purpose, nor N's, lasts at least Look Ease's floor (`LookEase`). While
    /// the audition is on (ADR 0449) or holds a middle (ADR 0448) nothing changes. A `quick`
    /// one keeps the length given, so the style's relay, a long mingle, doesn't take it.
    @discardableResult mutating func changeLook(
        _ reason: LookDirector.Reason, over seconds: Float, base: TuningValues,
        takeover: Bool? = nil, hidden: Bool = false, among: [Formation]? = nil,
        outside: Bool = false, massed: Bool = false, mingle: Bool = false,
        recalling: Look? = nil, stream: SeededRandom? = nil, quick: Bool = false
    ) -> Bool {
        if looks.middle != nil || looks.auditioned || staysThroughSwells(reason, base: base) {
            return false
        }
        let slow = quick || mingle ? nil : slowMingle(reason, base: base)
        let (mingle, length) = (mingle || slow != nil, max(seconds, slow ?? 0))
        var next = picker(looks, measured: character.isMeasured, base: base)
        var draws = stream ?? random
        let relay =
            hidden || quick
            ? nil
            : heldForm(reason, among: among, base: base)
                ?? shapeRelay(reason, among: among, takeover: takeover, base: base)
        let steps = hidden ? nil : cameraOrbsRelay(reason, takeover: takeover, base: base)
        let floored = !quick && (mingle || !LookEase.keepsLength(reason, among: among))
        let seconds = LookEase.comebackLength(
            quick
                ? length
                : changeSeconds(length, reason, among: among, mingle: mingle, base: base),
            // A slow change (`SlowChange`) a burst brings is the comeback's own, and as slow as
            // drawn, as a boundary's is.
            floored: floored,
            comeback: comebackAim > 0.5 && slow == nil && !(mingle && reason == .burst),
            beat: clock.beatSeconds,
            lever: base.float(.lookEase))
        next.change(
            reason, traits: character.traits, fixed: LookFrame.fixedLook(base), over: seconds,
            takeover: takeover ?? (heldBack || arcAnswer.holdsBack || spoken.leads ? false : nil),
            among: among,
            outside: outside, massed: massed, mingle: mingle, recalling: recalling,
            cast: castInUse(base), relay: relay, steps: steps, random: &draws)
        leadMingle(&next, base: base)
        if mingle || next.relayed { shortenMingle(&next) }
        next.floored = floored
        if hidden { return false }
        looks = next
        if stream == nil { random = draws }
        lookBeat = clock.beats
        sinceLook = 0
        noteLook(reason)
        return true
    }

    /// `seconds` for a change for `reason`, as its eases last: a slow body's changes last longer
    /// (plan item 29), and a blend's longer. Out of `changeLook`'s frame, which a debug build
    /// fills (ADR 0288).
    @inline(never) mutating func changeSeconds(
        _ seconds: Float, _ reason: LookDirector.Reason, among: [Formation]?, mingle: Bool,
        base: TuningValues
    ) -> Float {
        var seconds =
            LookEase.keepsLength(reason, among: among)
            ? seconds
            : LookEase.floored(seconds, beat: clock.beatSeconds, lever: lookEase(base))
                * BodyPace(base, shown, bodyWhen.share).lengthens
        seconds = LookBlend.lengthened(
            seconds, reason: reason, mingle: mingle || looks.mingle != nil,
            lever: base.float(.lookBlend), calm: part.mixed(character.traits).calm,
            trackSeconds: trackSeconds, beat: clock.beatSeconds, beats: clock.beats)
        return seconds
    }

    /// A mingle into a look with a cap on its stretch ends with a phrase to spare, the time the
    /// band's change needs, so the stretch can end by its cap (ADR 0275). Out of `changeLook`'s
    /// frame.
    @inline(never) mutating func shortenMingle(_ next: inout LookDirector) {
        if let cap = FreeTime.cap(of: next.look.formation) {
            next.shortenMingle(to: cap - max(phraseSeconds, Float(phraseBeats) * clock.beatSeconds))
        }
    }

    /// Notes the look `looks` has taken for `reason`. Out of `changeLook`'s frame.
    @inline(never) mutating func noteLook(_ reason: LookDirector.Reason) {
        let mingled = looks.mingles ? String(format: ", mingled over %.2f s", looks.seconds) : ""
        let led = looks.spread == nil ? "" : " at most, as the music leads"
        let outside = looks.outsideCast ? ", outside the cast" : ""
        let relayed = looks.relayed ? ", the style's relay" : ""
        note(
            "look: \(looks.look.description)\(mingled)\(led), \(reason.rawValue)\(outside)\(relayed)"
        )
    }

    /// `looks` told what the director knows now for a change: the ambience, whether the
    /// character is `measured`, the mood, the kernels compiled and the track's length.
    mutating func picker(_ looks: LookDirector, measured: Bool, base: TuningValues) -> LookDirector
    {
        var next = looks
        next.ambient = ambience.variety
        next.measured = measured
        next.mood = swarm.frame.mood
        next.steerReady = steerReady
        next.slowStart = lookEase(base) > 0
        next.kept = keptPull(base)
        next.line = lineStrands.leading
        next.leansCuts = base.isOn(.praisedLeanings) && !wasPlanning
        // With the switch off the director is the live one, which knows no length; nor does
        // a partial map (ADR 0427).
        next.trackLength =
            base.isOn(.planFromMap) && plan?.map.partial == false
            ? plan.map { Float($0.map.durationSeconds) } : nil
        return next
    }

    /// Look Ease's lever (ADR 0439).
    func lookEase(_ base: TuningValues) -> Float { base.float(.lookEase) }

    /// Takes the panel's fixed axes over `seconds`, at least Look Ease's floor, where they
    /// differ from the look's; while the audition is on, a key's look, over N's beat
    /// (ADR 0449). Each step, so the ease's curve follows Look Ease at once. A middle the
    /// audition asks for is held in their place (ADR 0448).
    mutating func holdFixedLook(over seconds: Float, base: TuningValues) {
        looks.slowStart = lookEase(base) > 0
        let seconds =
            looks.auditioned
            ? LookEase.handBeats * clock.beatSeconds
            : LookEase.floored(seconds, beat: clock.beatSeconds, lever: lookEase(base))
        if looks.holdMiddle(over: seconds, random: &random) { return }
        if looks.hold(LookFrame.fixedLook(base), over: seconds, random: &random) {
            looks.floored = !looks.auditioned
            note("look: \(looks.look.description), from the panel")
        }
    }

    /// N in the window: the next look, every axis the director picks, over a beat; or
    /// mingled, where the director mingles every phrase's change on this track (ADR 0281).
    package mutating func nextLook(base: TuningValues) {
        let traits = character.traits
        let mingle = mingleSeconds(
            hardCut: TrackCharacter.smooth(traits.hardness, LookDirector.hardCuts),
            beat: clock.beatSeconds, base: base)
        changeLook(
            .hand, over: mingle ?? LookEase.handBeats * clock.beatSeconds, base: base,
            mingle: mingle != nil)
    }

    /// How far the flock is gathered, dimmed and slowed for a drop, 0 to 1.
    var preparation: Float { build.value }

    /// The fast intensity `lullHeld` of the last `lullBeats` beats stayed under.
    func lullLevel() -> Float { Self.ranked(Self.lullHeld - 1, in: beatFast) }
}
