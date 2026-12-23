import AppKit
import Choreography
import Metal
import QuartzCore

/// The displays there are, and how the visualizer's windows are shown on them; tests give
/// displays of their own and show nothing.
@MainActor
struct DisplayScreens {
    /// A display, and what its screen shows of light now.
    struct Shown {
        var place: DisplayPlace
        var headroom: Float
    }

    var read: () -> [Shown]
    /// Shows a window in front, with the keys if true.
    var show: (NSWindow, Bool) -> Void
    var hide: (NSWindow) -> Void
    var hasKeys: (NSWindow) -> Bool
    /// Hides the menu bar and the Dock while the app is in front, or shows them again.
    var hideMenus: (Bool) -> Void

    static let live = DisplayScreens(
        read: {
            NSScreen.screens.compactMap { screen in
                screen.place.map {
                    Shown(
                        place: $0,
                        headroom: Float(screen.maximumExtendedDynamicRangeColorComponentValue))
                }
            }
        },
        show: { window, takesKeys in
            if takesKeys { window.makeKeyAndOrderFront(nil) } else { window.orderFront(nil) }
        },
        hide: { $0.orderOut(nil) },
        hasKeys: { $0.isKeyWindow },
        hideMenus: { NSApp.presentationOptions = $0 ? [.autoHideMenuBar, .autoHideDock] : [] })
}

extension NSScreen {
    var displayID: CGDirectDisplayID? {
        deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
    }

    /// Nil for a screen AppKit gives no display's number, on which nothing can be placed.
    var place: DisplayPlace? {
        displayID.map {
            DisplayPlace(
                id: $0, frame: frame, scale: backingScaleFactor,
                framesPerSecond: max(maximumFramesPerSecond, 1))
        }
    }
}

/// A window that fills a display, menu bar and all.
final class DisplayWindow: NSWindow {
    private static let escape: UInt16 = 53

    /// Whether the flock's view is in it, which takes the keys.
    var takesKeys = false
    /// Escape.
    var escaped: () -> Void = {}

    init(frame: NSRect) {
        super.init(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        backgroundColor = .black
        collectionBehavior = .fullScreenNone
        title = VisualizerWindow.title
    }

    override var canBecomeKey: Bool { takesKeys }
    override var canBecomeMain: Bool { takesKeys }

    /// AppKit would move it from under the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == Self.escape { escaped() } else { super.keyDown(with: event) }
    }
}

/// The visualizer full screen on every display (ADR 0533): a window on each, one flock. The
/// flock's view, with its frames and its keys, goes to the fastest display, whose refresh
/// drives them; each other has a layer the same frames draw to.
@MainActor
final class DisplayWindows: NSObject, NSWindowDelegate {
    private let view: VisualizerView
    private(set) var arrangement: DisplayArrangement
    private let screens: DisplayScreens
    /// The display the flock's window was on.
    private let usual: UInt32?
    private(set) var windows: [UInt32: DisplayWindow] = [:]
    /// The displays as last arranged.
    private var places: [DisplayPlace] = []
    /// The display that drives the frames.
    private(set) var driver: UInt32?
    /// The displays whose window AppKit has said is covered.
    private var covered: Set<UInt32> = []
    /// Called for Escape in any window.
    var escaped: () -> Void = {}
    /// Called after what can be seen may have changed.
    var changed: () -> Void = {}

    init(
        view: VisualizerView, arrangement: DisplayArrangement, screens: DisplayScreens,
        usual: UInt32?
    ) {
        self.view = view
        self.arrangement = arrangement
        self.screens = screens
        self.usual = usual
        super.init()
        screens.hideMenus(true)
    }

    /// The window with the flock's view.
    var front: NSWindow? { driver.flatMap { windows[$0] } }

    /// Whether any window can be seen. The view's display is one that can, if any is.
    var isSeen: Bool { windows.keys.contains { !covered.contains($0) } }

    /// The displays besides the driving one, as they are now.
    var states: [OtherDisplay.State] {
        screens.read().filter { $0.place.id != driver && windows[$0.place.id] != nil }.map {
            OtherDisplay.State(
                id: $0.place.id, headroom: $0.headroom, isSeen: !covered.contains($0.place.id))
        }
    }

    func arrange(as arrangement: DisplayArrangement) {
        self.arrangement = arrangement
        places = []
        arrange()
        if let front { screens.show(front, true) }
    }

    /// Makes the windows fit the displays there are now: one that left loses its window, one that
    /// came gets one, and the flock's view moves if another display drives it now. Nothing
    /// happens while the displays are as they were, since each step of the brightness says they
    /// changed (ADR 0422), nor with none, as in the moment one is swapped for another.
    func arrange() {
        let shown = screens.read()
        let now = shown.map(\.place)
        covered.formIntersection(now.map(\.id))
        guard let driving = DisplayPlace.driver(of: now, covered: covered, usual: usual),
            now != places || driving.id != driver
        else { return }
        // Only a window that is new comes to the front: the owner may have put another app's
        // window over one.
        let had = Set(windows.keys)
        let hadKeys = front.map { screens.hasKeys($0) } ?? true
        (places, driver) = (now, driving.id)
        for (id, window) in windows where !now.contains(where: { $0.id == id }) {
            windows[id] = nil
            retire(window)
        }
        var others: [OtherDisplay] = []
        for display in shown {
            let place = display.place
            let window = windows[place.id] ?? makeWindow()
            windows[place.id] = window
            window.setFrame(place.frame, display: false)
            window.takesKeys = place.id == driver
            guard place.id != driver else { continue }
            let part = part(of: place)
            let output = OutputView(device: view.device, part: part, scale: place.scale)
            window.contentView = output
            others.append(
                OtherDisplay(
                    id: place.id, layer: output.output, part: part,
                    refresh: 1 / Double(place.framesPerSecond), headroom: display.headroom))
        }
        // The frames let go of the layers before, and of the part, before the view is resized.
        view.show(part: arrangement == .spanning ? part(of: driving) : nil, on: others)
        guard let front = windows[driving.id] else { return }
        if front.contentView !== view { front.contentView = view }
        for (id, window) in windows where !had.contains(id) { screens.show(window, false) }
        if hadKeys { screens.show(front, true) }
        front.makeFirstResponder(view)
        view.screenChanged()
        changed()
    }

    private func part(of place: DisplayPlace) -> ViewPart {
        switch arrangement {
        case .same: ViewPart(of: place, across: [place])
        case .spanning: ViewPart(of: place, across: places)
        }
    }

    private func makeWindow() -> DisplayWindow {
        let window = DisplayWindow(frame: .zero)
        window.delegate = self
        window.escaped = { [weak self] in self?.escaped() }
        return window
    }

    private func retire(_ window: DisplayWindow) {
        window.delegate = nil
        window.contentView = nil
        screens.hide(window)
    }

    /// Takes every window down; the flock's view is then in none.
    func close() {
        view.show(part: nil, on: [])
        for window in windows.values { retire(window) }
        (windows, driver) = ([:], nil)
        screens.hideMenus(false)
    }

    func windowDidChangeOcclusionState(_ notification: Notification) {
        guard let window = notification.object as? DisplayWindow,
            let id = windows.first(where: { $0.value === window })?.key
        else { return }
        setCovered(id, !window.occlusionState.contains(.visible))
    }

    /// Notes whether a display's window is covered; the frames then come from one that isn't,
    /// since a covered layer has no drawables to give.
    func setCovered(_ id: UInt32, _ isCovered: Bool) {
        if isCovered { covered.insert(id) } else { covered.remove(id) }
        arrange()
        changed()
    }
}

/// The flock on a display that doesn't drive it: a layer in the same format as the flock's
/// view's, which the frames draw to.
private final class OutputView: NSView {
    let output = CAMetalLayer()

    init(device: MTLDevice?, part: ViewPart, scale: Double) {
        super.init(frame: .zero)
        output.device = device
        output.pixelFormat = FlockRenderer.pixelFormat
        output.colorspace = CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3)
        output.wantsExtendedDynamicRangeContent = true
        output.isOpaque = true
        output.contentsScale = scale
        output.drawableSize = CGSize(width: Double(part.size.x), height: Double(part.size.y))
        layer = output
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("built in code, not from a nib") }
}
