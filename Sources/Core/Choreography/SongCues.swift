import Analysis
import Foundation

/// What the music does above the beat (ADR 0246): a breakdown and the drop that ends it, a
/// surge of level over its long average, and sound after silence. Values in, values out: the
/// bands and level are on the analysis's dB scale, 0 to 1, and each step is given its time.
package struct SongCues {
    package enum Cue: String {
        case drop
        case surge
        case soundAfterSilence = "sound after silence"
    }

    /// How long the low bands' and the level's long averages take to follow, and the level's
    /// short one.
    static let lowAverageSeconds: Float = 8
    static let levelLongSeconds: Float = 16
    static let levelShortSeconds: Float = 1
    /// A breakdown: the low bands this far under their average, and no low onset, for
    /// `breakdownBeats`; a kick pattern with a beat or two between hits stays under it. It ends at the next low onset, the kick coming back, or when they're
    /// within half that. The averages are plain means until they've heard as long as they
    /// average over, and no breakdown starts in the first half of that.
    static let breakdownDrop: Float = 0.2
    static let breakdownBeats: Float = 4
    /// A surge: the level's short average this far over its long one, at most once in
    /// `surgeBeats`, and not again until it has come back under half that.
    static let surgeRise: Float = 0.1
    static let surgeBeats: Float = 16
    /// Silence: the level under `silentLevel` for `silentSeconds`; sound after it, over
    /// `soundLevel` within `Silence.riseSeconds` of leaving it.
    static let silentLevel = IntensityMix.silentLevel
    static let soundLevel: Float = 0.2
    static let silentSeconds: Float = 1.5

    private(set) var isBreakdown = false
    private var lowAverage: Float?
    private var levelLong: Float?
    private var levelShort: Float = 0
    private var belowSeconds: Float = 0
    private var silence = Silence()
    private var sinceSurge: Float = .infinity
    private var isSurging = false
    /// The seconds of sound the averages have taken in.
    private var heard: Float = 0

    /// Steps `dt` with the low bands' mean, the level and whether a low onset rose, at a beat
    /// `beatSeconds` long; the cue this step gave, if any.
    package mutating func advance(
        low: Float, level: Float, lowOnset: Bool, isTapped: Bool, beatSeconds: Float, dt: Float
    ) -> Cue? {
        guard dt > 0 else { return nil }
        let low = isTapped ? low : 0
        let level = isTapped ? level : 0
        sinceSurge += dt
        defer { levelShort += (level - levelShort) * Self.share(dt, Self.levelShortSeconds) }
        switch silence.step(level: level, dt: dt) {
        case .silent, .waiting: return nil
        case .sound: break
        case .soundAfterSilence:
            // The averages start again from the sound, which has nothing to compare with.
            lowAverage = low
            levelLong = level
            levelShort = level
            isBreakdown = false
            belowSeconds = 0
            heard = dt
            return .soundAfterSilence
        }
        let average = lowAverage ?? low
        let long = levelLong ?? level
        if isBreakdown {
            if lowOnset || low > average - Self.breakdownDrop / 2 {
                isBreakdown = false
                belowSeconds = 0
                if lowOnset { return .drop }
            }
            return nil
        }
        heard += dt
        // A plain mean until it has heard as long as it averages over.
        let mean = dt / heard
        lowAverage =
            average + (low - average) * max(Self.share(dt, Self.lowAverageSeconds), mean)
        levelLong = long + (level - long) * max(Self.share(dt, Self.levelLongSeconds), mean)
        let under = low < average - Self.breakdownDrop && !lowOnset
        belowSeconds = under ? belowSeconds + dt : 0
        if belowSeconds >= Self.breakdownBeats * beatSeconds, heard >= Self.lowAverageSeconds / 2 {
            isBreakdown = true
            return nil
        }
        let rise = levelShort - long
        if isSurging {
            isSurging = rise > Self.surgeRise / 2
        } else if rise > Self.surgeRise, sinceSurge >= Self.surgeBeats * beatSeconds {
            sinceSurge = 0
            isSurging = true
            return .surge
        }
        return nil
    }

    /// The share of the way an average with time constant `seconds` moves in `dt`.
    package static func share(_ dt: Float, _ seconds: Float) -> Float {
        1 - exp(-dt / seconds)
    }
}

/// Silence and how it ends, for `SongCues` and `Intensity` alike: the level under
/// `SongCues.silentLevel` for `SongCues.silentSeconds` is silence. A level rising out of it,
/// smoothed, takes a few frames to reach `SongCues.soundLevel`, so the silence waits up to
/// `riseSeconds` for it, and sound that reaches it is sound after silence. Quiet music that
/// stays under it ends the silence when the wait is over, with no cue: it is the same piece
/// going on, not a new start.
struct Silence {
    static let riseSeconds: Float = 0.5

    enum Step {
        /// Under the silent level.
        case silent
        /// Over it after a silence, not yet at sound nor past the wait.
        case waiting
        case sound
        case soundAfterSilence
    }

    private var silentFor: Float = 0
    private var risingFor: Float = 0

    mutating func step(level: Float, dt: Float) -> Step {
        if level < SongCues.silentLevel {
            silentFor += dt
            risingFor = 0
            return .silent
        }
        guard silentFor >= SongCues.silentSeconds else {
            silentFor = 0
            return .sound
        }
        if level > SongCues.soundLevel {
            silentFor = 0
            risingFor = 0
            return .soundAfterSilence
        }
        risingFor += dt
        guard risingFor >= Self.riseSeconds else { return .waiting }
        silentFor = 0
        risingFor = 0
        return .sound
    }
}
