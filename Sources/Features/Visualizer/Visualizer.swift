import Analysis
import AppKit
import Choreography
import Playback

/// Show Visualizer (ADR 0244): one window of a flock of particles that the music playing
/// moves, made when it opens and dropped when it closes, and Visualizer Tuning, its panel of
/// the values it draws with (ADR 0245), which last as long as the app.
@MainActor
public final class Visualizer {
    /// How many frames the snapshot's still steps first, so it shows the flock formed.
    static let snapshotSteps = 600

    private let playedAudio: () -> (any PlayedAudio)?
    private let track: () -> VisualizedTrack?
    private let song: SongSource?
    private let marks: ListeningMarks?
    private var controller: VisualizerWindow?
    let tuning: TuningPanelModel
    private var panel: TuningPanel?

    /// `playedAudio` is the played audio of the output in use now, and `track` the track
    /// playing, each read again each frame; `song` maps the track playing and says where it is,
    /// for the director's plan (ADR 0249); `marks` are where M and U write the owner's marks,
    /// nil where they mustn't (ADR 0274); `savedTuning` is the tuning panel's values and
    /// presets as the player's config keeps them, and `saveTuning` writes them back (ADR 0248);
    /// `settings`, from `--visualizer-settings`, replaces them for this run and is never saved.
    public init(
        playedAudio: @escaping () -> (any PlayedAudio)?,
        track: @escaping () -> VisualizedTrack?, song: SongSource? = nil,
        marks: ListeningMarks? = nil, savedTuning: SavedTuning,
        saveTuning: @escaping (SavedTuning) throws -> Void,
        settings: VisualizerSettings?
    ) {
        self.playedAudio = playedAudio
        self.track = track
        self.song = song
        self.marks = marks
        tuning =
            settings.map { TuningPanelModel(overriding: $0.values) }
            ?? TuningPanelModel(saved: savedTuning, write: saveTuning)
    }

    /// The open window, if there is one.
    var window: NSWindow? { controller?.window }

    /// The tuning panel, while it's shown.
    var tuningWindow: NSWindow? { panel?.window }

    /// Shows the tuning panel, opening the visualizer too, or hides it.
    public func toggleTuning() {
        if let panel {
            panel.close()
            return
        }
        show()
        let made = TuningPanel(model: tuning) { [weak self] in self?.controller?.view }
        made.closed = { [weak self, weak made] in
            if self?.panel === made { self?.panel = nil }
        }
        tuning.changed = { [weak made] in made?.showValues() }
        panel = made
        made.showWindow(nil)
    }

    /// The tuning panel with its readouts filled in, for `--snapshot-of tuning`.
    public func tuningSnapshotWindow() -> NSWindow? {
        panel?.showReadouts(text: true, chart: true)
        return tuningWindow
    }

    /// Writes the tuning panel's values, before the app quits.
    public func saveTuning() {
        tuning.save()
    }

    /// Opens the window, or brings it to the front.
    public func show() {
        if let controller {
            controller.showWindow(nil)
            return
        }
        let made = VisualizerWindow(
            playedAudio: playedAudio, track: track, song: song, marks: marks, tuning: tuning)
        made.closed = { [weak self, weak made] in
            self?.tuning.save()
            if self?.controller === made { self?.controller = nil }
        }
        made.attached = { [weak self] view in
            view.togglePanel = { [weak self] in self?.toggleTuning() }
            view.frameDrawn = { [weak self] now in self?.panel?.frameDrawn(now) }
            view.panelShown = { [weak self] in self?.panel?.window?.isVisible == true }
        }
        controller = made
        tuning.changed()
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
