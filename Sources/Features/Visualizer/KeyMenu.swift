import AppKit
import Choreography

/// The rows of the visualizer's menu: every key the view takes, in the sections it lists them in.
struct KeyMenuRow: Equatable {
    enum Section: String, CaseIterable {
        case show = "On Screen"
        case picture = "Picture"
        case effects = "Effects"
        case audition = "Audition Looks"
        case record = "Record"
    }

    /// The key a click presses; nil for a row that stands for several.
    var key: VisualizerView.Key?
    var section: Section
    /// What the key cap shows.
    var cap: String
    var title: String

    /// `development`: with the rows that only do something in a development build.
    static func rows(_ section: Section, development: Bool) -> [KeyMenuRow] {
        if !development, section == .audition || section == .record { return [] }
        return VisualizerView.Key.allCases.compactMap(row).filter { $0.section == section }
    }

    /// The row that lists `key`; nil for 2 to 9, which 1's row stands for.
    static func row(_ key: VisualizerView.Key) -> KeyMenuRow? {
        func row(_ section: Section, _ title: String, cap: String? = nil) -> KeyMenuRow {
            KeyMenuRow(
                key: key, section: section, cap: cap ?? key.rawValue.uppercased(), title: title)
        }
        switch key {
        case .menu: return row(.show, "This menu")
        case .song: return row(.show, "Song info")
        case .stats: return row(.show, "Frame stats")
        case .panel: return row(.show, "Tuning panel")
        case .look: return row(.picture, "Next look")
        case .pause: return row(.picture, "Freeze the picture")
        case .step: return row(.picture, "One frame on, while frozen")
        case .defaults: return row(.picture, "Default tuning, while held")
        case .shock: return row(.effects, "Shock")
        case .burst: return row(.effects, "Burst")
        case .comet: return row(.effects, "Comet")
        case .detonation: return row(.effects, "Chain of detonations")
        case .slam: return row(.effects, Tune.slam.label)
        case .collision: return row(.effects, Tune.collision.label)
        case .snap: return row(.effects, "Snap")
        case .flyby: return row(.effects, "Flyby")
        case .audition: return row(.audition, "Hold this look, or let go")
        case .roll: return row(.audition, "Small change")
        case .rollMajor: return row(.audition, "Big change")
        case .back: return row(.audition, "Step back", cap: "←")
        case .forward: return row(.audition, "Step forward", cap: "→")
        case .keep: return row(.audition, "Keep this look")
        case .reject: return row(.audition, "Reject this look")
        case .recall1:
            var recall = row(.audition, "Recall a kept look", cap: "1–9")
            recall.key = nil
            return recall
        case .recall2, .recall3, .recall4, .recall5, .recall6, .recall7, .recall8, .recall9:
            return nil
        case .middleKind: return row(.audition, "Blend or mingle two looks")
        case .breed: return row(.audition, "Breed two looks")
        case .snapshot: return row(.record, "Snapshot with a note")
        case .mark: return row(.record, "Mark this moment")
        case .unmark: return row(.record, "Take back the last mark")
        }
    }
}

/// The visualizer's menu, over the picture: each key with what it does, which a click does too.
/// It never takes the keys from the flock's view, so they all work while it is up. In a window
/// too small for its columns it is one column that scrolls.
@MainActor
final class KeyMenu: NSView {
    private static let margin: CGFloat = 16
    private static let padding: CGFloat = 20
    private static let columnWidth: CGFloat = 230
    private static let columnSpacing: CGFloat = 24
    /// The sections in each column of a wide window.
    private static let columns: [[KeyMenuRow.Section]] = [
        [.show, .picture], [.effects, .record], [.audition],
    ]

    private let press: (VisualizerView.Key) -> Void
    private let scroller = NSScrollView()
    private let stack = NSStackView()
    private(set) var buttons: [KeyMenuButton] = []

    init(development: Bool, press: @escaping (VisualizerView.Key) -> Void) {
        self.press = press
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.withAlphaComponent(0.72).cgColor
        layer?.borderColor = NSColor.white.withAlphaComponent(0.14).cgColor
        layer?.borderWidth = 1
        layer?.cornerRadius = 14
        layer?.masksToBounds = true
        stack.alignment = .top
        stack.spacing = Self.columnSpacing
        for sections in Self.columns {
            let shown = sections.map { ($0, KeyMenuRow.rows($0, development: development)) }
                .filter { !$0.1.isEmpty }
            if !shown.isEmpty { stack.addArrangedSubview(column(shown)) }
        }
        let document = FlippedView()
        document.addSubview(stack)
        scroller.documentView = document
        scroller.drawsBackground = false
        scroller.scrollerStyle = .overlay
        scroller.autohidesScrollers = true
        addSubview(scroller)
        setAccessibilityRole(.group)
        setAccessibilityLabel("Visualizer keys")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("built in code, not from a nib") }

    private func column(_ sections: [(KeyMenuRow.Section, [KeyMenuRow])]) -> NSView {
        let column = NSStackView()
        column.orientation = .vertical
        column.alignment = .leading
        column.spacing = 2
        for (section, rows) in sections {
            if let last = column.arrangedSubviews.last { column.setCustomSpacing(16, after: last) }
            let heading = NSTextField(labelWithString: section.rawValue)
            heading.font = .systemFont(ofSize: NSFont.smallSystemFontSize, weight: .semibold)
            heading.textColor = NSColor.white.withAlphaComponent(0.55)
            column.addArrangedSubview(heading)
            column.setCustomSpacing(6, after: heading)
            for row in rows {
                let button = KeyMenuButton(row)
                button.target = self
                button.action = #selector(clicked)
                button.widthAnchor.constraint(equalToConstant: Self.columnWidth).isActive = true
                buttons.append(button)
                column.addArrangedSubview(button)
            }
        }
        return column
    }

    @objc private func clicked(_ sender: KeyMenuButton) {
        if let key = sender.row.key { press(key) }
    }

    /// Lights the caps of `keys`, whose switches are on.
    func light(_ keys: Set<VisualizerView.Key>) {
        for button in buttons { button.isLit = button.row.key.map(keys.contains) ?? false }
    }

    /// Centers the menu in `bounds`, in columns if they fit across.
    func fit(in bounds: NSRect) {
        let room = bounds.insetBy(dx: Self.margin, dy: Self.margin)
        stack.orientation = .horizontal
        stack.alignment = .top
        var content = stack.fittingSize
        if content.width + 2 * Self.padding > room.width {
            stack.orientation = .vertical
            stack.alignment = .leading
            content = stack.fittingSize
        }
        let size = NSSize(
            width: min(content.width + 2 * Self.padding, max(room.width, 0)),
            height: min(content.height + 2 * Self.padding, max(room.height, 0)))
        frame = NSRect(
            x: (bounds.midX - size.width / 2).rounded(),
            y: (bounds.midY - size.height / 2).rounded(),
            width: size.width, height: size.height)
        scroller.frame = NSRect(origin: .zero, size: size)
        scroller.hasVerticalScroller = content.height + 2 * Self.padding > size.height
        scroller.documentView?.setFrameSize(
            NSSize(width: size.width, height: content.height + 2 * Self.padding))
        stack.frame = NSRect(
            origin: NSPoint(x: Self.padding, y: Self.padding), size: content)
    }

    /// A click between the rows stays in the menu; one outside it closes it.
    override func mouseDown(with event: NSEvent) {}
}

/// A row of the menu: the key's cap, lit while what it switches is on, and what it does.
final class KeyMenuButton: NSButton {
    private static let capHeight: CGFloat = 20
    private static let capWidth: CGFloat = 32

    let row: KeyMenuRow
    var isLit = false {
        didSet {
            guard isLit != oldValue else { return }
            setAccessibilityValue(isLit ? "on" : "off")
            needsDisplay = true
        }
    }
    private var isHovered = false { didSet { needsDisplay = true } }

    init(_ row: KeyMenuRow) {
        self.row = row
        super.init(frame: .zero)
        title = row.title
        isBordered = false
        isEnabled = row.key != nil
        // The flock's view keeps the keys.
        refusesFirstResponder = true
        setAccessibilityLabel("\(row.title), \(row.cap)")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("built in code, not from a nib") }

    override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: Self.capHeight + 4)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas { removeTrackingArea(area) }
        addTrackingArea(
            NSTrackingArea(
                rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                owner: self))
    }

    override func mouseEntered(with event: NSEvent) { isHovered = isEnabled }
    override func mouseExited(with event: NSEvent) { isHovered = false }

    override func draw(_ dirtyRect: NSRect) {
        if isHovered || isHighlighted {
            NSColor.white.withAlphaComponent(isHighlighted ? 0.22 : 0.1).setFill()
            NSBezierPath(roundedRect: bounds, xRadius: 6, yRadius: 6).fill()
        }
        let cap = NSRect(
            x: 4, y: (bounds.height - Self.capHeight) / 2, width: Self.capWidth,
            height: Self.capHeight)
        NSColor.white.withAlphaComponent(isLit ? 0.9 : 0.16).setFill()
        NSBezierPath(roundedRect: cap, xRadius: 5, yRadius: 5).fill()
        let capText = NSAttributedString(
            string: row.cap,
            attributes: [
                .font: NSFont.systemFont(ofSize: 12, weight: .semibold),
                .foregroundColor: isLit ? NSColor.black : NSColor.white,
            ])
        let capSize = capText.size()
        capText.draw(
            at: NSPoint(x: cap.midX - capSize.width / 2, y: cap.midY - capSize.height / 2))
        let text = NSAttributedString(
            string: row.title,
            attributes: [
                .font: NSFont.systemFont(ofSize: NSFont.systemFontSize),
                .foregroundColor: NSColor.white,
            ])
        text.draw(at: NSPoint(x: cap.maxX + 10, y: bounds.midY - text.size().height / 2))
    }
}

private final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}
