import Analysis

/// Melody to color (ADR 0250): the analysis's melody, by harmonic-summation salience (ADR
/// 0261), gives the note, its pitch class, and the confidence, so a drone, which the tracker
/// gives no confidence, never leads. The note, eased so a run glides, is a hue for the melody
/// palette's saturated streaks and tracers. The palette is in play only
/// sometimes: once the confidence has held high for `enterSeconds`, no sooner after the last
/// time than the rate allows, and it is left once the confidence has stayed low for
/// `leaveSeconds` or it has been in play for `longestSeconds`. Values in, values out.
package struct Melody {
    /// How a note's pitch class goes around the hue wheel.
    package enum Order: String, TuneChoice {
        /// Each semitone a twelfth of the wheel on: a run up the scale turns the hue slowly.
        case chromatic
        /// Each fifth a twelfth on, so notes a fifth apart, which sound close, are close in hue
        /// and a semitone is far.
        case fifths

        package var label: String { rawValue.capitalized }
    }

    /// What `step` asks of the director.
    package enum Change: Equatable {
        case enter, leave
    }

    /// The strongest class's share over the others' mean from which the confidence rises,
    /// and at which it is whole: noise reads about 1.5 to 2.5, a held note far over 6.
    static let standsOut: ClosedRange<Float> = 2.5...6
    /// How fast the confidence follows, and how fast the hue glides to a new note.
    static let confidenceSeconds: Float = 0.5
    static let glideSeconds: Float = 0.3
    /// The confidence over which a note counts as clear, and under which it doesn't.
    package static let clear: Float = 0.5
    static let unclear: Float = 0.3
    static let enterSeconds: Float = 4
    static let leaveSeconds: Float = 2
    static let longestSeconds: Float = 60
    /// The hue's ease follows a new note only this clear, so noise leaves it where it was.
    static let followed: Float = 0.2

    /// The melody's pitch class now, 0 for C to 11 for B, nil with nothing heard.
    package private(set) var note: Int?
    /// The melody's pitch now as a fractional MIDI key, 0 with nothing heard.
    package private(set) var key: Float = 0
    /// 0 to 1, eased.
    package private(set) var confidence: Float = 0
    /// The hue, 0 to 1 around the wheel, eased toward the note's.
    private(set) var hue: Float = 0
    private var clearFor: Float = 0
    private var unclearFor: Float = 0
    private var usedFor: Float = 0
    private var sinceEntered = Float.infinity

    /// The note's hue in `order`, 0 to 1.
    static func hue(of note: Int, order: Order) -> Float {
        Float(order == .fifths ? note * 7 % 12 : note) / 12
    }

    /// The confidence a set of pitch classes gives: how far the strongest stands above the
    /// mean of the other eleven. A held chord's root reads as clear here, which is why the
    /// melody comes from the analysis's tracker instead.
    package static func standing(_ classes: SIMD16<Float>) -> (note: Int?, confidence: Float) {
        var strongest = 0
        var total: Float = 0
        for index in 0..<12 {
            total += classes[index]
            if classes[index] > classes[strongest] { strongest = index }
        }
        guard total > 0 else { return (nil, 0) }
        let rest = (total - classes[strongest]) / 11
        let ratio = classes[strongest] / max(rest, 1e-6)
        let x = (ratio - standsOut.lowerBound) / (standsOut.upperBound - standsOut.lowerBound)
        return (strongest, min(max(x, 0), 1))
    }

    /// Hears a frame of `dt` with `features`, and says whether the palette should come in or
    /// go: `inUse` is whether it is in play now, `perHour` the most times an hour it may come
    /// in, 0 for never.
    package mutating func step(
        _ features: LiveFeatures, dt: Float, order: Order, inUse: Bool, perHour: Float
    ) -> Change? {
        let heard = features.isTapped ? features.melody : .none
        note = heard.pitchClass
        key = heard.key
        confidence += (heard.confidence - confidence) * SongCues.share(dt, Self.confidenceSeconds)
        if let note, heard.confidence >= Self.followed {
            // Along the shorter way around the wheel.
            var gap = Self.hue(of: note, order: order) - hue
            gap -= gap.rounded()
            hue += gap * SongCues.share(dt, Self.glideSeconds)
            hue -= hue.rounded(.down)
        }
        clearFor = confidence >= Self.clear ? clearFor + dt : 0
        unclearFor = confidence < Self.unclear ? unclearFor + dt : 0
        sinceEntered += dt
        usedFor = inUse ? usedFor + dt : 0
        if inUse {
            return unclearFor >= Self.leaveSeconds || usedFor >= Self.longestSeconds ? .leave : nil
        }
        guard perHour > 0, clearFor >= Self.enterSeconds, sinceEntered >= 3600 / perHour else {
            return nil
        }
        sinceEntered = 0
        return .enter
    }
}
