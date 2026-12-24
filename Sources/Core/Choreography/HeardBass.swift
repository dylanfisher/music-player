import Analysis
import Foundation

/// The bass line's notes as they sound (ADR 0542), from the bass's pitch the analysis reads each
/// hop (`SweepReading.bassHz`) and the low bands. A pitch held steady for `steadySeconds` that
/// isn't the note sounding is a new note, and so is the lows rising again on the same pitch
/// with no kick heard. A bass with too few harmonics to have a pitch, as a sine has, is a rise in
/// the lows that no kick made and that lasts, its pitch about where the lows are loudest. Each
/// note sounds until its pitch or its lows are gone. Values in, values out.
struct HeardBass {
    /// The scale a note's pitch is on: 0 at 30 Hz to 1 at 250 Hz, as the map's course of it
    /// (`DeepMap.bassPitch`).
    static let lowestHz: Float = 30
    static let octaves: Float = 3.06
    /// How long a pitch holds to be a note's, how far it may drift meanwhile, and how far
    /// another note's is from it, in octaves: half a semitone and three quarters of one.
    static let steadySeconds: Float = 0.04
    static let steadyOctaves: Float = 1.0 / 24
    static let noteOctaves: Float = 1.0 / 16
    /// How long a pitch may be lost, as under a kick, before its note has ended.
    static let lostSeconds: Float = 0.12
    /// A rise in the lows that strikes a note; the time it has to last to be a bass's and the
    /// share of it that has to be left then, since a kick the tracker missed has fallen; how
    /// close to a kick it is the kick's; and how far under its loudest a note with no pitch ends.
    static let rise: Float = 0.08
    static let lastsSeconds: Float = 0.07
    static let lastsShare: Float = 0.75
    static let kickSeconds: Float = 0.07
    static let fall: Float = 0.14
    /// The lows under which there is no bass, and the seconds the level they rise from follows
    /// them up over.
    static let quiet: Float = 0.3
    static let troughSeconds: Float = 0.4

    /// The pitch of the note sounding, 0 to 1, nil with none, and how long it has sounded.
    private(set) var pitch: Float?
    private(set) var seconds: Float = 0
    private var hasPitch = false
    /// The pitch read now, in octaves over `lowestHz`, how long it has held, and since it was
    /// last read.
    private var candidate: Float = 0
    private var steady: Float = 0
    private var lost = Float.infinity
    private var trough: Float = 1
    private var loudest: Float = 0
    /// How long a rise with no pitch yet has lasted, the level it rose from and its loudest, nil
    /// with none.
    private var rising: (seconds: Float, from: Float, to: Float)?
    private var sinceKick = Float.infinity

    /// Steps `dt` on `features` and returns the pitch of a note that starts now, 0 to 1.
    mutating func step(_ features: LiveFeatures, dt: Float) -> Float? {
        guard features.isTapped, dt > 0 else { return nil }
        sinceKick = features.drums.isKick ? 0 : sinceKick + dt
        let low = Orbs.lowMean(features.bands)
        read(features.sweep.bassHz, dt: dt)
        seconds += dt
        let from = trough
        let rose = low - trough >= Self.rise && low >= Self.quiet
        trough = min(low, trough + (low - trough) * SongCues.share(dt, Self.troughSeconds))
        loudest = max(loudest, low)
        if pitch != nil,
            low < Self.quiet
                || (hasPitch ? lost > Self.lostSeconds : true)
                    && low < loudest - Self.fall
                || hasPitch && lost > 2 * Self.lostSeconds
        {
            pitch = nil
        }
        let read = lost == 0 && steady >= Self.steadySeconds && low >= Self.quiet
        if read, pitch.map({ abs($0 * Self.octaves - candidate) >= Self.noteOctaves }) ?? true {
            return start(candidate / Self.octaves, low: low, hasPitch: true)
        }
        // The lows rising again: the same note struck again, or one with no pitch to read.
        if rose, rising == nil, seconds > Self.kickSeconds { rising = (0, from, low) }
        guard var risen = rising else { return nil }
        risen.seconds += dt
        risen.to = max(risen.to, low)
        if sinceKick <= Self.kickSeconds
            || low - risen.from < Self.lastsShare * (risen.to - risen.from)
        {
            rising = nil
            return nil
        }
        rising = risen
        guard risen.seconds >= Self.lastsSeconds else { return nil }
        return start(
            read ? candidate / Self.octaves : Self.middle(features.bands), low: low,
            hasPitch: read)
    }

    private mutating func start(_ at: Float, low: Float, hasPitch: Bool) -> Float {
        let at = min(max(at, 0), 1)
        (pitch, seconds, loudest, trough, rising) = (at, 0, low, low, nil)
        self.hasPitch = hasPitch
        return at
    }

    private mutating func read(_ hz: Float, dt: Float) {
        guard hz > 0 else {
            lost += dt
            if lost > Self.steadySeconds { steady = 0 }
            return
        }
        let octaves = max(log2(hz / Self.lowestHz), 0)
        steady = abs(octaves - candidate) <= Self.steadyOctaves ? steady + dt : 0
        // Followed slowly while steady, so a slide is a run of notes and vibrato is none.
        candidate = steady > 0 ? candidate + 0.2 * (octaves - candidate) : octaves
        lost = 0
    }

    /// Where the lows of `bands` are loudest, on a pitch's scale.
    static func middle(_ bands: SIMD16<Float>) -> Float {
        var (sum, weights): (Float, Float) = (0, 0)
        for band in Orbs.lowBands {
            let weight = pow(max(bands[band], 0), 6)
            sum += weight * (Float(band) + 0.5) / Float(Orbs.lowBands.count)
            weights += weight
        }
        return weights > 0 ? sum / weights : 0
    }
}
