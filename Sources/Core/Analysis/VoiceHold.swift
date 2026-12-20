/// Holding the voice on a real mix, the cheap way (ADR 0481): the voice detector reads the
/// harmonic part of each hop's spectrum, `SpectrumSplit`'s split of the newest frame, beside
/// `CentreMask`, so a drum's hit no longer breaks a held voice; and the voice figure's
/// thresholds fall inside the stretches the map's voice layer calls present, and only there.
package enum VoiceHold {
    /// Whether both are on. Off until the held share is measured on the corpus.
    package static let onTheMix = false
    /// The time median the voice's split takes over the newest frame and those before it:
    /// short, so a sung note is harmonic 50 ms after it starts; a hat or a snare's crack, a
    /// few hops long, stays under half of it. A 0.4 s median, the map's, heard each note's first
    /// 0.2 s as percussive and held a line through the drums less than no split.
    static let splitSeconds = 0.1
}
