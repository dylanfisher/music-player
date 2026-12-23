import Analysis

/// Grit Answer (ADR 0512, plan entry 18): how distorted each part of the track is, by the map's
/// course of it (`DeepMap.distortion`), sets how rough the body is. A distorted part has more of
/// the swarm's noise, a force, so its grain is coarser, and a harder edge; a clean one has less
/// noise and a softer edge. A part is taken against the track's own range, so a track that is
/// one way throughout, clean, loud or distorted, stays as it was. It eases over a bar at a
/// section's start, and adds no light.
///
/// It leads the noise over the harmony's roughness (`ArcAnswer`), which gives way by `lead`, and
/// gives way itself to a synth swell, which moves the noise and the edge with the sound (rule
/// 12). With no map, or at Grit Answer 0, nothing changes. Values in, values out.
struct GritAnswer {
    /// How much more noise the track's most distorted part takes, and how much less its
    /// cleanest, as shares.
    static let roughNoise: Float = 0.4
    static let smoothNoise: Float = 0.25
    /// How far the edge's softness goes to the hard wall in the most distorted part, and to a
    /// wholly soft bound in the cleanest.
    static let harden: Float = 0.6
    static let soften: Float = 0.25
    static let easeBars: Float = 1

    private(set) var scale = CourseScale()
    /// The part's grit now, -1 the track's cleanest to 1 its most distorted, times the lever.
    private(set) var value: Float = 0
    /// How far the noise is this answer's, 0 to 1.
    private(set) var lead: Float = 0

    /// Steps `dt` in the `section` playing of the map's `course`, either nil with none, under
    /// `lever`, a bar `barSeconds` long.
    mutating func step(
        _ course: Course?, in section: SongSection?, lever: Float, barSeconds: Float, dt: Float
    ) {
        let ease = SongCues.share(dt, max(Self.easeBars * barSeconds, 0.5))
        scale.step(lever > 0 ? course?.range : nil, ease: ease)
        var target: Float = 0
        if lever > 0, let section,
            let mean = course?.presentMean(from: section.startSeconds, to: section.endSeconds)
        {
            target = lever * scale.share * (2 * scale.against(mean) - 1)
        }
        value += (target - value) * ease
        if abs(value) < 1e-4 && target == 0 { value = 0 }
        lead = min(lever, 1) * scale.share
    }

    /// Roughens or smooths `direction`'s body by the grit, given way by a synth swell's share;
    /// sets the marker.
    func apply(to direction: inout Direction) {
        direction.grit = value
        guard value != 0 else { return }
        let grit = value * (1 - min(max(direction.swell, 0), 1))
        let (rough, smooth) = (max(grit, 0), max(-grit, 0))
        direction.scaleNoise(1 + Self.roughNoise * rough - Self.smoothNoise * smooth)
        direction.body.softness *= 1 - Self.harden * rough
        direction.body.softness += (1 - direction.body.softness) * Self.soften * smooth
    }
}

extension Director {
    /// The grit of the section at the map's `position`, nil with none, on `direction`. Out of
    /// line, so `stepAnswers`' frame stays small.
    @inline(never) mutating func stepGrit(
        _ direction: inout Direction, at position: Double?, _ base: TuningValues, _ dt: Float
    ) {
        let map = position == nil ? nil : plan?.map
        gritAnswer.step(
            map?.deep?.distortion,
            in: position.flatMap { at in map.map { $0.sections[$0.section(at: at)] } },
            lever: base.float(.gritAnswer),
            barSeconds: Float(Self.barBeats) * clock.beatSeconds, dt: dt)
        gritAnswer.apply(to: &direction)
    }
}
