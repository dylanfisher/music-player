import Settings
import WindowPlacement

extension AppDelegate {
    /// Every other window opens where it was left, or centered on the main window's screen,
    /// and its frame goes to the state file as it changes (ADR 0158).
    func keepWindowFrames(_ state: StateStore<AppState>, _ saver: LayoutSaver) {
        let placed = PlacedWindows.shared
        placed.frames = state[\.windowFrames].frames.mapValues(\.rect)
        placed.framesChanged = { frames in
            saver.set(\.windowFrames, WindowFrames(frames.mapValues(WindowFrame.init)))
        }
        placed.anchor = { [weak self] in self?.window?.window }
    }
}
