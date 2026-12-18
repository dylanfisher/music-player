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

    /// How far a change `x` of the way through its time has eased, 0 to 1: smootherstep with
    /// `slow`, whose slope and curvature are both 0 at the start, so the first frames move
    /// almost nothing; else smoothstep, as before Look Ease.
    static func share(_ x: Float, slow: Bool) -> Float {
        let x = min(max(x, 0), 1)
        return slow ? x * x * x * (x * (6 * x - 15) + 10) : x * x * (3 - 2 * x)
    }
}
