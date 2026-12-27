import Analysis

/// The trackers that count beats, run live (99v-c, ADR 0261).
extension Director {
    /// Hears the melody, the chroma and the drums on the beat clock while it is locked, and in
    /// seconds into the track while it isn't, as `TrackerRun` hears them offline on the grid.
    /// The riff's key steps at its figure's changes (`RiffSteps`).
    mutating func stepTrackers(_ features: LiveFeatures) {
        let beat =
            clock.isLocked
            ? BeatTime(
                beat: Double(clock.beats) + Double(clock.phase),
                beatSeconds: Double(clock.beatSeconds)) : nil
        let seconds = Double(trackSeconds)
        trackers.advance(
            melody: features.melody, chroma: features.pitchClasses, drums: features.drums,
            melodyBeat: beat, drumBeat: beat, melodySeconds: seconds, seconds: seconds)
        if features.isTapped {
            cuts.hear(features, riff: trackers.riff, run: heardSnare.figure.run)
        }
        riffSteps.step(riff: trackers.riff, melody: features.isTapped ? features.melody : .none)
    }
}
