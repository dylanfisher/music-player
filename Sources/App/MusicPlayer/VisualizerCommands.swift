import Commands
import Visualizer

/// Show Visualizer (ADR 0244): its window reads what the output in use plays.
extension AppDelegate {
    func registerVisualizerCommands(_ dispatcher: CommandDispatcher) {
        dispatcher.handle(.showVisualizer) { [weak self] in self?.visualizer.show() }
    }

    func makeVisualizer() -> Visualizer {
        Visualizer { [weak self] in
            guard let self else { return nil }
            // A network renderer has nothing to tap, and the device output isn't playing then.
            if let rendererOutput { return rendererOutput.playedAudio }
            return output?.playedAudio
        }
    }
}
