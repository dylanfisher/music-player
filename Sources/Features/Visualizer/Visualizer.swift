import Analysis
import AppKit
import Choreography
import Playback
import Settings

/// Show Visualizer (ADR 0244): one window of a flock of particles that the music playing
/// moves, made when it opens and dropped when it closes, and Visualizer Tuning, its panel of
/// the values it draws with (ADR 0245), which last as long as the app. In a development build
/// the panel's Take Snapshot and K in the window keep the frame with the owner's note
/// (ADR 0377).
@MainActor
public final class Visualizer {
    /// How often the room's lights are sent the color.
    static let lightSeconds = 0.5
    private var litAt = -Double.infinity
    private var lightTurn = LightTurn()

    /// How many frames the snapshot's still steps first, so it shows the flock formed.
    static let snapshotSteps = 600

    private let playedAudio: () -> (any PlayedAudio)?
    private let track: () -> VisualizedTrack?
    private let song: SongSource?
    private let marks: ListeningMarks?
    private let snapshots: VisualizerSnapshots?
    private let pausePlayback: () -> Void
    private let light: (LightTurn.Send) -> Void
    /// What Settings ▸ Visualizer says now, which an open window follows at once.
    public var options = VisualizerOptions() {
        didSet { if options != oldValue { applyOptions() } }
    }
    private var controller: VisualizerWindow?
    let tuning: TuningPanelModel
    private var panel: TuningPanel?
    /// How the tuning panel was left, which it opens to again.
    private var panelLayout: TuningPanelLayout
    private let savePanelLayout: (TuningPanelLayout) -> Void
    /// Where each window takes the flock's pipelines from; tests replace it.
    var pipelines: FlockPipelineSource = FlockPipelines.built(for:)
    /// Where each window takes its display link from; tests replace it.
    var displayLinks: DisplayLinkMaker = CoreVideoLink.make
    /// The displays there are, and how windows are shown on them; tests replace it.
    var screens = DisplayScreens.live
    /// Asks for a snapshot's note, and shows why one wasn't saved; tests replace them.
    var askNote: @MainActor (NSWindow?, Data, @escaping (String?) -> Void) -> Void =
        SnapshotNote.ask
    var showProblem: @MainActor (NSWindow?, String) -> Void = SnapshotNote.showProblem

    /// `playedAudio` is the played audio of the output in use now, and `track` the track
    /// playing, each read again each frame; `song` maps the track playing and says where it is,
    /// for the director's plan (ADR 0249); `marks` are where M and U write the owner's marks,
    /// nil where they mustn't (ADR 0274); `snapshots` are where a snapshot is saved, nil where
    /// none may be, and `pausePlayback` pauses the song for one (ADR 0377); `savedTuning` is the tuning panel's values and
    /// presets as the player's config keeps them, and `saveTuning` writes them back (ADR 0248);
    /// `settings`, from `--visualizer-settings`, replaces them for this run and is never saved;
    /// `panelLayout` is how the tuning panel was left, collapsed or not and its sections open,
    /// as the state file keeps it, and `savePanelLayout` writes it back; `light` takes what
    /// the room's lights are to be sent, while a song plays and `options` light the room.
    public init(
        playedAudio: @escaping () -> (any PlayedAudio)?,
        track: @escaping () -> VisualizedTrack?, song: SongSource? = nil,
        marks: ListeningMarks? = nil, snapshots: VisualizerSnapshots? = nil,
        pausePlayback: @escaping () -> Void = {}, savedTuning: SavedTuning,
        saveTuning: @escaping (SavedTuning) throws -> Void,
        settings: VisualizerSettings?, panelLayout: TuningPanelLayout = TuningPanelLayout(),
        savePanelLayout: @escaping (TuningPanelLayout) -> Void = { _ in },
        light: @escaping (LightTurn.Send) -> Void = { _ in }
    ) {
        self.light = light
        self.panelLayout = panelLayout
        self.savePanelLayout = savePanelLayout
        self.playedAudio = playedAudio
        self.track = track
        self.song = song
        self.marks = marks
        self.snapshots = snapshots
        self.pausePlayback = pausePlayback
        tuning =
            settings.map { TuningPanelModel(overriding: $0.values) }
            ?? TuningPanelModel(saved: savedTuning, write: saveTuning)
    }

    /// The open window, if there is one; on every display, the one that takes the keys.
    var window: NSWindow? { controller?.front }

    /// The tuning panel, while it's shown.
    var tuningWindow: NSWindow? { panel?.window }

    /// Shows the tuning panel, opening the visualizer too, or hides it.
    public func toggleTuning() {
        if let panel {
            panel.close()
            return
        }
        show()
        let made = TuningPanel(
            model: tuning, layout: panelLayout,
            takeSnapshot: snapshots.map { _ in { [weak self] in self?.takeSnapshot() } }
        ) { [weak self] in self?.controller?.view }
        made.closed = { [weak self, weak made] in
            if self?.panel === made { self?.panel = nil }
        }
        made.layoutChanged = { [weak self] layout in
            self?.panelLayout = layout
            self?.savePanelLayout(layout)
        }
        tuning.changed = { [weak made] in made?.showValues() }
        panel = made
        made.showWindow(nil)
    }

    /// The tuning panel with its readouts filled in, for `--snapshot-of tuning`, once the flock
    /// has attached; throws if it didn't.
    public func tuningSnapshotWindow() async throws -> NSWindow? {
        _ = try await attachedView()
        panel?.showReadouts(text: true, chart: true)
        return tuningWindow
    }

    /// The flock's view once it has attached (ADR 0284), or why there's none: a snapshot taken
    /// before would show the preparing line.
    private func attachedView() async throws -> VisualizerView {
        guard let controller else {
            throw VisualizerError(description: "The visualizer's window isn't open.")
        }
        await controller.opening?.value
        guard let view = controller.view else {
            throw VisualizerError(description: "The visualizer's flock didn't attach.")
        }
        return view
    }

    /// Writes the tuning panel's values, before the app quits.
    public func saveTuning() {
        tuning.save()
    }

    /// The particle count's key among the settings, its title, and what it can be: a count, or the
    /// device's tier.
    public static let particlesKey = "visualizer.tuning.\(Tune.particles.rawValue)"
    public static let particlesTitle = Tune.particles.label
    public static let particleChoices: [SettingKind.Choice] = {
        guard case .choice(let options, _) = Tune.particles.kind else {
            preconditionFailure("the particle count isn't a choice")
        }
        return options.map { SettingKind.Choice(rawValue: $0.id, title: $0.label) }
    }()

    /// The particle count as `particleChoices` names it: the tuning panel's value, saved with it.
    public var particles: String {
        get { tuning.values.text(of: .particles) }
        set {
            tuning.set(.particles, text: newValue)
            tuning.save()
        }
    }

    /// Opens the visualizer where `options` say, or brings it to the front.
    public func show() {
        if let controller { return controller.showWindow(nil) }
        open()
        if let arrangement = options.arrangement { controller?.toggleDisplays(arrangement) }
    }

    /// Opens the window.
    private func open() {
        let made = VisualizerWindow(
            playedAudio: playedAudio, track: track, song: song, marks: marks, tuning: tuning,
            displayLinks: displayLinks, screens: screens, pipelines: pipelines)
        made.closed = { [weak self, weak made] in
            self?.tuning.save()
            if self?.controller === made { self?.controller = nil }
        }
        made.attached = { [weak self] view in
            view.togglePanel = { [weak self] in self?.toggleTuning() }
            view.takeSnapshot = { [weak self] in self?.takeSnapshot() }
            view.keepLook = { [weak self] in self?.keepLook($0) }
            view.recallLook = { [weak self] in self?.recallLook($0) }
            view.auditions = self?.snapshots != nil
            view.frameDrawn = { [weak self, weak view] now in
                self?.panel?.frameDrawn(now)
                self?.lightRoom(
                    view?.screenColor, playing: view?.isPlaying == true, now: now)
            }
            view.panelShown = { [weak self] in self?.panel?.window?.isVisible == true }
            // A development build's long frames go to a file beside its snapshots too.
            if let snapshots = self?.snapshots { view.logFrames(to: .beside(snapshots)) }
            self?.applyOptions()
        }
        controller = made
        tuning.changed()
        made.showWindow(nil)
    }

    private func applyOptions() {
        controller?.view?.samplesScreen = options.lightsRoom
        controller?.view?.frameRateLimit = options.frameRateLimit.framesPerSecond
    }

    /// Has `lightTurn` send the room's lights `color`, the one on screen, or not, every
    /// `lightSeconds`.
    func lightRoom(_ color: LightColor?, playing: Bool, now: Double) {
        guard options.lightsRoom, let color, playing, now - litAt >= Self.lightSeconds else {
            return
        }
        litAt = now
        if let send = lightTurn.take(color, at: now) { light(send) }
    }

    /// Shows the same picture on every display, or goes back to the window (ADR 0533).
    public func toggleEveryDisplay() { toggle(.same) }

    /// Shows one picture across all the displays, or goes back to the window (ADR 0533).
    public func toggleAcrossDisplays() { toggle(.spanning) }

    private func toggle(_ arrangement: DisplayArrangement) {
        if controller == nil { open() }
        controller?.toggleDisplays(arrangement)
    }

    /// The window with a still of the flock in it after `snapshotSteps` frames, and the stats
    /// line, for `--snapshot-of visualizer`: a window snapshot can't read a Metal layer. Waits
    /// for the flock to attach, and throws if it didn't.
    public func snapshotWindow() async throws -> NSWindow? {
        let view = try await attachedView()
        if !view.model.showsStats { view.toggleStats() }
        try view.showStill(afterSteps: Self.snapshotSteps)
        return window
    }

    static let noSnapshots =
        "no snapshot: snapshots are kept only in a development build, not under --home"

    /// The panel's Take Snapshot and K (ADR 0377): pauses the song, keeps the next frame drawn
    /// and what the director, camera and reading were at it, and asks for a note; Save writes
    /// the snapshot, Cancel writes nothing, and the song stays paused either way. What went
    /// wrong is shown in a box; a snapshot saved is noted in the director's log. During an
    /// audition its values are the audition's, which the frame was drawn with (ADR 0448).
    func takeSnapshot() {
        guard let view = controller?.view else {
            return showProblem(window, "Open the visualizer to take a snapshot.")
        }
        guard let snapshots else { return view.note(Self.noSnapshots) }
        let taken = Date()
        let values = tuning.values
        let wasPlaying = view.isPlaying
        pausePlayback()
        view.capture { [weak self] result, playing, seconds in
            guard let self else { return }
            let capture: FrameCapture
            switch result {
            case .success(let made): capture = made
            case .failure(let error): return showProblem(window, "\(error)")
            }
            askNote(window, capture.png) { note in
                guard let note else { return }
                let snapshot = VisualizerSnapshot(
                    note: note, taken: taken, commit: snapshots.commit,
                    track: playing.map {
                        VisualizerSnapshot.Track(
                            path: $0.path, artist: $0.artist, title: $0.title, seconds: seconds)
                    }, tuning: capture.tuning ?? values,
                    frame: view.noting(capture.frame, playing: wasPlaying))
                snapshots.save(snapshot, png: capture.png) { saved in
                    Task { @MainActor in self.snapshotSaved(saved) }
                }
            }
        }
    }

    /// Y and X in the window (ADR 0447): keeps the next frame drawn, with the look auditioned
    /// on it and the values it was drawn with, as a keep with `verdict` in the keeps' folder,
    /// without pausing the song. The director's log says where it went, or why there's none,
    /// and the window's label says "kept" or "rejected" once it is saved (ADR 0449).
    func keepLook(_ verdict: LookKeep.Verdict) {
        guard let view = controller?.view else { return }
        guard let keeps = snapshots?.keeps else { return view.note(VisualizerView.noAudition) }
        let taken = Date()
        let wasPlaying = view.isPlaying
        view.capture { result, playing, seconds in
            let capture: FrameCapture
            switch result {
            case .success(let made): capture = made
            case .failure(let error): return view.note("no keep: \(error)")
            }
            guard let genes = capture.genes, let tuning = capture.tuning else {
                return view.note("no keep: no look is auditioned; R, G or 1 to 9 starts one")
            }
            let snapshot = VisualizerSnapshot(
                note: "", taken: taken, commit: keeps.commit,
                track: playing.map {
                    VisualizerSnapshot.Track(
                        path: $0.path, artist: $0.artist, title: $0.title, seconds: seconds)
                }, tuning: tuning, frame: view.noting(capture.frame, playing: wasPlaying))
            let keep = LookKeep(
                verdict: verdict, genes: genes, snapshot: snapshot, middle: capture.middle,
                bred: capture.bred)
            keeps.save(keep, png: capture.png) { saved in
                Task { @MainActor in
                    switch saved {
                    case .success(let folder):
                        view.note("look \(verdict.rawValue) in \(folder.path)")
                        view.show(.verdict(verdict, genes: genes))
                    case .failure(let error): view.note("couldn't save the keep: \(error)")
                    }
                }
            }
        }
    }

    /// How many kept looks the keys 1 to 9 name.
    static let recallable = 9

    /// 1 to 9 in the window (ADR 0448): recalls the look kept `number`th most recently, 1 the
    /// newest, into the audition's slot filled longer ago. The director's log names it by its
    /// track and the time into it, or says why there's none.
    func recallLook(_ number: Int) {
        guard let view = controller?.view else { return }
        guard let keeps = snapshots?.keeps else { return view.note(VisualizerView.noAudition) }
        keeps.recentKept(Self.recallable) { result in
            Task { @MainActor in
                let kept: [(name: String, keep: LookKeep)]
                switch result {
                case .success(let read): kept = read
                case .failure(let error): return view.note("no recall: \(error)")
                }
                guard number <= kept.count else {
                    return view.note("no recall: \(kept.count) looks are kept, not \(number)")
                }
                let (name, keep) = kept[number - 1]
                let genes: LookGenes
                do { genes = try keep.look() } catch {
                    return view.note("no recall: the keep \(name) has \(error)")
                }
                let recalled = LookAudition.Recalled(
                    keep: name, genes: genes, label: Self.label(number, keep, name),
                    title: Self.title(keep, name))
                view.audition(.recall(recalled))
            }
        }
    }

    /// What the director's log calls a recalled keep: its key, the track and the time into it,
    /// and its folder.
    static func label(_ number: Int, _ keep: LookKeep, _ name: String) -> String {
        guard keep.snapshot.track != nil else { return "\(number) (\(name))" }
        return "\(number), \(title(keep, name)) (\(name))"
    }

    /// What the window's label calls a recalled keep (ADR 0449): the track and the time into
    /// it, or with no track its folder.
    static func title(_ keep: LookKeep, _ name: String) -> String {
        guard let track = keep.snapshot.track else { return name }
        let time = track.seconds.map { String(format: " %d:%02d", Int($0) / 60, Int($0) % 60) }
        return track.title + (time ?? "")
    }

    /// Notes where a snapshot went, or shows why it didn't save.
    private func snapshotSaved(_ saved: Result<URL, any Error>) {
        switch saved {
        case .success(let folder): controller?.view?.note("snapshot saved in \(folder.path)")
        case .failure(let error): showProblem(window, "Couldn't save it: \(error)")
        }
    }
}
