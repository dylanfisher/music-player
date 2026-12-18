/// What the audition of looks holds of the director (item 26, ADR 0448, ADR 0449).
extension Director {
    /// Takes the audition's frame: whether its mode is on, and the middle it asks the director
    /// to hold, nil for none. While the mode is on the director makes no change of look of its
    /// own, so the scene, the look and what follows the look's changes (the piano's form, the
    /// snare's answers, the swimmers, the pulse's period) stay as the roll left them, and no
    /// macro-event or field takeover starts; one running ends as it would. A key's look eases
    /// in over N's beat. Hits, bursts, comets, the camera's cuts within its move and the values
    /// the director moves around the rolled base run as they do. While a middle is held the
    /// panel's fixed look waits; when the audition stops asking, the picture eases on from the
    /// middle. Leaving hands every pick back at once; the axes ease back by the hold's bar.
    package mutating func audition(_ audition: LookAudition) {
        looks.asked = audition.middle
        looks.auditioned = audition.isOn
    }
}
