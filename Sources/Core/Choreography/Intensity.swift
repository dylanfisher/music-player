import Analysis
import Foundation

/// How intense this part of the song is, 0 to 1 (ADR 0246, ADR 0247): a mix of the level, the low
/// bands and how dense the onsets are, scaled between the lowest and highest the track has held
/// so far, or over the whole track when the song's map gives its range (ADR 0249), so a quiet
/// intro of a loud track reads quiet from its first second and a quiet track's chorus still reads as intense, and capped by how loud the mix is
/// absolutely, so the loudest part of a quiet ambient track stays low and its picture stays
/// atmospheric. Three followers of the mix: `value` over 3 s follows sections, `swell` over 1 s
/// follows a build, and `fast` rises in about a sixth of a second and falls over 2 s, so the picture
/// can follow a beat coming back at once. A new track starts the measuring over, its level and
/// low bands from the map's where it starts when it has one, but what is shown eases from where
/// it was, so no value jumps. A silence, as a pause, holds every measure where it was, so the piece resuming
/// is at strength within a few frames; only after a silence with nothing tapped does sound
/// start the measuring over. Values in, values out.
struct Intensity {
    /// What the song's map gives the measure: the whole track's range, and its averages where
    /// it plays now, which a measure starting there starts its level and low bands from, and
    /// its onset rate once the first `checkSeconds` heard bear it out.
    struct Mapped {
        var range: (lowest: Float, highest: Float)
        var heard: SongMap.Frame
        /// How far it is lifted toward whole here, where the music is loud (`FierceParts`).
        var lift: Float = 0
    }

    static let swellSeconds: Float = 1
    static let fastRiseSeconds: Float = 0.15
    static let fastFallSeconds: Float = 2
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
    /// The seconds of onsets heard from a mapped track's first sound that the map's onset rate
    /// is checked against: it is taken if they count between half and twice what it gives.
    /// At the first sound none has been heard, and a rate the music doesn't bear out would
    /// lean on the measure for its first seconds.
    static let checkSeconds: Float = 2
    /// How often the measures are kept for a silence to go back to: a pause's fall into it,
    /// through the analysis's release and the director's smoothing, takes about a second.
    static let keepSeconds: Float = 1.5
    /// After sound after a held silence the measures stay held this long, through most of the
    /// level's rise as the director smooths it over 0.3 s, and the shown values, held where the
    /// fall into the silence left them, ease back to them over it.
    static let resumeSeconds: Float = 0.6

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
    /// Seconds since the first sound, or since sound after a silence held the measure.
    private var heardFor: Float = 0
    /// Whether sound has been heard since the start, which the followers start from.
    private var heard = false
    private var lowest: Float?
    private var highest: Float?
    /// The whole track's range from its map, which replaces the one heard so far.
    private var mapRange: (lowest: Float, highest: Float)?
    /// How far the shown values are lifted, eased (`Mapped.lift`).
    private var lift: Float = 0
    static let liftSeconds: Float = 0.4
    /// Seconds left over which the shown values ease toward the new measure.
    private var settling: Float = 0
    /// Whether a silence with nothing tapped let the measures fall, which sound after it
    /// starts over from, as it does a silence before any sound.
    private var fell = false
    /// The measures as they were up to a second and up to two seconds ago, and the seconds
    /// since the newer was kept. A silence goes back to the older, so the music falling into
    /// it, as it does over most of a second when paused, takes nothing from the measure.
    private var keptLast: Held?
    private var keptBefore: Held?
    private var sinceKept: Float = 0
    /// The seconds since a mapped track's first sound and the onsets heard in them, while its
    /// map's onset rate is still to be checked.
    private var checking: (seconds: Float, onsets: Int)?
    /// Whether the measure is held in a silence, and the seconds it is held for after one.
    private var holding = false
    private var resuming: Float = 0

    /// The measures a silence holds.
    private struct Held {
        var level, low, mix, swellMix, fastMix, trough, onsetCount, onsetRate: Float
        var lowest, highest: Float?
    }

    private var held: Held {
        get {
            Held(
                level: level, low: low, mix: mix, swellMix: swellMix, fastMix: fastMix,
                trough: trough, onsetCount: onsetCount, onsetRate: onsetRate, lowest: lowest,
                highest: highest)
        }
        set {
            (level, low, mix) = (newValue.level, newValue.low, newValue.mix)
            (swellMix, fastMix, trough) = (newValue.swellMix, newValue.fastMix, newValue.trough)
            (onsetCount, onsetRate) = (newValue.onsetCount, newValue.onsetRate)
            (lowest, highest) = (newValue.lowest, newValue.highest)
        }
    }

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
    /// beat `beatSeconds` long; `mapped`, the map's, scales it by the whole track's range
    /// instead of the range heard, and starts the measure from its averages. The shown values
    /// ease to a change of range as they do after a start over.
    mutating func advance(
        level: Float, low: Float, onsets: Int, isTapped: Bool, beatSeconds: Float,
        mapped: Mapped? = nil, dt: Float
    ) {
        guard dt > 0 else { return }
        let range = mapped?.range
        if (range == nil) != (mapRange == nil) { settling = Self.settleSeconds }
        mapRange = range
        let level = isTapped ? level : 0
        let low = isTapped ? low : 0
        let onsets = isTapped ? onsets : 0
        let aim = isTapped ? mapped?.lift ?? 0 : 0
        lift += (aim - lift) * SongCues.share(dt, Self.liftSeconds)
        if aim == 0, lift < 1e-3 { lift = 0 }
        let step = silence.step(level: level, dt: dt)
        if step == .waiting { return }
        if step == .silent {
            // A pause or a rest holds the measure as it was before the music fell, so the
            // piece goes on where it was.
            if isTapped {
                if !holding, let kept = keptBefore ?? keptLast { held = kept }
                holding = true
                return
            }
            fell = true
        } else {
            if step == .soundAfterSilence && (fell || !heard) {
                startTrack()
            } else if step == .soundAfterSilence {
                resuming = Self.resumeSeconds
                settling = Self.resumeSeconds
            }
            fell = false
            holding = false
            if !heard {
                // The followers start from the map's averages here, or else from the first
                // sound, so none is still climbing from 0.
                heard = true
                lift = aim
                self.level = mapped?.heard.level ?? level
                self.low = mapped?.heard.low ?? low
                let first = IntensityMix.mix(level: self.level, low: self.low, onsetRate: 0)
                if mapped != nil { checking = (0, 0) }
                mix = first
                swellMix = first
                fastMix = first
                // A track is judged on its own measure: its first sound is where a rise
                // starts from, so a track change is no entrance.
                trough = first
            }
        }
        if resuming > 0 {
            resuming = max(resuming - dt, 0)
        } else {
            measure(level: level, low: low, onsets: onsets, beatSeconds: beatSeconds, dt: dt)
            check(onsets: onsets, mapped: mapped, dt: dt)
        }
        guard heard else { return }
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

    /// Counts the onsets heard from a mapped track's first sound, and after `checkSeconds`
    /// takes the map's onset rate if they bear it out, the shown values easing to it.
    private mutating func check(onsets: Int, mapped: Mapped?, dt: Float) {
        guard var counted = checking else { return }
        guard let rate = mapped?.heard.onsetRate else {
            checking = nil
            return
        }
        counted.seconds += dt
        counted.onsets += onsets
        checking = counted
        guard counted.seconds >= Self.checkSeconds else { return }
        checking = nil
        let expected = rate * counted.seconds
        guard expected > 0, (0.5 * expected...2 * expected).contains(Float(counted.onsets)) else {
            return
        }
        onsetCount = rate
        onsetRate = rate
        settling = max(settling, Self.resumeSeconds)
    }

    /// Steps the followers, the rise and the range heard, and keeps the measures each
    /// `keepSeconds`, with the step's level and low bands, 0 when nothing is tapped.
    private mutating func measure(
        level: Float, low: Float, onsets: Int, beatSeconds: Float, dt: Float
    ) {
        let share = SongCues.share(dt, IntensityMix.smoothingSeconds)
        self.level += (level - self.level) * share
        self.low += (low - self.low) * share
        onsetCount =
            onsetCount * exp(-dt / IntensityMix.smoothingSeconds)
            + Float(onsets) / IntensityMix.smoothingSeconds
        onsetRate += (onsetCount - onsetRate) * share
        let now = IntensityMix.mix(level: level, low: low, onsetRate: onsetRate)
        mix = IntensityMix.mix(level: self.level, low: self.low, onsetRate: onsetRate)
        swellMix += (now - swellMix) * SongCues.share(dt, Self.swellSeconds)
        let fastSeconds = now > fastMix ? Self.fastRiseSeconds : Self.fastFallSeconds
        fastMix += (now - fastMix) * SongCues.share(dt, fastSeconds)
        trough = min(
            fastMix,
            trough + (fastMix - trough) * SongCues.share(dt, Self.troughBeats * beatSeconds))
        rise = (fastMix - trough) / max(span ?? 0, Self.riseSpan)
        guard heard else { return }
        sinceKept += dt
        if sinceKept >= Self.keepSeconds {
            (keptBefore, keptLast, sinceKept) = (keptLast, held, 0)
        }
        heardFor += dt
        if heardFor >= Self.warmupSeconds {
            highest = max(highest ?? mix, mix)
            lowest = min(lowest ?? mix, mix)
        }
    }

    /// The span of the 3 s mix between the track's quietest and loudest so far, or over the
    /// whole track by its map, nil before it has measured one.
    var span: Float? {
        if let mapRange { return mapRange.highest - mapRange.lowest }
        return heardSpan
    }

    /// How loud the 3 s mix is absolutely, 0 to 1, apart from the track's range: a loud steady
    /// part sits at the bottom of its track's range and still reads loud here.
    var loudness: Float { IntensityMix.absolute(mix) }

    /// How far the 3 s mix is under the most the track reaches by its map, 0 with none.
    var climb: Float { max((mapRange?.highest ?? mix) - mix, 0) }

    private var heardSpan: Float? { highest.flatMap { high in lowest.map { high - $0 } } }

    /// The swell on this track's own measure, not easing from the last track's, or nil before
    /// its first sound: what a drop's peak is judged on.
    var measuredSwell: Float? { heard ? scaled(swellMix) : nil }

    /// `mix` between the track's lowest and highest, leaning on the absolute mix while the
    /// range is narrow, then capped by the absolute mix.
    private func scaled(_ mix: Float) -> Float {
        let measured = measured(mix)
        return measured + lift * (1 - measured)
    }

    private func measured(_ mix: Float) -> Float {
        if let mapRange {
            return IntensityMix.scaled(mix, lowest: mapRange.lowest, highest: mapRange.highest)
        }
        // With no range yet, a span of none leans wholly on the absolute mix.
        guard let lowest, let highest else {
            return IntensityMix.scaled(mix, lowest: mix, highest: mix)
        }
        return IntensityMix.scaled(mix, lowest: lowest, highest: highest)
    }
}
