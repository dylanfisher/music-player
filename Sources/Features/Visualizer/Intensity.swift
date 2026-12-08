import Foundation

/// How intense this part of the song is, 0 to 1 (ADR 0246): a mix of the level, the low bands
/// and how dense the onsets are, each smoothed over a few seconds so it follows sections and
/// not beats, then scaled between the lowest and highest the mix reached in about the last
/// minute, so a quiet track's chorus still reads as intense, and started over by sound after
/// silence. Values in, values out.
struct Intensity {
    static let smoothingSeconds: Float = 3
    /// Five time constants, so the smoothed mix has settled to under 1% of where it is going
    /// before the range starts from it.
    static let warmupSeconds: Float = 5 * smoothingSeconds
    /// How long the low and high take to forget a value they reached.
    static let memorySeconds: Float = 60
    /// Below this span between the low and the high, the mix is scaled as if it were this
    /// wide about their middle, so a steady track doesn't swing on noise.
    static let narrowest: Float = 0.08
    /// The onsets a second, of all three groups, that count as dense.
    static let denseOnsets: Float = 8
    static let levelShare: Float = 0.45
    static let lowShare: Float = 0.35
    static let onsetShare: Float = 0.2

    private(set) var value: Float = 0.5
    /// Smoothed from 0; the low and high start once they've had `warmupSeconds` to settle,
    /// so neither holds the first frames.
    private var level: Float = 0
    private var low: Float = 0
    /// Onsets a second: a leaky count, and that smoothed again, since each onset steps the
    /// count.
    private var onsetCount: Float = 0
    private var onsetRate: Float = 0
    private var seconds: Float = 0
    private var silentFor: Float = 0
    private var lowest: Float?
    private var highest: Float?

    /// Steps `dt` with the level, the low bands' mean and how many onsets rose in it.
    mutating func advance(level: Float, low: Float, onsets: Int, isTapped: Bool, dt: Float) {
        guard dt > 0 else { return }
        let share = SongCues.share(dt, Self.smoothingSeconds)
        let level = isTapped ? level : 0
        let low = isTapped ? low : 0
        // Sound after silence is a new part of a new track, and the old range is no guide.
        if level < SongCues.silentLevel {
            silentFor += dt
        } else {
            let wasSilent = silentFor >= SongCues.silentSeconds
            silentFor = 0
            if wasSilent, level > SongCues.soundLevel { self = Intensity() }
        }
        self.level += (level - self.level) * share
        self.low += (low - self.low) * share
        onsetCount =
            onsetCount * exp(-dt / Self.smoothingSeconds)
            + Float(isTapped ? onsets : 0) / Self.smoothingSeconds
        onsetRate += (onsetCount - onsetRate) * share
        seconds += dt
        guard seconds >= Self.warmupSeconds else { return }
        let mix =
            Self.levelShare * self.level + Self.lowShare * self.low
            + Self.onsetShare * min(onsetRate / Self.denseOnsets, 1)
        let forget = SongCues.share(dt, Self.memorySeconds)
        let top = highest ?? mix
        let bottom = lowest ?? mix
        highest = max(mix, top + (mix - top) * forget)
        lowest = min(mix, bottom + (mix - bottom) * forget)
        let span = highest! - lowest!
        value =
            span >= Self.narrowest
            ? (mix - lowest!) / span
            : 0.5 + (mix - (highest! + lowest!) / 2) / Self.narrowest
        value = min(max(value, 0), 1)
    }
}
