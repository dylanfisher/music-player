import Analysis

extension Director {
    /// The piano's glints (ADR 0253), on while the piano holds or one voice carries the track
    /// (ADR 0432): its lead the highest of the piano's held confidence, the melody's and the
    /// reading's share of a solo instrument, with no kick heard; and what each note does to
    /// the form, drawn with each look (ADR 0441). Out of line, so `step`'s frame stays small.
    @inline(never)
    mutating func stepPiano(
        _ direction: inout Direction, features: LiveFeatures, dt: Float, base: TuningValues
    ) {
        let solo = plan?.reading.mix[.soloInstrument] ?? 0
        piano.hear(
            lead: max(piano.confidence, melody.confidence, solo), drums: heardKick.hearing)
        // Each note's place moved toward the side the mid group is panned to (ADR 0444).
        direction.glints = stereo.show.shifted(
            piano.step(
                features, dt: dt, amount: base.float(.pianoNotes), level: intensity.value))
        // Piano Answers chooses between two behaviours for the owner to compare, so the
        // director takes it as the panel has it and directs the kinds within it.
        let answers = base.float(.pianoAnswers)
        piano.form.follow(seed: trackSeed, changes: looks.changes, formation: looks.look.formation)
        piano.form.answer(
            keys: piano.laneKeys, struck: piano.laneStruck, strikes: piano.strikeCount, dt: dt,
            lever: answers, lead: piano.lead.share * min(answers, 1))
        direction.pianoLanes = answers > 0 ? piano.form.lanes : .glints
    }
}
