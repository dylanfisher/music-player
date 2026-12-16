import Analysis
import AppKit
import Choreography
import Metal
import Playback
import SleepAssertion
import WindowPlacement

/// Where the window takes the flock's pipelines from, off the main actor (ADR 0284).
typealias FlockPipelineSource = @Sendable (MTLDevice) async throws -> FlockPipelines

/// Show Visualizer's window (ADR 0244): it taps the output while it's open and draws while it
/// can be seen. It shows at once, with the preparing line until the flock's pipelines are
/// compiled (ADR 0284). Closing it drops the view, and with it the renderer and every Metal
/// resource, and turns the tap off.
@MainActor
final class VisualizerWindow: NSWindowController, NSWindowDelegate {
    static let title = "Visualizer"
    /// Shown where the flock will be while its pipelines compile.
    static let preparing = "Preparing the visualizer…"

    /// The flock's view, once it is attached.
    private(set) var view: VisualizerView?
    /// Waits for the pipelines and attaches the flock; closing the window cancels it.
    private(set) var opening: Task<Void, Never>?
    /// Whether the window was shown and not yet closed.
    private var isOpen = false
    /// Each observer, with the center it observes.
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private let displayAwake: DisplayAwake
    /// Called with the flock's view when it is attached, on a later turn than the init's.
    var attached: (VisualizerView) -> Void = { _ in }
    /// Called once the window has closed.
    var closed: () -> Void = {}

    init(
        playedAudio: @escaping () -> (any PlayedAudio)?, track: @escaping () -> VisualizedTrack?,
        song: SongSource? = nil, marks: ListeningMarks? = nil, tuning: TuningPanelModel,
        sleepAssertions: SleepAssertionCalls = .live,
        displayLinks: @escaping DisplayLinkMaker = CoreVideoLink.make,
        pipelines: @escaping FlockPipelineSource = FlockPipelines.built(for:)
    ) {
        displayAwake = DisplayAwake(calls: sleepAssertions)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 960, height: 600),
            styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered,
            defer: false)
        window.title = Self.title
        window.minSize = NSSize(width: 320, height: 200)
        window.isReleasedWhenClosed = false
        window.backgroundColor = .black
        // A pause or an A/B hold belongs to the window it was made in: the model outlives it.
        tuning.isPaused = false
        tuning.showsDefaults = false
        super.init(window: window)
        window.delegate = self
        window.contentView = makeContent(
            playedAudio, track, song, marks, tuning, displayLinks, pipelines)
        window.keepsFrame(as: Self.title)
        // A display waking or arriving may be the first to draw to, or may leave the link
        // stopped: the view makes it, or after a wake restarts it. The screens' parameters
        // change with each step of the brightness too (ADR 0422).
        let screens: [(NotificationCenter, Notification.Name, woke: Bool)] = [
            (.default, NSApplication.didChangeScreenParametersNotification, false),
            (NSWorkspace.shared.notificationCenter, NSWorkspace.screensDidWakeNotification, true),
        ]
        observers = screens.map { center, name, woke in
            (
                center,
                center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.view?.screenChanged(woke: woke) }
                }
            )
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("built in code, not from a nib") }

    /// The preparing line until the flock's pipelines are compiled, or, when the GPU can't draw
    /// it, why. `opening` has them compiled off the main actor and attaches the flock.
    private func makeContent(
        _ playedAudio: @escaping () -> (any PlayedAudio)?,
        _ track: @escaping () -> VisualizedTrack?, _ song: SongSource?,
        _ marks: ListeningMarks?, _ tuning: TuningPanelModel,
        _ displayLinks: @escaping DisplayLinkMaker, _ pipelines: @escaping FlockPipelineSource
    ) -> NSView {
        let device: MTLDevice
        do {
            device = try FlockRenderer.systemDevice()
        } catch {
            return Self.line("\(error)")
        }
        opening = Task { [weak self] in
            let made: FlockPipelines
            do {
                made = try await pipelines(device)
            } catch {
                guard let self, !Task.isCancelled else { return }
                self.window?.contentView = Self.line("\(error)")
                return
            }
            // A window closed meanwhile drops them; the cache keeps them for the next.
            guard let self, !Task.isCancelled else { return }
            self.attach(made, device, playedAudio, track, song, marks, tuning, displayLinks)
        }
        return Self.line(Self.preparing)
    }

    /// Puts the flock's view, drawn with `pipelines`, in the window, or why it can't be drawn.
    private func attach(
        _ pipelines: FlockPipelines, _ device: MTLDevice,
        _ playedAudio: @escaping () -> (any PlayedAudio)?,
        _ track: @escaping () -> VisualizedTrack?, _ song: SongSource?,
        _ marks: ListeningMarks?, _ tuning: TuningPanelModel,
        _ displayLinks: @escaping DisplayLinkMaker
    ) {
        do {
            let tier = FlockRenderer.particleCount(for: device)
            let renderer = try FlockRenderer(
                device: device, particleCount: tuning.effective.particles(tier: tier),
                pipelines: pipelines)
            renderer.tuning = tuning.effective
            let made = VisualizerView(
                renderer: renderer, playedAudio: playedAudio, track: track, song: song,
                marks: marks, tuning: tuning, tier: tier,
                ticks: try DisplayTicks(makeLink: displayLinks))
            view = made
            window?.contentView = made
            attached(made)
        } catch {
            window?.contentView = Self.line("\(error)")
            return
        }
        guard isOpen, let view, let window else { return }
        window.makeFirstResponder(view)
        view.screenChanged()
        update()
    }

    /// A line of text where the flock would be: the preparing line, or an error.
    private static func line(_ text: String) -> NSView {
        let label = NSTextField(wrappingLabelWithString: text)
        label.textColor = .white
        label.font = .monospacedSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
        let content = NSView()
        label.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 16),
            label.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -16),
            label.topAnchor.constraint(equalTo: content.topAnchor, constant: 16),
        ])
        return content
    }

    override func showWindow(_ sender: Any?) {
        isOpen = true
        super.showWindow(sender)
        guard let window else { return }
        if let view {
            window.makeFirstResponder(view)
            view.screenChanged()
        }
        update()
    }

    private func update() {
        guard let window else { return }
        let visible = window.occlusionState.contains(.visible)
        displayAwake.update(open: true, visible: visible, miniaturized: window.isMiniaturized)
        view?.update(open: true, visible: visible, miniaturized: window.isMiniaturized)
    }

    func windowDidChangeOcclusionState(_ notification: Notification) { update() }
    func windowDidMiniaturize(_ notification: Notification) { update() }
    func windowDidDeminiaturize(_ notification: Notification) { update() }
    func windowDidChangeScreen(_ notification: Notification) { view?.screenChanged() }

    func windowWillClose(_ notification: Notification) {
        isOpen = false
        opening?.cancel()
        view?.update(open: false, visible: false, miniaturized: false)
        displayAwake.update(open: false, visible: false, miniaturized: false)
        for (center, observer) in observers { center.removeObserver(observer) }
        observers = []
        window?.contentView = nil
        view = nil
        closed()
    }
}
