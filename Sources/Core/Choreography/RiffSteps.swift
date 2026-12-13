import Analysis

/// The riff's own value (99v-c, ADR 0271): the melody's key taken as the riff's figure changes
/// (`RiffReading.changed`), and first once the figure is sure enough to lead, then held. What
/// the riff leads, the shape's lean, the orbs' height and the hue, steps at its changes and
/// stands still between (rule 13), where the melody's own key moves with every note of the
/// figure. Values in, values out.
struct RiffSteps: Equatable, Sendable {
    /// The key held, a MIDI number; nil before the first.
    private(set) var key: Float?

    /// A new track or a seek: the figure heard says nothing of the next.
    mutating func restart() { key = nil }

    /// Hears `riff` and the `melody` it plays at one step.
    mutating func step(riff: RiffReading, melody: MelodyReading) {
        guard melody.key > 0, melody.confidence >= Melody.followed else { return }
        if riff.changed || key == nil && riff.figureConfidence >= TrackerRun.leading {
            key = melody.key
        }
    }
}
