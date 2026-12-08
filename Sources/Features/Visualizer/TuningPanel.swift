import AppKit
import WindowPlacement

/// Visualizer Tuning (ADR 0245): a floating panel that doesn't take the app's focus, so the
/// visualizer keeps drawing and the panel can sit on another screen. Its rows are built from
/// the registry; its top shows the frames' readouts, a frame-time chart and the audio meters.
/// The logic is `TuningPanelModel`'s; this only shows it and passes on what's clicked.
@MainActor
final class TuningPanel: NSWindowController, NSWindowDelegate {
    static let title = "Tuning"
    static let size = NSSize(width: 440, height: 780)
    /// The sections open when the panel is made: the jerk's suspects.
    static let openGroups: Set<Tune.Group> = [.diagnostics, .audio, .particles]

    private let model: TuningPanelModel
    /// The visualizer's view, while its window is open.
    private let source: () -> VisualizerView?
    private let readout = NSTextField(labelWithString: "")
    private let chart = FrameChartView()
    private let meters = AudioMeterView()
    private let report = NSTextField(wrappingLabelWithString: "")
    private let pauseButton = NSButton()
    private let defaultsButton = HoldButton()
    private let presetMenu = NSPopUpButton()
    private let presetName = NSTextField()
    private let target = PanelTarget()
    private var rows: [Tune: TuningRow] = [:]
    /// Called once the panel has closed.
    var closed: () -> Void = {}

    init(model: TuningPanelModel, source: @escaping () -> VisualizerView?) {
        self.model = model
        self.source = source
        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: Self.size),
            styleMask: [.titled, .closable, .resizable, .utilityWindow, .nonactivatingPanel],
            backing: .buffered, defer: false)
        panel.title = Self.title
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.isReleasedWhenClosed = false
        panel.minSize = NSSize(width: 380, height: 360)
        super.init(window: panel)
        panel.delegate = self
        panel.contentView = makeContent()
        panel.keepsFrame(as: Self.title)
        showValues()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("built in code, not from a nib") }

    // MARK: Building

    private func makeContent() -> NSView {
        readout.font = .monospacedDigitSystemFont(
            ofSize: NSFont.smallSystemFontSize, weight: .regular)
        readout.maximumNumberOfLines = 0
        report.textColor = .systemRed
        report.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        for (view, height) in [(chart as NSView, 64.0), (meters, 40.0)] {
            view.translatesAutoresizingMaskIntoConstraints = false
            view.heightAnchor.constraint(equalToConstant: height).isActive = true
        }
        pauseButton.bezelStyle = .rounded
        target.on(pauseButton) { [weak self] in
            guard let self else { return }
            model.isPaused.toggle()
            model.changed()
        }
        defaultsButton.title = "Hold for Defaults"
        defaultsButton.bezelStyle = .rounded
        defaultsButton.held = { [weak self] down in
            self?.model.showsDefaults = down
            self?.model.changed()
        }
        let transport = row([
            pauseButton, button("Step a Frame") { [weak self] in self?.model.stepOnce() },
            defaultsButton,
        ])
        let settings = row([
            button("Copy Settings") { [weak self] in self?.copySettings() },
            button("Paste Settings") { [weak self] in self?.pasteSettings() },
            button("Reset All Values") { [weak self] in self?.model.resetAll() },
        ])
        presetName.placeholderString = "Preset name"
        presetName.translatesAutoresizingMaskIntoConstraints = false
        presetName.widthAnchor.constraint(equalToConstant: 130).isActive = true
        let presets = row([
            presetMenu,
            button("Load Preset") { [weak self] in
                guard let self, let name = presetMenu.titleOfSelectedItem else { return }
                model.loadPreset(named: name)
            },
            button("Delete Preset") { [weak self] in
                guard let self, let name = presetMenu.titleOfSelectedItem else { return }
                model.deletePreset(named: name)
            },
            presetName,
            button("Save Preset") { [weak self] in
                guard let self else { return }
                model.savePreset(named: presetName.stringValue)
                presetName.stringValue = ""
            },
        ])
        let header = NSStackView(views: [
            readout, chart, meters, transport, settings, presets, report,
        ])
        header.orientation = .vertical
        header.alignment = .leading
        header.spacing = 6
        for view in [chart, meters] {
            view.widthAnchor.constraint(equalTo: header.widthAnchor).isActive = true
        }

        let sections = NSStackView()
        sections.orientation = .vertical
        sections.alignment = .leading
        sections.spacing = 4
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
            body.isHidden = !Self.openGroups.contains(section.group)
            let disclosure = NSButton(title: "", target: nil, action: nil)
            disclosure.setButtonType(.pushOnPushOff)
            disclosure.bezelStyle = .disclosure
            disclosure.state = body.isHidden ? .off : .on
            target.on(disclosure) { [weak body, weak disclosure] in
                body?.isHidden = disclosure?.state != .on
            }
            let title = NSTextField(labelWithString: section.group.rawValue)
            title.font = .boldSystemFont(ofSize: NSFont.systemFontSize)
            sections.addArrangedSubview(NSStackView(views: [disclosure, title]))
            sections.addArrangedSubview(body)
            body.widthAnchor.constraint(equalTo: sections.widthAnchor).isActive = true
        }

        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        let clip = FlippedClipView()
        clip.drawsBackground = false
        scroll.contentView = clip
        sections.translatesAutoresizingMaskIntoConstraints = false
        scroll.documentView = sections

        let content = NSView()
        for view in [header, scroll] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(view)
        }
        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: content.topAnchor, constant: 10),
            header.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 12),
            header.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -12),
            scroll.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 8),
            scroll.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 12),
            scroll.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -4),
            scroll.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -8),
            sections.topAnchor.constraint(equalTo: clip.topAnchor),
            sections.leadingAnchor.constraint(equalTo: clip.leadingAnchor),
            sections.widthAnchor.constraint(equalTo: clip.widthAnchor, constant: -12),
        ])
        return content
    }

    private func button(_ title: String, _ action: @escaping () -> Void) -> NSButton {
        let made = NSButton(title: title, target: nil, action: nil)
        made.bezelStyle = .rounded
        made.controlSize = .small
        made.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        target.on(made, action)
        return made
    }

    private func row(_ views: [NSView]) -> NSStackView {
        let made = NSStackView(views: views)
        made.spacing = 6
        for case let control as NSControl in views {
            control.controlSize = .small
            control.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        }
        return made
    }

    // MARK: Showing

    /// Shows the model's values, presets, pause and report; after each change.
    func showValues() {
        for (tune, row) in rows { row.show(model.row(tune)) }
        pauseButton.title = model.isPaused ? "Resume Flock" : "Pause Flock"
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
    }

    /// After each frame the visualizer draws: the readouts, at the model's throttle.
    func frameDrawn(_ now: Double) {
        guard window?.isVisible == true else { return }
        let due = model.refreshDue(now: now)
        showReadouts(text: due.text, chart: due.chart)
    }

    func showReadouts(text: Bool, chart showsChart: Bool) {
        guard let view = source() else { return }
        if text { readout.stringValue = view.readouts().lines.joined(separator: "\n") }
        if showsChart {
            chart.show(
                view.model.frames, nominal: 1 / Double(max(view.preferredFramesPerSecond, 1)))
            meters.show(view.features)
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

/// One parameter's row: its label, marked when changed; a slider and an exact field, a pop-up
/// or a checkbox; and a reset button.
@MainActor
private final class TuningRow: NSStackView {
    private let tune: Tune
    private let model: TuningPanelModel
    private let label = NSTextField(labelWithString: "")
    private var slider: NSSlider?
    private var field: NSTextField?
    private var popUp: NSPopUpButton?
    private var checkbox: NSButton?
    private let reset = NSButton(title: "↺", target: nil, action: nil)
    private let target = PanelTarget()

    init(tune: Tune, model: TuningPanelModel) {
        self.tune = tune
        self.model = model
        super.init(frame: .zero)
        spacing = 6
        let small = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        label.font = small
        label.lineBreakMode = .byTruncatingTail
        label.translatesAutoresizingMaskIntoConstraints = false
        label.widthAnchor.constraint(equalToConstant: 170).isActive = true
        switch tune.kind {
        case .number(let range, _, _):
            let slider = NSSlider(
                value: tune.defaultValue, minValue: range.lowerBound, maxValue: range.upperBound,
                target: nil, action: nil)
            slider.controlSize = .small
            slider.isContinuous = true
            target.on(slider) { [model, weak slider] in
                guard let slider else { return }
                model.set(tune, slider.doubleValue)
            }
            let field = NSTextField()
            field.font = .monospacedDigitSystemFont(
                ofSize: NSFont.smallSystemFontSize, weight: .regular)
            field.controlSize = .small
            field.alignment = .right
            field.translatesAutoresizingMaskIntoConstraints = false
            field.widthAnchor.constraint(equalToConstant: 62).isActive = true
            target.on(field) { [model, weak field] in
                guard let field else { return }
                model.set(tune, text: field.stringValue)
            }
            self.slider = slider
            self.field = field
            setViews([label, slider, field], in: .leading)
        case .choice(let options, _):
            let menu = NSPopUpButton()
            menu.controlSize = .small
            menu.font = small
            menu.addItems(withTitles: options.map(\.label))
            target.on(menu) { [model, weak menu] in
                guard let menu else { return }
                model.set(tune, Double(menu.indexOfSelectedItem))
            }
            self.popUp = menu
            setViews([label, menu], in: .leading)
        case .toggle:
            let checkbox = NSButton(checkboxWithTitle: "", target: nil, action: nil)
            checkbox.controlSize = .small
            target.on(checkbox) { [model, weak checkbox] in
                guard let checkbox else { return }
                model.set(tune, checkbox.state == .on ? 1 : 0)
            }
            self.checkbox = checkbox
            setViews([label, checkbox], in: .leading)
        }
        reset.bezelStyle = .inline
        reset.controlSize = .small
        reset.toolTip = "Reset to \(TuningValues.text(tune.defaultValue, of: tune))"
        target.on(reset) { [model] in model.reset(tune) }
        addView(reset, in: .trailing)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("built in code, not from a nib") }

    func show(_ row: TuningPanelModel.Row) {
        label.stringValue = (row.isChanged ? "• " : "") + row.label
        label.textColor = row.isChanged ? .controlAccentColor : .labelColor
        reset.isEnabled = row.isChanged
        slider?.doubleValue = row.value
        // A field being typed in keeps what's typed.
        if let field, field.currentEditor() == nil { field.stringValue = row.text }
        popUp?.selectItem(at: Int(row.value))
        checkbox?.state = row.value != 0 ? .on : .off
    }
}

/// Runs each control's handler, for views built without a controller of their own.
@MainActor
private final class PanelTarget: NSObject {
    private var handlers: [ObjectIdentifier: () -> Void] = [:]

    func on(_ control: NSControl, _ handler: @escaping () -> Void) {
        handlers[ObjectIdentifier(control)] = handler
        control.target = self
        control.action = #selector(act(_:))
    }

    @objc func act(_ sender: NSControl) { handlers[ObjectIdentifier(sender)]?() }
}

/// A button that reports being held down and let go, for comparing against the defaults.
@MainActor
private final class HoldButton: NSButton {
    var held: (Bool) -> Void = { _ in }

    override func mouseDown(with event: NSEvent) {
        highlight(true)
        held(true)
    }

    override func mouseUp(with event: NSEvent) {
        highlight(false)
        held(false)
    }
}

/// Keeps the sections at the top of the scroll view.
private final class FlippedClipView: NSClipView {
    override var isFlipped: Bool { true }
}
