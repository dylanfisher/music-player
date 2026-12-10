import Foundation

/// The director's readout for the panel and its pure helpers, apart from the step.
extension Director {
    /// The tempo, the beat, bar and phrase; the formation, palette and intensities; the
    /// character; and the last event, as four lines for the panel's readouts, so the longest event keeps the
    /// panel at the width its other lines set.
    package var readout: [String] {
        let beats = clock.beats
        return [
            String(
                format: "%.1f BPM%@  beat %d bar %d phrase %d", clock.bpm,
                clock.isLocked ? " locked" : "", beats % Self.barBeats + 1,
                beats / Self.barBeats + 1, beats / phraseBeats + 1),
            String(
                format: "%@ %@  intensity %.2f fast %.2f", looks.look.formation.rawValue,
                looks.look.palette.rawValue, intensity.value, intensity.fast),
            "character " + character.traits.description,
            "last " + (lastEvent?.description ?? "–"),
        ]
    }

    /// A seed for the picks from `track` and the time `date`, an FNV-1a hash of both.
    package static func seed(_ track: VisualizedTrack?, at date: Date) -> UInt32 {
        var hash: UInt32 = 2_166_136_261
        let seconds = UInt64(max(date.timeIntervalSince1970, 0))
        for byte in Array((track?.description ?? "").utf8)
            + withUnsafeBytes(of: seconds, Array.init)
        {
            hash = (hash ^ UInt32(byte)) &* 16_777_619
        }
        return hash
    }

    /// Whether a sample a beat apart is due after `seconds` since the last, and the seconds
    /// left toward the next: the remainder carries over, so the samples keep a beat apart at
    /// any frame rate, and never more than a beat of it, so a stall doesn't sample in a burst.
    package static func sample(_ seconds: Float, every beat: Float) -> (due: Bool, left: Float) {
        seconds >= beat ? (true, min(seconds - beat, beat)) : (false, seconds)
    }
}
