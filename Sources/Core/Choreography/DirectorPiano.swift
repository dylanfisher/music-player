import Analysis

extension Director {
    /// The piano's glints (ADR 0253), on while the piano holds or one voice carries the track
    /// (ADR 0432): its lead the highest of the piano's held confidence, the melody's and the
    /// reading's share of a solo instrument, with no kick heard. Out of line, so `step`'s
    /// frame stays small.
    @inline(never)
    mutating func stepPiano(
        _ direction: inout Direction, features: LiveFeatures, dt: Float, base: TuningValues
    ) {
        let solo = plan?.reading.mix[.soloInstrument] ?? 0
        piano.hear(
            lead: max(piano.confidence, melody.confidence, solo), drums: heardKick.hearing)
        direction.glints = piano.step(
            features, dt: dt, amount: base.float(.pianoNotes), level: intensity.value)
    }
}
