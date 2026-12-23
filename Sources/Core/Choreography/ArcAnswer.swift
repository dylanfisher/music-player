import Analysis
import Foundation

/// Arc Answer (ADR 0476, plan entry 5's sub-item 6): what the deep map reads of the whole
/// track leans decisions the director already makes, adding no mechanism of its own.
/// - The arc paces the long plan. A ramp holds the top of the drifted ranges and the takeovers
///   back until its last part, an arch opens them toward the peak's time and closes them
///   after, terraces open them a step at each terrace, by the section's intensity, and a
///   plateau or a drone slows the wanderers and lengthens the looks' dwell.
/// - Dissonance leans the cast toward the rough looks and the swarm's noise up; consonance
///   toward the smooth looks and less noise.
/// - Chord changes a bar set how often the color steps: moving harmony takes the contrast
///   palette more often and bends the hue further to the chord; static harmony holds it.
/// - The loudness range scales how far the dynamic rows reach, within their ranges.
/// - The mids' and the highs' own ranges (ADR 0504) are what their levels are taken against
///   where they make the stirring finer and the streaks longer.
/// Each is weighed by its confidence and the lever, eased over a bar (rule 4), and with no map
/// eases back to none. At Arc Answer 0 nothing changes. Values in, values out.
struct ArcAnswer {
    /// The share of a drifted range's top open where the arc holds it back the most, and the
    /// top under which a takeover waits.
    static let heldTop: Float = 0.35
    static let takeoverTop: Float = 0.75
    /// How much longer an even track's looks dwell, and how much slower its wanderers turn.
    static let evenDwell: Float = 1.6
    static let evenRate: Float = 0.6
    /// The arc's confidence over which it counts, from none to whole.
    static let sure: ClosedRange<Float> = 0.1...0.4
    /// The mean roughness, 0 to 1, that reads neither smooth nor rough, and the distance
    /// from it that reads wholly one.
    static let middleRoughness: Float = 0.3
    static let roughSpan: Float = 0.15
    /// How much more swarm noise a wholly rough track takes, as a share.
    static let roughNoise: Float = 0.3
    /// The chord changes a bar that read as neither moving nor static, and the octaves from
    /// it that read wholly one.
    static let middleChords: Float = 1
    static let chordOctaves: Float = 2
    static let chordsSure: ClosedRange<Float> = 0.2...0.6
    /// How far a moving harmony bends the hue to the chord, in octaves.
    static let bendReach: Float = 0.5
    /// The loudness range that reads as neither wide nor squashed, in dB, and how far a
    /// whole reading scales the dynamic rows, in octaves.
    static let middleRangeDB: Float = 8
    static let rangeReach: Float = 0.5
    /// The rows that follow the music's loudness.
    static let dynamicRows: [Tune] = [
        .intensityLight, .intensityWhite, .dynamicSpread, .dynamicSpeed, .dynamicDistance,
        .dynamicStreak, .dynamicShocks,
    ]
    static let easeSeconds: Float = 2

    /// The lever, as the last step read it.
    private(set) var lever: Float = 0
    /// The share of the drifted ranges' top open now, 1 for all.
    private(set) var top: Float = 1
    /// What the looks' dwell is multiplied by, and the wanderers' rate.
    private(set) var dwell: Float = 1
    private(set) var rate: Float = 1
    /// -1 consonant to 1 dissonant; -1 static harmony to 1 moving; -1 squashed to 1 wide.
    private(set) var rough: Float = 0
    private(set) var harmony: Float = 0
    private(set) var range: Float = 0
    /// The mid and the high bands' levels against the track's own ranges of them.
    private(set) var mids = CourseScale()
    private(set) var highs = CourseScale()

    /// Whether the arc holds the takeovers back now.
    var holdsBack: Bool { top < Self.takeoverTop }

    /// How rough `deep`'s harmony reads, -1 smooth to 1 rough, 0 for none heard.
    static func roughness(_ deep: DeepMap?) -> Float {
        let heard = deep?.dissonance.filter { $0 > 0 } ?? Data()
        guard !heard.isEmpty else { return 0 }
        let mean = Float(heard.reduce(0) { $0 + Int($1) }) / Float(heard.count) / 255
        return min(max((mean - middleRoughness) / roughSpan, -1), 1)
    }

    /// How much `deep`'s harmony moves, -1 static to 1 moving, 0 unsure.
    static func motion(_ deep: DeepMap?) -> Float {
        guard let deep, deep.chordChangesPerBar > 0 else { return 0 }
        let octaves = log2(deep.chordChangesPerBar / middleChords) / chordOctaves
        return min(max(octaves, -1), 1) * TrackCharacter.smooth(deep.chordConfidence, chordsSure)
    }

    /// How wide `deep`'s loudness range reads, -1 squashed to 1 wide, 0 for none.
    static func width(_ deep: DeepMap?) -> Float {
        guard let deep, deep.loudnessRangeDB > 0 else { return 0 }
        return min(max(log2(deep.loudnessRangeDB / middleRangeDB), -1), 1)
    }

    /// The share of the drifted ranges' top the arc of `map` opens at `seconds`, 1 for all.
    static func top(_ map: SongMap, at seconds: Double) -> Float {
        guard let deep = map.deep, map.durationSeconds > 0 else { return 1 }
        let t = Float(seconds / map.durationSeconds)
        let open: Float
        switch deep.arc {
        case .ramp: open = TrackCharacter.smooth(t, 0.2...0.7)
        case .arch:
            let peak = Float(deep.peakSeconds / map.durationSeconds)
            open = 1 - TrackCharacter.smooth(abs(t - peak), 0.05...0.4)
        case .terraces:
            let levels = map.sections.map(\.intensity)
            guard let low = levels.min(), let high = levels.max(), high > low,
                let now = map.sections.last(where: { $0.startSeconds <= seconds })
            else { return 1 }
            open = (now.intensity - low) / (high - low)
        case .plateau, .drone, .throughComposed, .other: return 1
        }
        return heldTop + (1 - heldTop) * open
    }

    /// Whether `deep`'s arc is even: a plateau or a drone.
    static func isEven(_ deep: DeepMap) -> Bool { deep.arc == .plateau || deep.arc == .drone }

    /// Steps `dt` toward the reading of `plan`'s map at the position `reported`, nil with
    /// none, under Arc Answer in `base`, and returns `base` with the dynamic rows leant.
    mutating func step(
        _ base: TuningValues, plan: SongPlan?, at reported: Double?, dt: Float
    ) -> TuningValues {
        lever = base.float(.arcAnswer)
        var aims = (top: Float(1), dwell: Float(1), rate: Float(1), rough: Float(0))
        var (harmonyAim, rangeAim) = (Float(0), Float(0))
        var bands: (mids: LevelRange?, highs: LevelRange?) = (nil, nil)
        if lever > 0, base.isOn(.planFromMap), let map = plan?.map, let deep = map.deep,
            let reported
        {
            let at = reported - Double(base.float(.mapLead))
            let sure = lever * TrackCharacter.smooth(deep.arcConfidence, Self.sure)
            aims.top = 1 - (1 - Self.top(map, at: at)) * sure
            if Self.isEven(deep) {
                aims.dwell = 1 + (Self.evenDwell - 1) * sure
                aims.rate = 1 + (Self.evenRate - 1) * sure
            }
            aims.rough = lever * Self.roughness(deep)
            harmonyAim = lever * Self.motion(deep)
            rangeAim = lever * Self.width(deep)
            bands = (deep.mids, deep.highs)
        }
        let share = SongCues.share(dt, Self.easeSeconds)
        func ease(_ value: inout Float, _ aim: Float) {
            value += (aim - value) * share
            if abs(value - aim) < 1e-4 { value = aim }
        }
        ease(&top, aims.top)
        ease(&dwell, aims.dwell)
        ease(&rate, aims.rate)
        ease(&rough, aims.rough)
        ease(&harmony, harmonyAim)
        ease(&range, rangeAim)
        mids.step(bands.mids, weight: lever, ease: share)
        highs.step(bands.highs, weight: lever, ease: share)
        return leant(base)
    }

    /// `base` with the dynamic rows scaled by the loudness range; `base` itself while it
    /// leans nothing.
    func leant(_ base: TuningValues) -> TuningValues {
        guard range != 0 else { return base }
        var leant = base
        let scale = exp2(Self.rangeReach * range)
        for tune in Self.dynamicRows {
            leant[tune] = Double(base.float(tune) * scale)
        }
        return leant
    }

    /// `moment` with the top of the drifted ranges held as the arc says, and its wanderers
    /// slowed on an even track.
    func leant(_ moment: ParameterOrchestrator.Moment) -> ParameterOrchestrator.Moment {
        guard top != 1 || rate != 1 else { return moment }
        var moment = moment
        moment.top = top
        moment.driftRate *= rate
        return moment
    }

    /// Scales `direction`'s noise by the roughness, bends its hue further to the chord where
    /// the harmony moves, less where it holds, and sets the marker. The noise is scaled here,
    /// not on the panel's row, since under Flock Order the steer pass takes it from the mood's
    /// share (`Direction.scaleNoise`); its lean is scaled by `noise`, the share the part's
    /// distortion, which leads it, leaves (`GritAnswer`).
    func apply(to direction: inout Direction, noise: Float = 1) {
        direction.arcShare = min(
            max(1 - top, (dwell - 1) / (Self.evenDwell - 1), abs(rough), abs(harmony), abs(range)),
            1)
        if rough != 0 { direction.scaleNoise(1 + Self.roughNoise * rough * noise) }
        guard harmony != 0 else { return }
        direction.color.chordBend *= exp2(Self.bendReach * harmony)
    }

    /// The mean level of the mid and the high bands in `features`, 0 with nothing tapped, each
    /// against the track's own range of it, its usual at a half, where the map has one.
    func levels(_ features: LiveFeatures) -> (mids: Float, highs: Float) {
        guard features.isTapped else { return (0, 0) }
        func mean(_ bands: Range<Int>) -> Float {
            var sum: Float = 0
            for band in bands { sum += features.bands[band] }
            return sum / Float(bands.count)
        }
        let (mid, high) = (mean(Orbs.groups[1]), mean(Orbs.groups[2]))
        return (mids.mixed(mid, mids.centered(mid)), highs.mixed(high, highs.centered(high)))
    }

    // MARK: The cast

    /// Which way `formation` leans: 1 rough, the hard-edged geometric ones; -1 smooth, the
    /// slow and loose ones; 0 neither.
    static func edge(_ formation: Formation) -> Float {
        if Formation.hard.contains(formation) { return 1 }
        return Formation.calm.contains(formation) || [.ribbons, .field].contains(formation)
            ? -1 : 0
    }

    /// Which way `palette` leans: 1 rough, the dark and hot ones; -1 smooth, the soft tints.
    static func edge(_ palette: Palette) -> Float {
        if [.tracer, .ember, .mono].contains(palette) { return 1 }
        return [.hues, .duotone, .shadows].contains(palette) ? -1 : 0
    }

    /// What a cast member's weight is multiplied by at roughness `rough`: 1 at 0, up to twice
    /// for a member leaning its way, down to half for one leaning the other.
    static func lean(_ edge: Float, rough: Float) -> Float { exp2(rough * edge) }
}
