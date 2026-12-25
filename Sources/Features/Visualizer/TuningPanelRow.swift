import AppKit
import Choreography

/// One parameter's row: its label, marked when changed; a slider and an exact field, a pop-up
/// or a checkbox; for a value the director moves, a marker on the slider and the live value
/// beside the field; a reset button and an info button that explains it. The label truncates
/// in the middle with its whole name and help as its tooltip; a double click on it, or Reset
/// in the row's menu, puts the default back.
@MainActor
final class TuningRow: NSStackView {
    let tune: Tune
    private let model: TuningPanelModel
    private let label = RowLabel(labelWithString: "")
    private var slider: LiveSlider?
    private var field: NSTextField?
    private let live = NSTextField(labelWithString: "")
    private let helpButton = NSButton(title: "", target: nil, action: nil)
    private var popUp: NSPopUpButton?
    private var checkbox: NSButton?
    private let reset = NSButton(title: "↺", target: nil, action: nil)
    private let target = PanelTarget()

    init(tune: Tune, model: TuningPanelModel) {
        self.tune = tune
        self.model = model
        super.init(frame: .zero)
        spacing = 5
        let small = TuningPanel.labelFont
        label.font = small
        label.lineBreakMode = .byTruncatingMiddle
        label.translatesAutoresizingMaskIntoConstraints = false
        label.widthAnchor.constraint(lessThanOrEqualToConstant: TuningPanel.labelWidth)
            .isActive = true
        label.setContentHuggingPriority(.defaultLow, for: .horizontal)
        label.setContentCompressionResistancePriority(
            TuningPanel.labelGives, for: .horizontal)
        label.doubleClicked = { [model] in model.reset(tune) }
        let controls: [NSView]
        switch tune.kind {
        case .number(let range, _, _):
            let slider = LiveSlider(
                value: Self.place(tune.defaultValue, of: tune),
                minValue: Self.place(range.lowerBound, of: tune),
                maxValue: Self.place(range.upperBound, of: tune),
                target: nil, action: nil)
            slider.controlSize = .small
            slider.isContinuous = true
            slider.translatesAutoresizingMaskIntoConstraints = false
            slider.widthAnchor.constraint(greaterThanOrEqualToConstant: 48).isActive = true
            slider.setContentHuggingPriority(.init(1), for: .horizontal)
            target.on(slider) { [model, weak slider] in
                guard let slider else { return }
                let place = slider.doubleValue
                model.set(tune, tune.isLogarithmic ? exp2(place) : place)
            }
            let field = NSTextField()
            field.font = .monospacedDigitSystemFont(
                ofSize: NSFont.smallSystemFontSize, weight: .regular)
            field.controlSize = .small
            field.alignment = .right
            field.translatesAutoresizingMaskIntoConstraints = false
            field.widthAnchor.constraint(equalToConstant: 52).isActive = true
            target.on(field) { [model, weak field] in
                guard let field else { return }
                model.set(tune, text: field.stringValue)
            }
            self.slider = slider
            self.field = field
            live.font = .monospacedDigitSystemFont(
                ofSize: NSFont.smallSystemFontSize, weight: .regular)
            live.textColor = .systemOrange
            live.alignment = .right
            live.lineBreakMode = .byClipping
            live.translatesAutoresizingMaskIntoConstraints = false
            live.widthAnchor.constraint(equalToConstant: 34).isActive = true
            live.toolTip = "The value the director gives it now, also the slider's marker"
            controls = [slider, field, live]
        case .choice(let options, _):
            let menu = NSPopUpButton()
            menu.controlSize = .small
            menu.font = small
            menu.addItems(withTitles: options.map(\.label))
            // A narrow panel cuts the pop-up's title before the row's label.
            menu.setContentCompressionResistancePriority(
                TuningPanel.labelGives - 10, for: .horizontal)
            target.on(menu) { [model, weak menu] in
                guard let menu else { return }
                model.set(tune, Double(menu.indexOfSelectedItem))
            }
            self.popUp = menu
            controls = [menu, Self.spacer()]
        case .toggle:
            let checkbox = NSButton(checkboxWithTitle: "", target: nil, action: nil)
            checkbox.controlSize = .small
            target.on(checkbox) { [model, weak checkbox] in
                guard let checkbox else { return }
                model.set(tune, checkbox.state == .on ? 1 : 0)
            }
            self.checkbox = checkbox
            controls = [checkbox, Self.spacer()]
        }
        reset.bezelStyle = .inline
        reset.isBordered = false
        reset.controlSize = .small
        reset.font = small
        reset.toolTip = resetTitle
        target.on(reset) { [model] in model.reset(tune) }
        helpButton.image = NSImage(
            systemSymbolName: "info.circle", accessibilityDescription: "What it does")
        helpButton.isBordered = false
        helpButton.imageScaling = .scaleProportionallyDown
        helpButton.controlSize = .small
        helpButton.toolTip = tune.help
        target.on(helpButton) { [weak self] in self?.showHelp() }
        for view in [reset, helpButton] {
            view.translatesAutoresizingMaskIntoConstraints = false
            view.widthAnchor.constraint(equalToConstant: 16).isActive = true
        }
        setViews([label] + controls + [reset, helpButton], in: .leading)
        // The labels make one column, a share of the row at most, so the controls line up.
        let column = label.widthAnchor.constraint(
            equalTo: widthAnchor, multiplier: TuningPanel.labelShare)
        // Under the window's size, so the column never widens the panel.
        column.priority = .init(490)
        column.isActive = true
        label.toolTip = tune.label + "\n\n" + tune.help
    }

    /// Where `value` sits on `tune`'s slider.
    private static func place(_ value: Double, of tune: Tune) -> Double {
        tune.isLogarithmic ? log2(value) : value
    }

    private var resetTitle: String { "Reset to \(TuningValues.text(tune.defaultValue, of: tune))" }

    /// A view that takes the room a pop-up or a checkbox leaves, so the buttons stay at the end.
    private static func spacer() -> NSView {
        let made = NSView()
        made.setContentHuggingPriority(.init(1), for: .horizontal)
        return made
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = NSMenu()
        let resetItem = menu.addItem(
            withTitle: resetTitle, action: #selector(resetFromMenu), keyEquivalent: "")
        resetItem.target = self
        resetItem.isEnabled = model.isChanged(tune)
        menu.autoenablesItems = false
        let help = menu.addItem(
            withTitle: "What It Does", action: #selector(showHelp), keyEquivalent: "")
        help.target = self
        return menu
    }

    @objc private func resetFromMenu() { model.reset(tune) }

    @objc private func showHelp() {
        let text = NSTextField(wrappingLabelWithString: tune.help)
        text.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        text.preferredMaxLayoutWidth = 260
        let content = NSViewController()
        let box = NSView()
        text.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(text)
        NSLayoutConstraint.activate([
            text.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 10),
            text.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -10),
            text.topAnchor.constraint(equalTo: box.topAnchor, constant: 8),
            text.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -8),
            text.widthAnchor.constraint(equalToConstant: 260),
        ])
        content.view = box
        let popover = NSPopover()
        popover.behavior = .transient
        popover.contentViewController = content
        popover.show(relativeTo: helpButton.bounds, of: helpButton, preferredEdge: .maxX)
    }

    /// The director's value for this row now, or nil to hide the marker and the text.
    func showLive(_ value: TuningPanelModel.Live?) {
        slider?.live = value.map { Self.place($0.value, of: tune) }
        live.stringValue = value?.text ?? ""
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("built in code, not from a nib") }

    func show(_ row: TuningPanelModel.Row) {
        label.stringValue = (row.isChanged ? "• " : "") + row.label
        label.textColor = row.isChanged ? .controlAccentColor : .labelColor
        reset.isEnabled = row.isChanged
        slider?.doubleValue = Self.place(row.value, of: tune)
        // A field being typed in keeps what's typed.
        if let field, field.currentEditor() == nil { field.stringValue = row.text }
        popUp?.selectItem(at: Int(row.value))
        checkbox?.state = row.value != 0 ? .on : .off
    }
}

/// A row's label, which reports a double click.
@MainActor
private final class RowLabel: NSTextField {
    var doubleClicked: () -> Void = {}

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 { doubleClicked() } else { super.mouseDown(with: event) }
    }
}

/// A slider with a marker where the director has the value now, beside the knob's base.
@MainActor
private final class LiveSlider: NSSlider {
    var live: Double? {
        didSet { if live != oldValue { needsDisplay = true } }
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard let live, maxValue > minValue else { return }
        let share = min(max((live - minValue) / (maxValue - minValue), 0), 1)
        let inset = knobThickness / 2
        let x = inset + CGFloat(share) * (bounds.width - 2 * inset)
        NSColor.systemOrange.setFill()
        NSBezierPath(rect: NSRect(x: x - 1, y: bounds.minY, width: 2, height: bounds.height))
            .fill()
    }
}

/// Runs each control's handler, for views built without a controller of their own.
@MainActor
final class PanelTarget: NSObject {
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
final class HoldButton: NSButton {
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
final class FlippedClipView: NSClipView {
    override var isFlipped: Bool { true }
}
