import Analysis
import Foundation

/// Acid Rise (ADR 0465, plan entries 32 and 4a): an acid line's filter opening
/// changes the flock's texture and colour more than its light. The rise follows the line's
/// openness (`SynthFeatures.acidLine`: where the resonance is, pushed on by its sweep, while
/// the resonance stands out enough to be an acid line), times Acid Rise, eased over
/// `easeSeconds` (rule 4). Where the map has the line's course (ADR 0496), the openness is
/// taken against the track's own low and high, as far as that range is wide (`CourseScale`),
/// and a long term, the course's mean over `longBars` ending a bar ahead against the same
/// range, adds up to `longReach` while the line is heard, the sum capped at the lever; both
/// ease in and out over a bar. As it rises:
/// - the flow's turbulence grows finer and faster (`flowScale`, `flowSpeed`), by more when the
///   sweep covers more octaves (`SweepReading.extentOctaves`), eased over `textureSeconds`; where
///   the map says the filter really sweeps there, against the track's own range of extents,
///   only as far as the sweep's reading is trusted (`SweepReading.trust`, ADR 0507);
/// - the light gains a little, and the white-hot threshold falls in the top third only;
/// - the edge a kick throws out widens (`EdgePatches`), under Edge Patches.
/// The base hue goes from cool toward hot by where the filter is, on the timbre's wheel
/// (`Colorist.hue(warmth:)`), while the line leads the hue (`LeadVoice`, `leading`), and no
/// further (ADR 0631). While the line is heard, it takes the melody's path (`MelodyPath`): the
/// path's point rises with the filter, and the path's few percent of particles follow it. The
/// melody's point eases out to rest before the line's eases in, as Pulse Answer hands the
/// breath over, so the two never sum on the path (rule 12). Each scales a value the director
/// already gives (rule 7) and moves only forces and colour (rule 17). At Acid Rise 0 nothing
/// changes. Values in, values out.
struct AcidRise {
    /// The seconds the rise and the filter's place ease over: about a 16th at 128 BPM, so they
    /// follow the sweep, not each note.
    static let easeSeconds: Float = 0.25
    /// The light's gain at a whole rise, and how far the white-hot threshold falls by its top;
    /// a synth swell's too (ADR 0468), which shares the channel.
    static let light: Float = 0.2
    static let whiteHot: Float = 0.15
    /// The share of the rise under which the white-hot threshold stays.
    static let whiteHotFrom: Float = 2.0 / 3
    /// At a whole texture, the octaves the turbulence's scale rises by and the share its speed
    /// rises by, before the sweep's extent sizes them.
    static let finer: Float = 1
    static let faster: Float = 1
    /// The sweep's extent over two seconds, in octaves, from which it widens the texture's swing
    /// from `narrowSwing` to whole.
    static let extent: ClosedRange<Float> = 0.25...2
    static let narrowSwing: Float = 0.5
    /// The seconds the texture eases over: slower than the rise, since a turbulence's scale
    /// changed fast sweeps the field across the flock.
    static let textureSeconds: Float = 1
    /// The seconds the line's hold of the melody's path eases over.
    static let strandSeconds: Float = 1
    /// The bars the long term averages the course over, ending `aheadBars` from now, so the
    /// texture arrives with the sound; and the share of a whole rise it gives at its top.
    static let longBars: Double = 12
    static let aheadBars: Double = 1
    static let longReach: Float = 0.4
    /// The bars the course's scale and long term ease over.
    static let courseBars: Float = 1

    /// The rise now, 0 to Acid Rise.
    private(set) var rise: Float = 0
    /// Where the filter is, 0 closed to 1 open, eased.
    private(set) var open: Float = 0
    /// The turbulence's change now, 0 to Acid Rise.
    private(set) var texture: Float = 0
    /// How far the line holds the melody's path: under a half the melody's point eases out,
    /// over it the line's eases in.
    private(set) var strand: Float = 0
    /// Acid Rise, as the last step read it.
    private(set) var lever: Float = 0
    /// How far the openness is taken against the course's range, eased; and the long term,
    /// 0 to 1, eased.
    private(set) var scale = CourseScale()
    private(set) var long: Float = 0
    /// How far the sweep's extent is taken against the course of it, eased.
    private(set) var sweptScale = CourseScale()

    /// How far the line leads, 0 to 1, as it reports to the lead voice: how far it is heard,
    /// eased, by Acid Rise and the budget's share of it, so one held back leads nothing.
    var leading: Float { strand * lever }

    /// What `synth` says the rise is heading for under Acid Rise `lever`, read live alone.
    static func target(_ synth: SynthFeatures, lever: Float) -> Float {
        lever * synth.acidHeardShare * synth.acidOpening
    }

    /// Eases the course's scale toward how wide `course`'s range is, none without one, and the
    /// long term toward the course's mean over `longBars` ending `aheadBars` past `seconds`.
    private mutating func stepCourse(
        _ course: Course?, at seconds: Double, barSeconds: Float, dt: Float
    ) {
        let ease = SongCues.share(dt, Self.courseBars * barSeconds)
        scale.step(course?.range, ease: ease)
        var longAim: Float = 0
        if let course {
            let bar = Double(barSeconds)
            longAim = scale.against(
                course.mean(
                    from: seconds + (Self.aheadBars - Self.longBars) * bar,
                    to: seconds + Self.aheadBars * bar))
        }
        long += (longAim - long) * ease
    }

    /// The share of the white-hot fall at `rise`: none until its top third, whole at 1.
    static func whiteHotShare(_ rise: Float) -> Float {
        max(rise - whiteHotFrom, 0) / (1 - whiteHotFrom)
    }

    /// Steps `dt` under Acid Rise `lever`, with the map's `course` of the line, nil with none,
    /// and `swept`, of the filter's sweep, read `seconds` into the track, bars of `barSeconds`.
    mutating func step(
        _ synth: SynthFeatures, sweep: SweepReading = .none, swept: Course? = nil,
        course: Course? = nil,
        at seconds: Double = 0, barSeconds: Float = 2, lever: Float, dt: Float
    ) {
        self.lever = lever
        stepCourse(course, at: seconds, barSeconds: barSeconds, dt: dt)
        var target = Self.target(synth, lever: lever)
        if scale.share > 0 {
            let live = synth.acidLine
            let whole = scale.mixed(live, scale.against(live))
            target =
                lever * min(whole + Self.longReach * scale.share * long * synth.acidHeardShare, 1)
        }
        rise += (target - rise) * SongCues.share(dt, Self.easeSeconds)
        open += (synth.acidOpening - open) * SongCues.share(dt, Self.easeSeconds)
        sweptScale.step(
            swept.flatMap { $0.isPresent(at: seconds) ? $0.range : nil },
            weight: SweepReading.trust, ease: SongCues.share(dt, Self.courseBars * barSeconds))
        let wide = sweptScale.mixed(
            TrackCharacter.smooth(sweep.extentOctaves, Self.extent),
            sweptScale.against(sweep.extentOctaves / NoteCourses.fullSweepOctaves))
        let swing = Self.narrowSwing + (1 - Self.narrowSwing) * wide
        texture += (rise * swing - texture) * SongCues.share(dt, Self.textureSeconds)
        let held: Float = lever > 0 ? synth.acidHeardShare : 0
        strand += (held - strand) * SongCues.share(dt, Self.strandSeconds)
        if strand < 1e-4 && held == 0 { strand = 0 }
    }

    /// Answers on `direction` by the rise, sharing channels with the synth `swell` (ADR 0468),
    /// the larger of the two leading each, never their sum (rule 12): both raise the light and
    /// lower the white-hot threshold, so the larger is taken; the flow's scale, which
    /// they move apart, changes hands at rest (`SwellAnswer.weights`). The line takes the melody's
    /// path `seconds` into the track; sets the marker. The swell pulls the hue only as far as no
    /// part has it by its claim, `hueFree` (`PartLeads`).
    func apply(
        to direction: inout Direction, swell: SwellAnswer = SwellAnswer(), seconds: Float = 0,
        hueFree: Float = 1
    ) {
        direction.answers.y = rise
        let lit = max(rise, swell.share)
        if lit > 0 {
            direction.light *= 1 + Self.light * lit
            direction.whiteHot = max(
                direction.whiteHot - Self.whiteHot * Self.whiteHotShare(lit), 0)
        }
        let weights = swell.weights
        let gathered = max(swell.order, 0) * weights.swell
        if gathered > 0 {
            direction.baseHue = KeyHue.pull(
                direction.baseHue, toward: direction.color.hue(warmth: swell.reading.level),
                share: SwellAnswer.hueReach * gathered * hueFree)
            direction.flowScale = Self.kept(
                direction.flowScale * exp2(-SwellAnswer.broader * gathered), in: .flowScale)
        }
        if texture > 0 {
            direction.flowScale = Self.kept(
                direction.flowScale * exp2(Self.finer * texture * weights.acid), in: .flowScale)
            direction.flowSpeed = Self.kept(
                direction.flowSpeed * (1 + Self.faster * texture), in: .flowSpeed)
        }
        holdPath(&direction, seconds: seconds)
    }

    /// The melody's path handed over at rest: the melody's weight shrinks to nothing over the
    /// first half of the hold's ease, and the line's point grows from nothing over the second,
    /// at the height the filter gives, as `PitchMap` places a higher note higher.
    private func holdPath(_ direction: inout Direction, seconds: Float) {
        guard strand > 0 else { return }
        if strand < 0.5 {
            direction.melodyPath.w *= 1 - 2 * strand
        } else {
            direction.melodyPath = MelodyPath.point(
                height: 2 * open - 1, weight: (2 * strand - 1) * lever, seconds: seconds)
            direction.acidPath = true
        }
    }

    private static func kept(_ value: Float, in tune: Tune) -> Float {
        min(max(value, Float(tune.range.lowerBound)), Float(tune.range.upperBound))
    }
}
