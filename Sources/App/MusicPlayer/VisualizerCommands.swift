import Analysis
import Choreography
import Commands
import Foundation
import Log
import Settings
import SettingsWindow
import Visualizer

private let logger = moduleLogger()

/// Show Visualizer (ADR 0244): its window reads what the output in use plays. Visualizer
/// Tuning (ADR 0245) shows its panel, its values and presets kept in the config file
/// (ADR 0248). Two more put it on every display (ADR 0533). While it's open
/// it maps each track it plays and asks where playback is, for the director's plan
/// (ADR 0249).
extension AppDelegate {
    func registerVisualizerCommands(_ dispatcher: CommandDispatcher) {
        dispatcher.handle(.showVisualizer) { [weak self] in self?.visualizer.show() }
        dispatcher.handle(.visualizerEveryDisplay) { [weak self] in
            self?.visualizer.toggleEveryDisplay()
        }
        dispatcher.handle(.visualizerAcrossDisplays) { [weak self] in
            self?.visualizer.toggleAcrossDisplays()
        }
        dispatcher.handle(.visualizerTuning) { [weak self] in self?.visualizer.toggleTuning() }
    }

    func makeVisualizer() -> Visualizer {
        Visualizer(
            playedAudio: { [weak self] in
                guard let self else { return nil }
                // A network renderer has nothing to tap, and the device output isn't playing
                // then.
                if let rendererOutput { return rendererOutput.playedAudio }
                return output?.playedAudio
            },
            track: { [weak self] in
                guard let track = self?.nowPlaying?.model.track else { return nil }
                return VisualizedTrack(
                    title: track.title, artist: track.artist, album: track.album,
                    date: track.date, genre: track.genre, styles: track.mood, path: track.path)
            },
            song: SongSource(
                map: { [songMapper] path, first in
                    do {
                        return try await songMapper.map(of: path, first: first)
                    } catch {
                        if !(error is CancellationError) {
                            logger.error("couldn't map \(path) for the visualizer: \(error)")
                        }
                        throw error
                    }
                },
                position: { [weak self] in await self?.engine?.playedPosition() },
                timings: { [songMapper] in songMapper.timings(of: $0) },
                upcoming: { [weak self] count in
                    await self?.engine?.upcoming(count).map(\.path) ?? []
                }),
            marks: Self.listeningMarks,
            snapshots: Self.visualizerSnapshots,
            pausePlayback: { [weak self] in self?.dispatcher?.run(.pause) },
            savedTuning: SavedTuning(
                current: settings?[\.visualizerTuning].lines ?? [],
                presets: settings?[\.visualizerTuningPresets].presets ?? [:]),
            saveTuning: { [weak self] saved in
                guard let settings = self?.settings else { throw VisualizerTuningUnsaved() }
                let current = VisualizerTuning(saved.current)
                if settings[\.visualizerTuning] != current {
                    try settings.set(\.visualizerTuning, to: current)
                }
                let presets = VisualizerTuningPresets(saved.presets)
                if settings[\.visualizerTuningPresets] != presets {
                    try settings.set(\.visualizerTuningPresets, to: presets)
                }
            },
            settings: visualizerSettings,
            panelLayout: state?[\.tuningPanel] ?? TuningPanelLayout(),
            savePanelLayout: { [weak self] in self?.saver?.set(\.tuningPanel, $0) },
            light: { [weak self] in self?.lightsWebhook?.send($0) })
    }

    /// Takes what Settings ▸ Visualizer says now; an open window follows at once.
    func applyVisualizerSettings() {
        guard let settings, let madeVisualizer else { return }
        let address = settings[\.visualizerLights] ? settings[\.visualizerLightsAddress] : nil
        if address != lightsWebhook?.address {
            lightsWebhook = address.flatMap { LightsWebhook($0) }
        }
        madeVisualizer.options = VisualizerOptions(
            displays: settings[\.visualizerDisplays],
            frameRateLimit: settings[\.visualizerFrameRate], lightsRoom: lightsWebhook != nil)
    }

    /// The particle count for Settings ▸ Visualizer. The tuning panel's values keep it, with its
    /// presets and snapshots, so both windows show and set the one value (ADR 0608).
    func particlesChoice() -> OutsideChoice {
        OutsideChoice(
            key: Visualizer.particlesKey, title: Visualizer.particlesTitle,
            summary: "Also in Visualizer Tuning. More looks finer and costs more power.",
            choices: Visualizer.particleChoices,
            value: { [weak self] in self?.visualizer.particles ?? "" },
            set: { [weak self] in self?.visualizer.particles = $0 })
    }
}

extension AppDelegate {
    /// Where M and U in the visualizer write the owner's marks (ADR 0274): only in a
    /// development build, beside the corpus, and never under `--home`, whose runs keep their
    /// files in one folder.
    static var listeningMarks: ListeningMarks? {
        #if DEBUG
            MusicPlayer.value(after: .home) == nil ? .standard : nil
        #else
            nil
        #endif
    }
}

extension AppDelegate {
    /// Where a snapshot from the tuning panel is saved (ADR 0377): as the marks, only in a
    /// development build and never under `--home`, with the commit `scripts/bundle` recorded.
    static var visualizerSnapshots: VisualizerSnapshots? {
        #if DEBUG
            MusicPlayer.value(after: .home) == nil
                ? .standard(
                    commit: Bundle.main.object(forInfoDictionaryKey: VisualizerSnapshots.commitKey)
                        as? String) : nil
        #else
            nil
        #endif
    }
}

/// The config file didn't open at launch, so there's nowhere to save the tuning.
private struct VisualizerTuningUnsaved: Error, CustomStringConvertible {
    var description: String { "the config file isn't open" }
}
