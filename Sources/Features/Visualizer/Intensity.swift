import Foundation

/// How intense this part of the song is, 0 to 1 (ADR 0246, ADR 0247): a mix of the level, the low
/// bands and how dense the onsets are, scaled between the lowest and highest the track has held
/// so far, so a quiet track's chorus still reads as intense, and capped by how loud the mix is
/// absolutely, so the loudest part of a quiet ambient track stays low and its picture stays
/// atmospheric. Three followers of the mix: `value` over 3 s follows sections, `swell` over 1 s
/// follows a build, and `fast` rises in about a sixth of a second and falls over 2 s, so the picture
/// can follow a beat coming back at once. A new track and sound after silence start the
/// measuring over, but what is shown eases from where it was, so no value jumps. Values in,
/// values out.
struct Intensity {
    static let smoothingSeconds: Float = 3
    static let swellSeconds: Float = 1
    static let fastRiseSeconds: Float = 0.15
    static let fastFallSeconds: Float = 2
    /// The onsets a second, of all three groups, that count as dense.
    static let denseOnsets: Float = 8
    /// The onsets weigh as much as the level: the owner's ambient tracks are as loud as the
    /// rest and only their onsets tell them apart.
    static let levelShare: Float = 0.35
    static let lowShare: Float = 0.3
    static let onsetShare: Float = 0.35
    /// The mix at which the absolute cap starts to lift, and where it is gone: the owner's
    /// ambient tracks mix about 0.5 and 0.62, "Breathe" 0.47 in its quiet parts to 0.75, and
    /// hard techno about 0.94.
    static let quietMix: Float = 0.55
    static let loudMix: Float = 0.75
    /// The cap on the quietest mix: there the track's loudest part reads this much.
    static let quietCeiling: Float = 0.3
    /// The span between the track's lowest and highest at which the range is trusted fully;
    /// below it the value leans on the absolute mix, as it does when a track starts.
    static let trustedSpan: Float = 0.08
    /// The range follows the 3 s mix, from this long after the first sound: by then the level
    /// and bands, started from the first sound, have settled, and the onset rate mostly has.
    /// The fast mix would put a single kick at the top of the track.
    static let warmupSeconds: Float = 6
    /// After a start over the shown values follow the new measure over this long, the time
    /// they take at first and shrinking to none by the end of `settleSeconds`.
    static let settleFollowSeconds: Float = 0.6
    static let settleSeconds: Float = 2
    /// The trough follows the fast mix up over this many beats: a real kick coming back
    /// rises over a second or so, through the analysis's and the shaping's smoothing.
    static let troughBeats: Float = 3
    static let riseSpan: Float = 0.25

    private(set) var value: Float = 0.5
    private(set) var swell: Float = 0.5
    private(set) var fast: Float = 0.5
    /// `fast`'s mix, unscaled, and how far it rose over its trough, which follows it down at
    /// once and up over `troughBeats`: a rise of the music within a few beats, as a share of
    /// the track's span and at least `riseSpan`, since a loud track's kick coming back moves
    /// its mix by under 0.1, and a steady track's span is too small to divide by.
    private(set) var fastMix: Float = 0
    private(set) var rise: Float = 0
    private var trough: Float = 0
    private var level: Float = 0
    private var low: Float = 0
    private var mix: Float = 0
    private var swellMix: Float = 0
    /// Onsets a second: a leaky count, and that smoothed again, since each onset steps the
    /// count.
    private var onsetCount: Float = 0
    private(set) var onsetRate: Float = 0
    private var silence = Silence()
    /// Seconds since the first sound.
    private var heardFor: Float = 0
    /// Whether sound has been heard since the start, which the followers start from.
    private var heard = false
    private var lowest: Float?
    private var highest: Float?
    /// Seconds left over which the shown values ease toward the new measure.
    private var settling: Float = 0

    /// Starts the measuring over, for a new track: the old range is no guide. What is shown
    /// stays where it was and eases to the new measure, so nothing snaps.
    mutating func startTrack() {
        let (value, swell, fast) = (value, swell, fast)
        self = Intensity()
        self.value = value
        self.swell = swell
        self.fast = fast
        settling = Self.settleSeconds
    }

    /// Steps `dt` with the level, the low bands' mean and how many onsets rose in it, at a
    /// beat `beatSeconds` long.
    mutating func advance(
        level: Float, low: Float, onsets: Int, isTapped: Bool, beatSeconds: Float, dt: Float
    ) {
        guard dt > 0 else { return }
        let level = isTapped ? level : 0
        let low = isTapped ? low : 0
        let step = silence.step(level: level, dt: dt)
        if step == .waiting { return }
        if step != .silent {
            if step == .soundAfterSilence { startTrack() }
            if !heard {
                // The followers start from the first sound, so none is still climbing from 0.
                heard = true
                self.level = level
                self.low = low
                let first = Self.levelShare * level + Self.lowShare * low
                mix = first
                swellMix = first
                fastMix = first
                // A track is judged on its own measure: its first sound is where a rise
                // starts from, so a track change is no entrance.
                trough = first
            }
        }
        let share = SongCues.share(dt, Self.smoothingSeconds)
        self.level += (level - self.level) * share
        self.low += (low - self.low) * share
        onsetCount =
            onsetCount * exp(-dt / Self.smoothingSeconds)
            + Float(isTapped ? onsets : 0) / Self.smoothingSeconds
        onsetRate += (onsetCount - onsetRate) * share
        let dense = Self.onsetShare * min(onsetRate / Self.denseOnsets, 1)
        let now = Self.levelShare * level + Self.lowShare * low + dense
        mix = Self.levelShare * self.level + Self.lowShare * self.low + dense
        swellMix += (now - swellMix) * SongCues.share(dt, Self.swellSeconds)
        let fastSeconds = now > fastMix ? Self.fastRiseSeconds : Self.fastFallSeconds
        fastMix += (now - fastMix) * SongCues.share(dt, fastSeconds)
        trough = min(
            fastMix,
            trough + (fastMix - trough) * SongCues.share(dt, Self.troughBeats * beatSeconds))
        rise = (fastMix - trough) / max(span ?? 0, Self.riseSpan)
        guard heard else { return }
        heardFor += dt
        if heardFor >= Self.warmupSeconds {
            highest = max(highest ?? mix, mix)
            lowest = min(lowest ?? mix, mix)
        }
        guard settling > 0 else {
            value = scaled(mix)
            swell = scaled(swellMix)
            fast = scaled(fastMix)
            return
        }
        settling = max(settling - dt, 0)
        let follow = SongCues.share(dt, Self.settleFollowSeconds * settling / Self.settleSeconds)
        value += (scaled(mix) - value) * follow
        swell += (scaled(swellMix) - swell) * follow
        fast += (scaled(fastMix) - fast) * follow
    }

    /// The span of the 3 s mix between the track's quietest and loudest so far, nil before it
    /// has measured one.
    var span: Float? { highest.flatMap { high in lowest.map { high - $0 } } }

    /// The swell on this track's own measure, not easing from the last track's, or nil before
    /// its first sound: what a drop's peak is judged on.
    var measuredSwell: Float? { heard ? scaled(swellMix) : nil }

    /// `mix` between the track's lowest and highest, leaning on the absolute mix while the
    /// range is narrow, then capped by the absolute mix.
    private func scaled(_ mix: Float) -> Float {
        let absolute = min(max((mix - Self.quietMix) / (Self.loudMix - Self.quietMix), 0), 1)
        let ceiling = Self.quietCeiling + (1 - Self.quietCeiling) * absolute
        guard let lowest, let highest else { return absolute * ceiling }
        let span = highest - lowest
        let relative = span > 1e-6 ? min(max((mix - lowest) / span, 0), 1) : absolute
        let trust = min(span / Self.trustedSpan, 1)
        return (relative * trust + absolute * (1 - trust)) * ceiling
    }
}
