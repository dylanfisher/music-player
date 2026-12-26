import Choreography
import Settings

/// The visualizer's settings in the Settings window (ADR 0608); what it draws with is the tuning
/// panel's.
public struct VisualizerOptions: Equatable {
    /// Where it opens; an open one stays where it is.
    var displays: VisualizerDisplays
    var frameRateLimit: FrameRateLimit
    /// Whether the room's lights take the color on screen.
    var lightsRoom: Bool

    public init(
        displays: VisualizerDisplays = .window, frameRateLimit: FrameRateLimit = .display,
        lightsRoom: Bool = false
    ) {
        (self.displays, self.frameRateLimit) = (displays, frameRateLimit)
        self.lightsRoom = lightsRoom
    }

    /// Nil for the window.
    var arrangement: DisplayArrangement? {
        switch displays {
        case .window: nil
        case .every: .same
        case .across: .spanning
        }
    }
}
