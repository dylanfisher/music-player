import AppKit
import Playback

/// Show Visualizer (ADR 0244): one window of a flock of particles that the music playing
/// moves, made when it opens and dropped when it closes.
@MainActor
public final class Visualizer {
    /// How many frames the snapshot's still steps first, so it shows the flock formed.
    static let snapshotSteps = 600

    private let playedAudio: () -> (any PlayedAudio)?
    private var controller: VisualizerWindow?

    /// `playedAudio` is the played audio of the output in use now, read again each frame.
    public init(playedAudio: @escaping () -> (any PlayedAudio)?) {
        self.playedAudio = playedAudio
    }

    /// The open window, if there is one.
    public var window: NSWindow? { controller?.window }

    /// Opens the window, or brings it to the front.
    public func show() {
        if let controller {
            controller.showWindow(nil)
            return
        }
        let made = VisualizerWindow(playedAudio: playedAudio)
        made.closed = { [weak self, weak made] in
            if self?.controller === made { self?.controller = nil }
        }
        controller = made
        made.showWindow(nil)
    }

    /// The window with a still of the flock in it after `snapshotSteps` frames, and the stats
    /// line, for `--snapshot-of visualizer`: a window snapshot can't read a Metal layer.
    public func snapshotWindow() throws -> NSWindow? {
        guard let view = controller?.view else { return window }
        if !view.model.showsStats { view.toggleStats() }
        try view.showStill(afterSteps: Self.snapshotSteps)
        return window
    }
}
