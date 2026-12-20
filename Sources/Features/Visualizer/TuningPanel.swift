import AppKit
import Choreography
import Settings
import WindowPlacement

/// Visualizer Tuning (ADR 0245): a floating panel that doesn't take the app's focus, so the
/// visualizer keeps drawing and the panel can sit on another screen. Its rows are built from
/// the registry; above them sit the frames' readouts, a frame-time chart, the audio meters and
/// the song strip. In a development build Take Snapshot keeps the frame with a note (ADR 0377).
/// Narrow enough to sit beside the visualizer on a laptop: a search and Changed Only pick the
/// rows, and the chevron in its title bar, a double click on the title bar or Command-M
/// collapses it to the title bar. The logic is `TuningPanelModel`'s; this only shows it and
/// passes on what's clicked.
@MainActor
final class TuningPanel: NSWindowController, NSWindowDelegate {
    static let title = "Tuning"
    static let size = NSSize(width: 330, height: 780)
    static let minSize = NSSize(width: 290, height: 360)
    /// The director's log, a fixed height inside the scrolling sections.
    static let logHeight: CGFloat = 150
    /// The most a row's label takes, which every parameter's label and unit fit in; a
    /// narrower panel cuts labels in the middle.
    static let labelWidth: CGFloat = 160
    /// The share of a row its label's column takes, up to `labelWidth`.
    static let labelShare: CGFloat = 0.4
    /// How hard a label keeps its width: less than a slider's least, so the label gives.
    static let labelGives = NSLayoutConstraint.Priority(300)
    static let labelFont = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
    /// The sections open when the panel is made: the jerk's suspects.
    static let openGroups: Set<Tune.Group> = [.diagnostics, .audio, .particles]
    static let readoutsTitle = "Readouts"
    static let presetsTitle = "Presets"
    static let logTitle = "Director Log"
    /// The sections open the first time, by title, the panel's own besides the groups.
    static var openSections: [String] {
        [readoutsTitle, logTitle]
            + Tune.Group.allCases.filter(openGroups.contains).map(\.rawValue)
    }
    /// How long collapsing or opening the panel takes, unless Reduce Motion is on.
    static let collapseSeconds = 0.12

    private let model: TuningPanelModel
    /// The visualizer's view, while its window is open.
    private let source: () -> VisualizerView?
    /// Take Snapshot's action; nil where snapshots aren't kept, which hides the button.
    private let takeSnapshot: (() -> Void)?
    private let readout = NSTextField(wrappingLabelWithString: "")
    private let chart = FrameChartView()
    private let meters = AudioMeterView()
    private let strip = SongStripView()
    private let report = NSTextField(wrappingLabelWithString: "")
    private let pauseButton = NSButton()
    private let defaultsButton = HoldButton()
    private let presetMenu = NSPopUpButton()
    private let presetName = NSTextField()
    let search = NSSearchField()
    let changedOnly = NSButton(checkboxWithTitle: "Changed only", target: nil, action: nil)
    private let actions = NSPopUpButton(frame: .zero, pullsDown: true)
    private var actionHandlers: [() -> Void] = []
    private let collapseButton = NSButton(title: "", target: nil, action: nil)
    private let target = PanelTarget()
    private(set) var rows: [Tune: TuningRow] = [:]
    private var sections: [Fold] = []
    let logView = DirectorLogView()
    /// The panel's content, kept while it's collapsed and the window shows an empty view.
    private var content = NSView()
    /// How the panel was left: collapsed, its height before, the sections open.
    private(set) var layout: TuningPanelLayout
    /// Called once the panel has closed.
    var closed: () -> Void = {}
    /// Hears `layout` after it changes, to keep it.
    var layoutChanged: (TuningPanelLayout) -> Void = { _ in }

    init(
        model: TuningPanelModel, layout: TuningPanelLayout = TuningPanelLayout(),
        takeSnapshot: (() -> Void)? = nil, source: @escaping () -> VisualizerView?
    ) {
        self.model = model
        self.takeSnapshot = takeSnapshot
        self.source = source
        self.layout = layout
        let panel = TuningWindow(
            contentRect: NSRect(origin: .zero, size: Self.size),
            styleMask: [.titled, .closable, .resizable, .utilityWindow, .nonactivatingPanel],
            backing: .buffered, defer: false)
        panel.title = Self.title
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.isReleasedWhenClosed = false
        panel.minSize = Self.minSize
        super.init(window: panel)
        panel.delegate = self
        panel.toggleCollapsed = { [weak self] in self?.toggleCollapsed() }
        content = makeContent()
        panel.contentView = content
        addCollapseButton(to: panel)
        panel.keepsFrame(as: Self.title)
        showValues()
        if layout.collapsed { setCollapsed(true, animate: false) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("built in code, not from a nib") }

    // MARK: Building

    private func makeContent() -> NSView {
        search.placeholderString = "Find a value"
        search.controlSize = .small
        search.font = Self.labelFont
        search.sendsSearchStringImmediately = true
        search.setContentHuggingPriority(.init(1), for: .horizontal)
        target.on(search) { [weak self] in self?.applyFilter() }
        changedOnly.toolTip = "Show only the values that differ from their defaults"
        target.on(changedOnly) { [weak self] in self?.applyFilter() }
        makeActions()
        pauseButton.toolTip = "Pause or resume the flock (P in the visualizer)"
        target.on(pauseButton) { [weak self] in
            guard let self else { return }
            model.isPaused.toggle()
            model.changed()
        }
        defaultsButton.title = "Hold for Defaults"
        defaultsButton.bezelStyle = .rounded
        defaultsButton.toolTip = "Draws with the defaults while held (D in the visualizer)"
        defaultsButton.held = { [weak self] down in
            self?.model.showsDefaults = down
            self?.model.changed()
        }
        let step = button("Step") { [weak self] in self?.model.stepOnce() }
        step.toolTip = "Step a frame while paused (. in the visualizer)"
        let snapshot = takeSnapshot.map { take in
            let made = button("", take)
            made.image = NSImage(
                systemSymbolName: "camera", accessibilityDescription: "Take Snapshot")
            made.toolTip = "Take Snapshot (K)"
            return [made]
        }
        let finder = row([search, changedOnly, actions])
        let transport = row([pauseButton, step, defaultsButton] + (snapshot ?? []))
        report.textColor = .systemRed
        report.font = Self.labelFont
        let header = NSStackView(views: [finder, transport, report])
        header.orientation = .vertical
        header.alignment = .leading
        header.spacing = 6
        finder.widthAnchor.constraint(equalTo: header.widthAnchor).isActive = true
        report.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let list = NSStackView()
        list.orientation = .vertical
        list.alignment = .leading
        list.spacing = 4
        addFold(Self.readoutsTitle, body: makeReadouts(), to: list)
        addFold(Self.presetsTitle, body: makePresets(), to: list)
        addLog(to: list)
        for section in TuningPanelModel.sections {
            let body = NSStackView()
            body.orientation = .vertical
            body.alignment = .leading
            body.spacing = 2
            for tune in section.tunes {
                let made = TuningRow(tune: tune, model: model)
                rows[tune] = made
                body.addArrangedSubview(made)
                made.widthAnchor.constraint(equalTo: body.widthAnchor).isActive = true
            }
            addFold(section.group.rawValue, group: section.group, body: body, to: list)
        }
        showOpenSections()

        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        let clip = FlippedClipView()
        clip.drawsBackground = false
        scroll.contentView = clip
        list.translatesAutoresizingMaskIntoConstraints = false
        scroll.documentView = list

        let content = NSView()
        for view in [header, scroll] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(view)
        }
        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: content.topAnchor, constant: 8),
            header.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 10),
            header.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -10),
            scroll.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 6),
            scroll.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 10),
            scroll.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -2),
            scroll.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -6),
            list.topAnchor.constraint(equalTo: clip.topAnchor),
            list.leadingAnchor.constraint(equalTo: clip.leadingAnchor),
            list.widthAnchor.constraint(equalTo: clip.widthAnchor, constant: -10),
        ])
        return content
    }

    /// The Actions pull-down: the settings' text both ways, Reset All Values, and every
    /// section collapsed or open.
    private func makeActions() {
        var items: [(String, () -> Void)?] = [
            ("Copy Settings", { [weak self] in self?.copySettings() }),
            ("Paste Settings", { [weak self] in self?.pasteSettings() }),
            ("Reset All Values", { [weak self] in self?.model.resetAll() }),
            nil,
            ("Collapse All", { [weak self] in self?.openAll(false) }),
            ("Expand All", { [weak self] in self?.openAll(true) }),
            nil,
        ]
        items += TestScene.allCases.map { scene in
            (scene.title, { [weak self] in self?.model.load(scene) })
        }
        items += [nil, (NewLevers.title, { [weak self] in self?.model.raiseNewLevers() })]
        actions.addItem(withTitle: "Actions")
        for item in items {
            guard let (title, handler) = item else {
                actions.menu?.addItem(.separator())
                continue
            }
            actions.addItem(withTitle: title)
            actions.lastItem?.tag = actionHandlers.count
            actionHandlers.append(handler)
        }
        target.on(actions) { [weak self] in
            guard let self, let tag = actions.selectedItem?.tag else { return }
            actionHandlers[tag]()
        }
    }

    /// The readouts' text, the frame-time chart, the meters and the song strip.
    private func makeReadouts() -> NSStackView {
        readout.font = .monospacedDigitSystemFont(
            ofSize: NSFont.smallSystemFontSize, weight: .regular)
        // A long readout line wraps to the panel's width instead of widening it.
        readout.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let body = NSStackView(views: [readout, chart, meters, strip])
        body.orientation = .vertical
        body.alignment = .leading
        body.spacing = 6
        for (view, height) in [
            (chart as NSView, 64.0), (meters, 40.0), (strip, Double(SongStripView.height)),
        ] {
            view.translatesAutoresizingMaskIntoConstraints = false
            view.heightAnchor.constraint(equalToConstant: height).isActive = true
        }
        for view in [readout, chart, meters, strip] as [NSView] {
            view.widthAnchor.constraint(equalTo: body.widthAnchor).isActive = true
        }
        return body
    }

    /// The presets: load or delete the one picked, or save the values under a name.
    private func makePresets() -> NSStackView {
        presetName.placeholderString = "Preset name"
        presetName.setContentHuggingPriority(.init(1), for: .horizontal)
        presetMenu.setContentHuggingPriority(.init(1), for: .horizontal)
        presetMenu.setContentCompressionResistancePriority(Self.labelGives, for: .horizontal)
        let pick = row([
            presetMenu,
            button("Load Preset") { [weak self] in
                guard let self, let name = presetMenu.titleOfSelectedItem else { return }
                model.loadPreset(named: name)
            },
            button("Delete Preset") { [weak self] in
                guard let self, let name = presetMenu.titleOfSelectedItem else { return }
                model.deletePreset(named: name)
            },
        ])
        let save = row([
            presetName,
            button("Save Preset") { [weak self] in
                guard let self else { return }
                model.savePreset(named: presetName.stringValue)
                presetName.stringValue = ""
            },
        ])
        let body = NSStackView(views: [pick, save])
        body.orientation = .vertical
        body.alignment = .leading
        body.spacing = 4
        for view in [pick, save] {
            view.widthAnchor.constraint(equalTo: body.widthAnchor).isActive = true
        }
        return body
    }

    /// The Director Log section: what the director did, newest last, following the end unless
    /// the owner scrolled up, and Copy Log.
    private func addLog(to list: NSStackView) {
        logView.translatesAutoresizingMaskIntoConstraints = false
        logView.heightAnchor.constraint(equalToConstant: Self.logHeight).isActive = true
        logView.setContentCompressionResistancePriority(.required, for: .vertical)
        let copy = button("Copy Log") { [weak self] in
            guard let self else { return }
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            pasteboard.setString(logView.textView.string, forType: .string)
        }
        addFold(Self.logTitle, body: logView, to: list, accessory: copy)
        list.setVisibilityPriority(.mustHold, for: logView)
    }

    /// A section of the list: a disclosure and its title, then `body`, open as `layout` says.
    private func addFold(
        _ title: String, group: Tune.Group? = nil, body: NSView, to list: NSStackView,
        accessory: NSView? = nil
    ) {
        let disclosure = NSButton(title: "", target: nil, action: nil)
        disclosure.setButtonType(.pushOnPushOff)
        disclosure.bezelStyle = .disclosure
        disclosure.controlSize = .small
        let label = NSTextField(labelWithString: title)
        label.font = .boldSystemFont(ofSize: NSFont.smallSystemFontSize)
        let heading = NSStackView(views: [disclosure, label] + (accessory.map { [$0] } ?? []))
        heading.spacing = 4
        let fold = Fold(
            title: title, group: group, disclosure: disclosure, label: label, heading: heading,
            body: body)
        target.on(disclosure) { [weak self] in
            self?.disclosed(fold, open: disclosure.state == .on)
        }
        list.addArrangedSubview(heading)
        list.addArrangedSubview(body)
        body.widthAnchor.constraint(equalTo: list.widthAnchor).isActive = true
        sections.append(fold)
    }

    private func button(_ title: String, _ action: @escaping () -> Void) -> NSButton {
        let made = NSButton(title: title, target: nil, action: nil)
        made.bezelStyle = .rounded
        made.controlSize = .small
        made.font = Self.labelFont
        target.on(made, action)
        return made
    }

    private func row(_ views: [NSView]) -> NSStackView {
        let made = NSStackView(views: views)
        made.spacing = 6
        for case let control as NSControl in views {
            control.controlSize = .small
            control.font = Self.labelFont
        }
        return made
    }

    // MARK: Sections

    /// The sections open, by title, as `layout` keeps them.
    var openTitles: [String] { layout.openSections ?? Self.openSections }

    /// Whether the search or Changed Only narrows the rows now.
    var isFiltering: Bool {
        !search.stringValue.trimmingCharacters(in: .whitespaces).isEmpty
            || changedOnly.state == .on
    }

    private func disclosed(_ fold: Fold, open: Bool) {
        fold.body.isHidden = !open
        // While filtering, a section opened or closed by hand is forgotten once it ends.
        guard !isFiltering else { return }
        var titles = Set(openTitles)
        if open { titles.insert(fold.title) } else { titles.remove(fold.title) }
        keep(openSections: sections.map(\.title).filter(titles.contains))
    }

    /// Collapse All and Expand All.
    func openAll(_ open: Bool) {
        if isFiltering {
            for fold in sections where !fold.heading.isHidden { show(fold, open: open) }
            return
        }
        keep(openSections: open ? sections.map(\.title) : [])
        showOpenSections()
    }

    private func keep(openSections: [String]) {
        layout.openSections = openSections
        layoutChanged(layout)
    }

    /// Each section open or closed as `layout` says, every heading and row shown.
    private func showOpenSections() {
        let open = Set(openTitles)
        for fold in sections {
            fold.heading.isHidden = false
            show(fold, open: open.contains(fold.title))
        }
        for row in rows.values { row.isHidden = false }
    }

    private func show(_ fold: Fold, open: Bool) {
        fold.body.isHidden = !open
        fold.disclosure.state = open ? .on : .off
    }

    /// Shows only the rows the search and Changed Only pick, each section with one open and
    /// the rest hidden, the readouts, presets and log too; with neither, the sections open
    /// as they were.
    func applyFilter() {
        guard isFiltering else { return showOpenSections() }
        let shown = model.shown(
            matching: search.stringValue, changedOnly: changedOnly.state == .on)
        let tunes = Set(shown.flatMap(\.tunes))
        let groups = Set(shown.map(\.group))
        for (tune, row) in rows { row.isHidden = !tunes.contains(tune) }
        for fold in sections {
            let has = fold.group.map(groups.contains) ?? false
            fold.heading.isHidden = !has
            show(fold, open: has)
        }
    }

    // MARK: Collapsing

    var isCollapsed: Bool { layout.collapsed }

    /// The chevron at the right of the title bar, which collapses and opens the panel.
    private func addCollapseButton(to panel: NSPanel) {
        collapseButton.isBordered = false
        collapseButton.imageScaling = .scaleProportionallyDown
        collapseButton.frame = NSRect(x: 0, y: 0, width: 22, height: 16)
        target.on(collapseButton) { [weak self] in self?.toggleCollapsed() }
        let accessory = NSTitlebarAccessoryViewController()
        accessory.view = collapseButton
        accessory.layoutAttribute = .right
        panel.addTitlebarAccessoryViewController(accessory)
        showCollapseButton()
    }

    private func showCollapseButton() {
        let collapsed = layout.collapsed
        collapseButton.image = NSImage(
            systemSymbolName: collapsed ? "chevron.down" : "chevron.up",
            accessibilityDescription: collapsed ? "Open the panel" : "Collapse the panel")
        collapseButton.toolTip =
            collapsed
            ? "Open the panel (⌘M or double-click the title bar)"
            : "Collapse the panel to its title bar (⌘M or double-click the title bar)"
    }

    func toggleCollapsed() {
        setCollapsed(
            !layout.collapsed, animate: !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    }

    /// Collapses the panel to its title bar, keeping its top left and the height it had, or
    /// opens it to that height again, no taller than the screen has room for under its top.
    func setCollapsed(_ collapsed: Bool, animate: Bool) {
        guard let window else { return }
        let titleHeight = window.frame.height - window.contentLayoutRect.height
        if collapsed {
            if !layout.collapsed { layout.expandedHeight = Double(window.frame.height) }
            window.contentView = NSView()
            window.minSize = NSSize(width: Self.minSize.width, height: titleHeight)
            window.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: titleHeight)
            window.setFrame(
                Self.collapsedFrame(window.frame, titleHeight: titleHeight), display: true,
                animate: animate)
        } else {
            let height = layout.expandedHeight.map { CGFloat($0) } ?? Self.size.height
            window.maxSize = NSSize(
                width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
            window.minSize = Self.minSize
            window.setFrame(
                Self.expandedFrame(
                    window.frame, height: height, room: window.screen?.visibleFrame),
                display: true, animate: animate)
            window.contentView = content
            layout.expandedHeight = nil
        }
        layout.collapsed = collapsed
        showTitle()
        showCollapseButton()
        layoutChanged(layout)
    }

    /// `frame` collapsed to its title bar, its top left where it was.
    static func collapsedFrame(_ frame: NSRect, titleHeight: CGFloat) -> NSRect {
        NSRect(x: frame.minX, y: frame.maxY - titleHeight, width: frame.width, height: titleHeight)
    }

    /// `frame` opened to `height`, its top left where it was, no taller than `room` has under
    /// its top.
    static func expandedFrame(_ frame: NSRect, height: CGFloat, room: NSRect?) -> NSRect {
        let fits = room.map { min(height, frame.maxY - $0.minY) } ?? height
        let shown = max(fits, minSize.height)
        return NSRect(x: frame.minX, y: frame.maxY - shown, width: frame.width, height: shown)
    }

    /// The title: while collapsed, how many values are changed, so the bar still says
    /// something.
    private func showTitle() {
        let changed = Tune.allCases.filter(model.isChanged).count
        window?.title =
            layout.collapsed && changed > 0 ? "\(Self.title) · \(changed) changed" : Self.title
    }

    // MARK: Showing

    /// Shows the model's values, presets, pause and report; after each change.
    func showValues() {
        for (tune, row) in rows { row.show(model.row(tune)) }
        for fold in sections {
            guard let group = fold.group,
                let section = TuningPanelModel.sections.first(where: { $0.group == group })
            else { continue }
            let changed = model.changedCount(in: section)
            fold.label.stringValue =
                "\(fold.title) · \(section.tunes.count)"
                + (changed > 0 ? " · \(changed) changed" : "")
        }
        if isFiltering && changedOnly.state == .on { applyFilter() }
        pauseButton.title = model.isPaused ? "Resume" : "Pause"
        defaultsButton.state = model.showsDefaults ? .on : .off
        let selected = presetMenu.titleOfSelectedItem
        presetMenu.removeAllItems()
        presetMenu.addItems(withTitles: model.presetNames)
        presetMenu.isEnabled = !model.presetNames.isEmpty
        if let selected, model.presetNames.contains(selected) {
            presetMenu.selectItem(withTitle: selected)
        }
        report.stringValue = model.report.joined(separator: "\n")
        report.isHidden = model.report.isEmpty
        showTitle()
    }

    /// After each frame the visualizer draws: the readouts, at the model's throttle.
    func frameDrawn(_ now: Double) {
        guard window?.isVisible == true, !layout.collapsed else { return }
        let due = model.refreshDue(now: now)
        showReadouts(text: due.text, chart: due.chart)
    }

    func showReadouts(text: Bool, chart showsChart: Bool) {
        guard let view = source() else { return }
        if text {
            readout.stringValue = view.readouts().lines.joined(separator: "\n")
            logView.show(view.directorLog)
            let direction = view.direction
            for (tune, row) in rows { row.showLive(TuningPanelModel.live(tune, in: direction)) }
        }
        if showsChart {
            chart.show(view.frames, nominal: view.nominalSeconds)
            meters.show(view.features)
            strip.show(
                plan: view.plan, layers: view.songMap, seconds: view.planSeconds,
                leadBeats: model.effective.float(.planLead), look: view.look)
        }
    }

    private func copySettings() {
        guard let view = source() else {
            model.reportProblem("Open the visualizer to copy its settings with its readouts.")
            return
        }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(model.copyText(view.readouts()), forType: .string)
    }

    private func pasteSettings() {
        guard let text = NSPasteboard.general.string(forType: .string) else {
            model.reportProblem("The pasteboard holds no text to paste.")
            return
        }
        model.paste(text)
    }

    func windowWillClose(_ notification: Notification) {
        model.showsDefaults = false
        model.save()
        closed()
    }
}

/// One section of the panel's list: its heading and the body it shows or hides.
@MainActor
private struct Fold {
    var title: String
    /// The parameters' group, for a section of rows.
    var group: Tune.Group?
    var disclosure: NSButton
    var label: NSTextField
    var heading: NSStackView
    var body: NSView
}

/// The tuning panel's window: a double click on its title bar, or Command-M, collapses it to
/// the title bar or opens it again, quickly.
@MainActor
private final class TuningWindow: NSPanel {
    var toggleCollapsed: () -> Void = {}

    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown, event.clickCount == 2,
            event.locationInWindow.y >= contentLayoutRect.maxY
        {
            toggleCollapsed()
            return
        }
        super.sendEvent(event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
            event.charactersIgnoringModifiers?.lowercased() == "m"
        {
            toggleCollapsed()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    override func animationResizeTime(_ newFrame: NSRect) -> TimeInterval {
        TuningPanel.collapseSeconds
    }
}
