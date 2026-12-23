import Analysis
import Foundation

/// A slow build held down until the track's first peak (ADR 0482's amendment, plan entry 4r).
/// The owner, round 10, on Alphawave at 0:46: "quite a slow buildup, but the visualizer has so
/// much going on"; on Breathe at 2:05: "it should start out slower as the track is building ...
/// so the bigger climaxes look more exciting". The budget's shares ease the answers to hits;
/// this holds what isn't one: the swimmers' share, the rifts, the takeovers, the macro-events,
/// the cannon, the hard forms, the split, how fast the hue moves, how likely, how wide and how
/// far strands escape (`EscapeStrands`), and the showings that make the tracers the look
/// (`TracerShowing`).
///
/// With the map it holds before the first peak (`firstPeak`) while the live reading is low and
/// the mix well under what the track reaches, so a loud, compressed track, whose whole range is
/// narrow, isn't held. With none it holds in calm music before a peak is heard, for the first
/// minutes alone, since nothing says one is coming. It closes over a bar or two and opens over
/// twice that as the music does, and at the peak within a beat. The budget's energy follows
/// the live reading until that peak, and after it where the map calls a part intense and the
/// live one stays far under.
/// Every value is times Answer Budget; at 0 nothing is held, bit for bit. Values in, values
/// out.
struct QuietBuild {
    /// The live intensity over which the hold opens, with the map and with none, where a track
    /// is read against the little of it heard and so reads higher.
    static let opens = PartReading.drivenRange
    static let liveOpens: ClosedRange<Float> = 0.45...0.8
    /// The calm over which music with no map is held, and the seconds into the track over which
    /// that hold lets go.
    static let calms: ClosedRange<Float> = 0.25...0.5
    static let liveSeconds: ClosedRange<Float> = 120...180
    /// How far the mix is under the most the track reaches for the track to have a build in it.
    static let climbs: ClosedRange<Float> = 0.1...0.2
    /// The intensity that is a peak, over `peakBars` with the map, or heard that long.
    static let peakIntensity = PartReading.drivenRange.upperBound
    static let peakBars: Float = 2
    /// How far the live reading is under the map's, past the first peak, for the map not to be
    /// believed.
    static let doubts: ClosedRange<Float> = 0.25...0.45
    /// The time constants the hold closes and opens over, in bars, and lets go over at the
    /// peak, in beats.
    static let closeBars: Float = 1
    static let openBars: Float = 2
    static let peakBeats: Float = 1
    /// The hold from which no takeover, macro-event or showing starts.
    static let bars: Float = 0.7
    /// At a whole hold: the share of the swimmers taken away, the seconds the hue follows its
    /// target over, and the share of the hue's own turn taken away.
    static let swimmersCut: Float = 0.75
    static let hueSeconds: Float = 6
    static let turnCut: Float = 0.6
    /// At a whole hold: the shares taken away of the chance that a showing lets strands escape,
    /// of the ways they leave by, and of how far they reach. Never the whole, and no count: a
    /// strand still leaves now and then, few and short.
    static let strandChanceCut: Float = 0.6
    static let strandShareCut: Float = 0.7
    static let strandReachCut: Float = 0.65

    /// How far the hold is in now, 0 to 1, eased.
    private(set) var hold: Float = 0
    /// How far the budget's energy leans to the live reading, 0 to 1, eased.
    private(set) var trust: Float = 0
    /// The chance left to what is drawn or starts, 1 with no hold and 0 near its whole.
    private(set) var rare: Float = 1
    private var peaked = false
    private var loudBars: Float = 0
    private var seconds: Float = 0
    private var hue: Float?

    /// What a step reads of the music.
    struct Moment {
        /// The live intensity, slow, and the most of it and the fast one.
        var live: Float
        var most: Float
        /// The energy the map gives the part, and how far the mix is under the most the track
        /// reaches; nil with no map.
        var mapped: Float?
        var climb: Float = 0
        /// Whether the map's first peak is still ahead.
        var isBefore = false
        var calm: Float
        /// Seconds into the track, which fall back at a new one.
        var trackSeconds: Float
        /// Whether a burst came within the last beat.
        var bursts: Bool
        var isIdle: Bool
        var beat: Float
    }

    /// Whether anything is held, so 0 leaves every value untouched.
    var isIn: Bool { hold > 0 }
    /// What the swimmers' share and the hue's own turn are multiplied by.
    var swimmers: Float { 1 - Self.swimmersCut * hold }
    var hueTurn: Float { 1 - Self.turnCut * hold }
    /// What the escaping strands' chance, their share of the ways out and their reach are
    /// multiplied by.
    var strandChance: Float { 1 - Self.strandChanceCut * (1 - rare) }
    var strandShare: Float { 1 - Self.strandShareCut * hold }
    var strandReach: Float { 1 - Self.strandReachCut * hold }

    /// The first second by which `map`'s intensity has averaged a peak's over `peakBars`, or
    /// its first planned event if sooner; nil for a track that never gets there, which has no
    /// climax to save for.
    static func firstPeak(in map: SongMap, events: [SongPlan.Event]) -> Double? {
        let bar = Double(Director.barBeats) * (map.beats?.beatSeconds ?? 0.5)
        let intensities = stride(from: 0, to: map.durationSeconds, by: 1 / SongMap.framesPerSecond)
            .map { map.frame(at: $0).intensity }
        let count = max(Int(Double(peakBars) * bar * SongMap.framesPerSecond), 1)
        var sum: Float = 0
        var found: Double?
        for (index, intensity) in intensities.enumerated() {
            sum += intensity
            if index >= count { sum -= intensities[index - count] }
            if index + 1 >= count, sum >= peakIntensity * Float(count) {
                found = Double(index + 1) / SongMap.framesPerSecond
                break
            }
        }
        return [found, events.map(\.seconds).min()].compactMap { $0 }.min()
    }

    /// Steps `dt` on `moment` under Answer Budget `lever`.
    mutating func step(_ moment: Moment, lever: Float, dt: Float) {
        guard lever > 0 || hold > 0 || trust > 0 else {
            (rare, hue) = (1, nil)
            return
        }
        if moment.trackSeconds < seconds { (peaked, loudBars) = (false, 0) }
        seconds = moment.trackSeconds
        let bar = Float(Director.barBeats) * moment.beat
        // A pause holds what it finds.
        guard dt > 0, !moment.isIdle else { return }
        loudBars = moment.live >= Self.liveOpens.upperBound ? loudBars + dt / bar : 0
        if moment.bursts || loudBars >= Self.peakBars { peaked = true }
        let low: Float
        let done: Bool
        var doubted: Float = 0
        if let mapped = moment.mapped {
            let climb = TrackCharacter.smooth(moment.climb, Self.climbs)
            low = climb * (1 - TrackCharacter.smooth(moment.live, Self.opens))
            done = !moment.isBefore
            let gap = TrackCharacter.smooth(mapped - moment.most, Self.doubts)
            doubted = climb * (moment.isBefore ? 1 : gap)
        } else {
            low =
                TrackCharacter.smooth(moment.calm, Self.calms)
                * (1 - TrackCharacter.smooth(moment.live, Self.liveOpens))
                * (1 - TrackCharacter.smooth(moment.trackSeconds, Self.liveSeconds))
            done = peaked
        }
        let target = done ? 0 : lever * low
        let quick = Self.peakBeats * moment.beat
        hold +=
            (target - hold)
            * SongCues.share(
                dt, done ? quick : (target > hold ? Self.closeBars : Self.openBars) * bar)
        if hold < 1e-3, target == 0 { hold = 0 }
        let leaning = max(lever * doubted, target)
        trust +=
            (leaning - trust) * SongCues.share(dt, leaning > trust ? Self.closeBars * bar : quick)
        if trust < 1e-3, leaning == 0 { trust = 0 }
        // A track's first draws come before the hold has eased in.
        rare = max(1 - max(hold, target) / Self.bars, 0)
    }

    /// The part's `energy` as the budget reads it: leaned to the `live` one where that is
    /// lower, or with no map, where they are one reading, let fall by the hold.
    func energy(_ energy: Float, live: Float, isMapped: Bool) -> Float {
        guard trust > 0 else { return energy }
        return isMapped ? energy + (min(live, energy) - energy) * trust : energy * (1 - trust)
    }

    /// `target`, the frame's base hue, followed slowly by the hold: note by note the lead's hue
    /// goes round the wheel in seconds.
    mutating func followed(_ target: Float, dt: Float) -> Float {
        guard isIn, dt > 0, let from = hue else {
            hue = target
            return target
        }
        let next = KeyHue.glide(
            from, toward: target, share: SongCues.share(dt, Self.hueSeconds * hold))
        hue = next
        return next
    }
}

extension Director {
    /// Steps the hold of a slow build (`QuietBuild`) at the map's `position`, nil with none,
    /// first of the frame, so what it holds reads this frame's.
    @inline(never) mutating func stepQuiet(
        at position: Double?, base: TuningValues, beat: Float, dt: Float
    ) {
        let part = PartReading(plan: plan, position: position, live: intensity.value)
        answerBudget.quiet.step(
            QuietBuild.Moment(
                live: intensity.value, most: max(intensity.value, intensity.fast),
                mapped: position == nil ? nil : part.energy, climb: intensity.climb,
                isBefore: position.flatMap { at in plan?.firstPeak.map { at < $0 } } ?? false,
                calm: shown.calm, trackSeconds: trackSeconds, bursts: sinceBurst < beat,
                isIdle: isIdle, beat: beat),
            lever: base.float(.answerBudget), dt: dt)
    }
}
