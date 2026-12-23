import Analysis
import Foundation

/// Intense breaks answered as drops (ADR 0489, plan entry 4d). The owner, round 8, at
/// Squarepusher 2:35, fast edited breaks with no four-on-the-floor kick and no drop: "would be
/// cool to have some of the most intense breaks really dramatic". The part's hardness
/// (`PartReading`) follows its energy, so such a break read as medium. Here the break's density
/// is a reading of its own: the hits the drums tracker hears (`DrumReading`, the snare's,
/// `TomClapTracker`'s toms and claps, the kick's) a beat over the last bar or two, a tom or a
/// snare in a roll counting more, eased up over a beat and down over a bar, so one fill doesn't
/// flap it. Where the map has
/// the density's course (ADR 0504) it is taken against the track's own range, and the densest
/// break's top is prepared from Plan Lead ahead as a lesser drop is, and swells on its bar. Over a threshold drawn per track from its seed the break reads as hard, and the
/// camera's tier and the edge's hold take it as a max with the part's own (`partHardness`),
/// through the tier's own hysteresis. A drop's one-off events (the burst, the look change, the
/// hue jump) stay the drop's. The owner, round 9, at Squarepusher 2:58: the director should know
/// "when a drum fill and breakdown is building up or going down" (ADR 0501). The density's
/// change a bar reads as the fill's slope, building or falling away, eased over a bar, which
/// also smooths out the ripple of single hits; the hardness the camera reads leans with it, so
/// a building break takes the hard tier sooner and one falling away gives it up sooner, and the
/// changes come closer together as it builds (`BreakPace`). Break
/// Intensity scales it; at 0 the director is as before, bit for bit. Values in, values out.
struct BreakIntensity {
    /// The band each track's threshold is drawn from, so tracks differ a little.
    static let thresholds: ClosedRange<Float> = 0.6...0.75
    /// The hardness the reading gives at the threshold: the middle of `LookDirector.hardCuts`,
    /// where the camera's tier turns hard (`CameraCuts.cuts`).
    static let hardAt = (LookDirector.hardCuts.lowerBound + LookDirector.hardCuts.upperBound) / 2
    /// The density's change a bar that reads as the steepest slope, and the beats the slope
    /// eases over.
    static let slopeSpan: Float = 0.4
    static let slopeBeats = Float(Director.barBeats)
    /// How far the steepest slope leans the hardness the camera reads (`leaning`).
    static let slopeLean: Float = 0.15
    /// The density a track's densest breaks must reach for its own range to be what density is
    /// taken against, from not at all to whole: a plain beat's fills are no break.
    static let denseEnough: ClosedRange<Float> = 0.4...0.6
    /// The least width of the density's range for a break to have a peak, how far up it the
    /// peak's top begins, the bars the density lags the hits by, and the bars around a planned
    /// event no peak is prepared in.
    static let leastRange: Float = 0.2
    static let topShare: Float = 0.75
    /// About what the density takes to rise so far: its window and its ease.
    static let lagBars = 1.75
    static let clearBars = 4.0

    /// The break's density, 0 to 1, eased, times the lever.
    var reading: Float { measured * lever }
    /// The hardness the break gives the part, 0 at Break Intensity 0: `hardAt` at the
    /// threshold, one for one with the density past it, so the tier's band
    /// (`CameraTier.band`) is the density's band too.
    var hardness: Float { lever * min(max(Self.hardAt + measured - threshold, 0), 1) }
    /// Whether the break is building, to 1, or falling away, to -1, eased, times the lever.
    var fillSlope: Float { slope * lever }
    /// The hardness the camera's tier and the edge's hold read: `hardness`, leaned by the
    /// slope, so a building break turns the tier hard sooner and one falling away lets it go
    /// sooner.
    var leaning: Float {
        lever * min(max(Self.hardAt + measured - threshold + Self.slopeLean * slope, 0), 1)
    }
    /// The eased density, before the lever, on the fixed scale (`BreakDensity`), and as far as
    /// the map's course says how dense the track's breaks get, against the track's own range.
    var density: Float { meter.density }
    var measured: Float { scale.mixed(density, scale.against(density)) }
    private var meter = BreakDensity()
    private(set) var scale = CourseScale()
    /// The slope, eased, before the lever.
    private(set) var slope: Float = 0
    /// How close together the changes come while the break builds, and its step under the
    /// lever, nil with none.
    private var pace = BreakPace()
    var paceStep: Int? { pace.step(lever: lever) }
    /// The track's threshold, eased to a new track's over a bar.
    private(set) var threshold: Float = 0
    /// The position last stepped at, nil before the first or with no map.
    var last: Double?
    private var lever: Float = 0
    private var seed: UInt32?
    private var drawn: Float = 0

    /// The threshold the track of `seed` draws.
    static func threshold(seed: UInt32) -> Float {
        var random = SeededRandom(seed: seed ^ 0x0489_B4EA)
        return thresholds.lowerBound + (thresholds.upperBound - thresholds.lowerBound)
            * random.next()
    }

    /// The bar the densest break of `map` reaches its top on, from its course: where the
    /// density first stands `topShare` of its range up in the run around its peak, less
    /// `lagBars` for the time the density takes to rise. Nil with no course, one whose breaks
    /// never get dense or are as dense throughout, or one at a planned event of `events`,
    /// which is prepared already.
    static func peak(in map: SongMap, events: [SongPlan.Event]) -> Double? {
        let bars = SectionTurns.bars(of: map)
        guard let course = map.deep?.breaks, bars.count > 1 else { return nil }
        // The peak's own density, since one break in a track may be too short to move its high.
        let high = max(course.high, course.value(at: course.peakSeconds))
        guard high >= thresholds.lowerBound, high - course.low >= leastRange else { return nil }
        let bar = (bars.last! - bars.first!) / Double(bars.count - 1)
        let top = course.low + topShare * (high - course.low)
        var second = course.peakSeconds.rounded(.down)
        while second > 0, course.value(at: second - 1) >= top { second -= 1 }
        let at = bars.min { abs($0 - second + lagBars * bar) < abs($1 - second + lagBars * bar) }!
        return at > bar && !events.contains { abs($0.seconds - at) <= clearBars * bar } ? at : nil
    }

    /// Steps `dt` on the tracker's `drums` at a beat `beat` long, for the track of `seed`,
    /// under Break Intensity `lever`, with the map's `course` of the density, nil with none.
    mutating func step(
        _ drums: DrumReading, seed: UInt32, course: Course? = nil, lever: Float, beat: Float,
        dt: Float
    ) {
        self.lever = lever
        guard lever > 0 else {
            meter.clear()
            (self.seed, slope, scale, pace) = (nil, 0, CourseScale(), BreakPace())
            return
        }
        if seed != self.seed {
            drawn = Self.threshold(seed: seed)
            if self.seed == nil { threshold = drawn }
            self.seed = seed
        }
        let beat = max(beat, 1e-3)
        threshold += (drawn - threshold) * SongCues.share(dt, BreakDensity.fallBeats * beat)
        scale.step(
            course?.range,
            weight: course.map { TrackCharacter.smooth($0.high, Self.denseEnough) } ?? 0,
            ease: SongCues.share(dt, BreakDensity.fallBeats * beat))
        let before = density
        meter.step(drums, beat: beat, dt: dt)
        guard dt > 0 else { return }
        let bar = Float(Director.barBeats) * beat
        let steep = min(max((density - before) / dt * bar / Self.slopeSpan, -1), 1)
        slope += (steep - slope) * SongCues.share(dt, Self.slopeBeats * beat)
        pace.advance(slope: slope, density: measured, threshold: threshold, beat: beat, dt: dt)
    }
}

extension Director {
    /// The part's hardness at the map's `position`, nil with none, as the camera's tier and the
    /// edge's hold read it: the part's own (`PartReading`), or the break's, leaned by its
    /// slope, when harder.
    func partHardness(at position: Double?) -> Float {
        let part = PartReading(plan: plan, position: position, live: intensity.value)
        return max(part.hardness(of: shown.hardness), breaks.leaning)
    }

    /// Steps the break's density (`BreakIntensity`) on the drums `features` hears, against the
    /// map's course of it at `position`, nil with no map, and gives `direction` its reading; the
    /// densest break's top swells. The drums coming in (`DrumEntrance`) hear the same drums, so
    /// they step here. Out of line, so `step`'s frame stays small.
    @inline(never) mutating func stepBreaks(
        _ direction: inout Direction, _ features: LiveFeatures, at position: Double?,
        _ base: TuningValues, _ dt: Float
    ) {
        stepDrumEntrance(&direction, features, at: position, base, dt)
        let lever = base.float(.breakIntensity)
        if let peak = plan?.breakPeak, let last = breaks.last, let position, last < peak,
            position >= peak, position - last <= SongPlan.jumpSeconds, lever > 0
        {
            swellAim = max(
                swellAim, lever * SongPlan.lesserSize * base.float(.arrivalSwell))
            note("break: its densest from here")
        }
        breaks.last = position
        breaks.step(
            features.isTapped ? features.drums : .none, seed: trackSeed,
            course: position == nil ? nil : plan?.map.deep?.breaks,
            lever: lever, beat: clock.beatSeconds, dt: dt)
        direction.breakIntensity = breaks.reading
        direction.fillSlope = breaks.fillSlope
    }
}
