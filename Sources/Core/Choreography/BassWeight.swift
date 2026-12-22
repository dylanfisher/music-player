import Analysis

/// The bass line's pitch in the flow (ADR 0507, plan entry 4h), from the map's course of it
/// (`DeepMap.bassPitch`): where the line drops to the track's lowest notes the flow is
/// stronger and slower, so the flock moves with weight, and where it climbs weaker and quicker.
/// It rests at the line's middle, as far as the track's range is wide (`CourseScale`), and
/// eases over at least a beat. A wobble or a Reese's beating swings the same strength at its own
/// rate (`PulseAnswer`): while one leads, the weight deepens or lightens its swing instead, so
/// the strength never follows two timings (rule 12); and an acid line's texture takes the
/// flow's speed from it (`AcidRise`). A force's values only (rule 17). Under Pulse Answer and
/// its share of the budget. With no course nothing changes. Values in, values out.
struct BassWeight {
    /// How much stronger and slower the flow is at the track's lowest notes, and how much
    /// deeper a wobble's swing; as much the other way at its highest.
    static let strength: Float = 0.25
    static let slowness: Float = 0.25
    static let swing: Float = 0.25
    /// The bars the course's range eases in and out over, and the shortest ease of the weight.
    static let scaleBars: Float = 1
    static let leastEaseSeconds: Float = 0.5

    private(set) var scale = CourseScale()
    /// The weight now, -1 at the line's highest to 1 at its lowest, times the lever.
    private(set) var value: Float = 0

    /// Steps `dt` with the map's `course` of the bass's pitch, nil with none, read `seconds`
    /// into the track, under `lever`, a beat of `beat` seconds.
    mutating func step(_ course: Course?, at seconds: Double, lever: Float, beat: Float, dt: Float)
    {
        let bar = Float(Director.barBeats) * beat
        scale.step(course?.range, ease: SongCues.share(dt, Self.scaleBars * bar))
        var target: Float = 0
        if let course, course.isPresent(at: seconds) {
            target = lever * scale.share * (1 - 2 * scale.centered(course.value(at: seconds)))
        }
        value += (target - value) * SongCues.share(dt, max(beat, Self.leastEaseSeconds))
        if abs(value) < 1e-4 && target == 0 { value = 0 }
    }

    /// Scales `direction`'s flow by the weight, its strength given way to a wobble's swing by
    /// `swung` and its speed to an acid line's texture by `textured`, each 0 to 1.
    func apply(to direction: inout Direction, swung: Float, textured: Float) {
        guard value != 0 else { return }
        func scaled(_ value: Float, by factor: Float, _ tune: Tune) -> Float {
            min(max(value * factor, Float(tune.range.lowerBound)), Float(tune.range.upperBound))
        }
        direction.flowStrength = scaled(
            direction.flowStrength, by: 1 + Self.strength * value * (1 - swung), .flowStrength)
        direction.flowSpeed = scaled(
            direction.flowSpeed, by: 1 - Self.slowness * value * (1 - textured), .flowSpeed)
    }
}

extension Director {
    /// The bass's weight on `direction`'s flow at the map's `position`, nil with none.
    @inline(never) mutating func stepBassWeight(
        _ direction: inout Direction, at position: Double?, _ base: TuningValues, _ dt: Float
    ) {
        bassWeight.step(
            position == nil ? nil : plan?.map.deep?.bassPitch, at: position ?? 0,
            lever: answerBudget.lever(.pulse, .pulseAnswer, base), beat: clock.beatSeconds, dt: dt)
        let swings = pulseAnswer.lead?.kind == .wobble || pulseAnswer.lead?.kind == .beating
        bassWeight.apply(
            to: &direction, swung: swings ? pulseAnswer.share : 0,
            textured: min(acidRise.texture, 1))
    }
}
