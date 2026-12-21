import Analysis
import Foundation

/// Intense breaks answered as drops (ADR 0489, plan entry 4d). The owner, round 8, at
/// Squarepusher 2:35, fast edited breaks with no four-on-the-floor kick and no drop: "would be
/// cool to have some of the most intense breaks really dramatic". The part's hardness
/// (`PartReading`) follows its energy, so such a break read as medium. Here the break's density
/// is a reading of its own: the hits the drums tracker hears (`DrumReading`, the snare's,
/// `TomClapTracker`'s toms and claps, the kick's) a beat over the last bar or two, a tom or a
/// snare in a roll counting more, eased up over a beat and down over a bar, so one fill doesn't
/// flap it. Over a threshold drawn per track from its seed the break reads as hard, and the
/// camera's tier and the edge's hold take it as a max with the part's own (`partHardness`),
/// through the tier's own hysteresis. A drop's one-off events (the burst, the look change, the
/// hue jump) stay the drop's. The owner, round 9, at Squarepusher 2:58: the director should know
/// "when a drum fill and breakdown is building up or going down" (ADR 0501). The density's
/// change a bar reads as the fill's slope, building or falling away, eased over a bar, which
/// also smooths out the ripple of single hits; the hardness the camera reads leans with it, so
/// a building break takes the hard tier sooner and one falling away gives it up sooner. Break
/// Intensity scales it; at 0 the director is as before, bit for bit. Values in, values out.
struct BreakIntensity {
    /// The weighted hits a beat under which the drums read as no break and over which as the
    /// densest: a backbeat over four on the floor is about 1, a break with ghost notes and
    /// rolls 2.5 and more.
    static let rates: ClosedRange<Float> = 1...3
    /// The beats the hits' average spans.
    static let windowBeats: Float = 6
    /// The beats the reading eases up over, and down over.
    static let riseBeats: Float = 1
    static let fallBeats = Float(Director.barBeats)
    /// A kick counts half, so four on the floor alone is no break; a snare or a clap whole; a
    /// tom, or a snare within `rollBeats` of the last snare or tom, `rollWeight`.
    static let kickWeight: Float = 0.5
    static let rollWeight: Float = 1.5
    static let rollBeats: Float = 0.5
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

    /// The break's density, 0 to 1, eased, times the lever.
    var reading: Float { density * lever }
    /// The hardness the break gives the part, 0 at Break Intensity 0: `hardAt` at the
    /// threshold, one for one with the density past it, so the tier's band
    /// (`CameraTier.band`) is the density's band too.
    var hardness: Float { lever * min(max(Self.hardAt + density - threshold, 0), 1) }
    /// Whether the break is building, to 1, or falling away, to -1, eased, times the lever.
    var fillSlope: Float { slope * lever }
    /// The hardness the camera's tier and the edge's hold read: `hardness`, leaned by the
    /// slope, so a building break turns the tier hard sooner and one falling away lets it go
    /// sooner.
    var leaning: Float {
        lever * min(max(Self.hardAt + density - threshold + Self.slopeLean * slope, 0), 1)
    }
    /// The eased density, before the lever.
    private(set) var density: Float = 0
    /// The slope, eased, before the lever.
    private(set) var slope: Float = 0
    /// The track's threshold, eased to a new track's over a bar.
    private(set) var threshold: Float = 0
    /// The weighted hits, each fading over `windowBeats`.
    private var hits: Float = 0
    private var sinceKick = Float.infinity
    private var sinceSnare = Float.infinity
    private var sinceTom = Float.infinity
    private var sinceRoll = Float.infinity
    private var lever: Float = 0
    private var seed: UInt32?
    private var drawn: Float = 0

    /// The threshold the track of `seed` draws.
    static func threshold(seed: UInt32) -> Float {
        var random = SeededRandom(seed: seed ^ 0x0489_B4EA)
        return thresholds.lowerBound + (thresholds.upperBound - thresholds.lowerBound)
            * random.next()
    }

    /// Steps `dt` on the tracker's `drums` at a beat `beat` long, for the track of `seed`,
    /// under Break Intensity `lever`.
    mutating func step(_ drums: DrumReading, seed: UInt32, lever: Float, beat: Float, dt: Float) {
        self.lever = lever
        guard lever > 0 else {
            (density, hits, self.seed, slope) = (0, 0, nil, 0)
            return
        }
        if seed != self.seed {
            drawn = Self.threshold(seed: seed)
            if self.seed == nil { threshold = drawn }
            self.seed = seed
        }
        let beat = max(beat, 1e-3)
        threshold += (drawn - threshold) * SongCues.share(dt, Self.fallBeats * beat)
        if dt > 0 {
            (sinceKick, sinceSnare) = (sinceKick + dt, sinceSnare + dt)
            (sinceTom, sinceRoll) = (sinceTom + dt, sinceRoll + dt)
            hits *= exp(-dt / (Self.windowBeats * beat))
        }
        hits += count(drums, beat: beat)
        let target = TrackCharacter.smooth(hits / Self.windowBeats, Self.rates)
        let beats = target > density ? Self.riseBeats : Self.fallBeats
        let before = density
        density += (target - density) * SongCues.share(dt, beats * beat)
        guard dt > 0 else { return }
        let bar = Float(Director.barBeats) * beat
        let steep = min(max((density - before) / dt * bar / Self.slopeSpan, -1), 1)
        slope += (steep - slope) * SongCues.share(dt, Self.slopeBeats * beat)
    }

    /// The weight of the new hits in `drums`. A frame with no new samples still holds the last
    /// call's hits, so each kind counts again only after the tracker's own wait.
    private mutating func count(_ drums: DrumReading, beat: Float) -> Float {
        var weight: Float = 0
        let again = HeardSnare.refractorySeconds
        if drums.kick > 0, drums.kickConfidence >= DrumReading.heard, sinceKick >= again {
            (weight, sinceKick) = (Self.kickWeight, 0)
        }
        // A clap reads as a snare, and a snare reported with it is the same hit.
        let snare = drums.snare > 0 && drums.snareConfidence >= DrumReading.heard
        if snare || drums.clap > 0, sinceSnare >= again {
            weight += sinceRoll <= Self.rollBeats * beat ? Self.rollWeight : 1
            (sinceSnare, sinceRoll) = (0, 0)
        }
        if drums.tom > 0, sinceTom >= TomClapAnswer.againSeconds {
            weight += Self.rollWeight
            (sinceTom, sinceRoll) = (0, 0)
        }
        return weight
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

    /// Steps the break's density (`BreakIntensity`) on the drums `features` hears, and gives
    /// `direction` its reading. Out of line, so `step`'s frame stays small.
    @inline(never) mutating func stepBreaks(
        _ direction: inout Direction, _ features: LiveFeatures, _ base: TuningValues, _ dt: Float
    ) {
        breaks.step(
            features.isTapped ? features.drums : .none, seed: trackSeed,
            lever: base.float(.breakIntensity), beat: clock.beatSeconds, dt: dt)
        direction.breakIntensity = breaks.reading
        direction.fillSlope = breaks.fillSlope
    }
}
