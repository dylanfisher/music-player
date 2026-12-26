/// The visualizer's settings in the Settings window (ADR 0608); what it draws with is the tuning
/// panel's.
public struct VisualizerOptions: Equatable {
    /// Whether the room's lights take the color on screen.
    var lightsRoom: Bool

    public init(lightsRoom: Bool = false) {
        self.lightsRoom = lightsRoom
    }
}
