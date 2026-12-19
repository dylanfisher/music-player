/// How a change of look eases (ADR 0439). Measured on the corpus, a section's change at
/// 120 BPM eased over 2 s and a hard track's over 1 s, on a smoothstep: half of the new look
/// was in by half the ease, so the picture moved most in its first half second, which read as
/// a cut (the owner, on "Kaikki Hyvin" at 3:21). With Look Ease on, a change lasts at least
/// `leastSeconds` and `leastBeats`, scaled by the lever, and eases on `share`, which leaves
/// the old look nearly whole for its first fifth. The director's own cuts keep their length:
/// a burst, a drop's move and a drop's zoom gathering onto its dense look; so does N, the
/// owner's own change (`keepsLength`).
enum LookEase {
    /// The least a change of look lasts at Look Ease 1, in seconds and in beats, whichever is
    /// longer: a calm track's own ease of two bars, which the owner hadn't called fast.
    static let leastSeconds: Float = 3
    static let leastBeats: Float = 8
    /// The beats a change the owner asks for by a key lasts, unfloored: N's, and in the
    /// audition a roll's, a step's and a recall's (ADR 0449). The fastest eased change of look
    /// the director has; its cuts on a hard track's phrases are floored, and a burst's lasts
    /// Burst Scatter Time, 3 s at its default.
    static let handBeats: Float = 1

    /// Whether a change for `reason` keeps the length its caller gives: one the director cuts
    /// on purpose, a burst, which a drop's move or a live burst brings, and a gather onto the
    /// forms a drop's zoom names (`among`); and N in the window, where the owner asked for it.
    static func keepsLength(_ reason: LookDirector.Reason, among: [Formation]?) -> Bool {
        reason == .burst || reason == .hand || reason == .gather && among != nil
    }

    /// `seconds` with the floor at Look Ease `lever` for a beat of `beat` seconds; at 0 the
    /// length as given.
    static func floored(_ seconds: Float, beat: Float, lever: Float) -> Float {
        max(seconds, lever * max(leastSeconds, leastBeats * beat))
    }

    /// The most a change easing in `looks` lasts each frame a comeback runs, for a beat of
    /// `beat` seconds: its two beats; nil, its own length, for a change that took Look Ease's
    /// floor, whose length the comeback set as it started (`comebackLength`), so it eases once
    /// at one pace and never under the floor. At Look Ease 0, two beats for every change.
    static func comebackCap(_ looks: LookDirector, _ beat: Float, _ base: TuningValues)
        -> Float?
    {
        base.float(.lookEase) > 0 && looks.floored ? nil : Director.comebackLookBeats * beat
    }

    /// `seconds` for a change starting while a comeback runs (`comeback`): with Look Ease
    /// over 0, a floored change shortens to the floor and no further; else as given.
    static func comebackLength(
        _ seconds: Float, floored: Bool, comeback: Bool, beat: Float, lever: Float
    ) -> Float {
        guard lever > 0, floored, comeback else { return seconds }
        return min(seconds, Self.floored(0, beat: beat, lever: lever))
    }

    /// How far a change `x` of the way through its time has eased, 0 to 1: smootherstep with
    /// `slow`, whose slope and curvature are both 0 at the start, so the first frames move
    /// almost nothing; else smoothstep, as before Look Ease.
    static func share(_ x: Float, slow: Bool) -> Float {
        let x = min(max(x, 0), 1)
        return slow ? x * x * x * (x * (6 * x - 15) + 10) : x * x * (3 - 2 * x)
    }
}

extension LookEase {
    /// How far through its time a change is when it has eased `share`: `share(_:slow:)`
    /// undone, to within a millionth, for a change held at a share that runs on (ADR 0448).
    static func progress(at share: Float, slow: Bool) -> Float {
        var (low, high): (Float, Float) = (0, 1)
        for _ in 0..<24 {
            let middle = (low + high) / 2
            if Self.share(middle, slow: slow) < share { low = middle } else { high = middle }
        }
        return (low + high) / 2
    }
}
