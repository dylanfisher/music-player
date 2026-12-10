import AppKit
import Choreography

/// The director's log in the tuning panel (ADR 0247): a scrolling text view that follows the
/// end unless the owner scrolled up. New lines are appended and the lines the ring dropped
/// are removed from the top, so a scrolled-up view keeps its position and a selection keeps
/// its text, instead of the whole text being replaced on every line.
@MainActor
final class DirectorLogView: NSScrollView {
    let textView = NSTextView()
    /// The log's `written` as last shown, or -1 before the first.
    private var shown = -1

    init() {
        super.init(frame: .zero)
        textView.isEditable = false
        textView.isRichText = false
        textView.font = .monospacedDigitSystemFont(
            ofSize: NSFont.smallSystemFontSize, weight: .regular)
        // Grows with its text and tracks the width, so a line never wraps to nothing and the
        // view scrolls instead of clipping.
        textView.minSize = .zero
        textView.maxSize = NSSize(
            width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(
            width: 0, height: CGFloat.greatestFiniteMagnitude)
        documentView = textView
        hasVerticalScroller = true
        borderType = .bezelBorder
    }

    required init?(coder: NSCoder) { fatalError("not made from a nib") }

    /// Shows `log`, appending what is new.
    func show(_ log: DirectorLog) {
        guard log.written != shown else { return }
        defer { shown = log.written }
        let wasAtEnd = contentView.bounds.maxY >= textView.frame.height - 4
        let origin = contentView.bounds.origin
        let selection = textView.selectedRange()
        let lines = log.lines
        guard shown >= 0, let added = log.lines(after: shown), let storage = textView.textStorage
        else {
            textView.string = lines.joined(separator: "\n")
            if wasAtEnd { textView.scrollToEndOfDocument(nil) }
            return
        }
        let attributes: [NSAttributedString.Key: Any] = [
            .font: textView.font as Any, .foregroundColor: NSColor.textColor,
        ]
        if !added.isEmpty {
            let separator = storage.length > 0 ? "\n" : ""
            storage.append(
                NSAttributedString(
                    string: separator + added.joined(separator: "\n"), attributes: attributes))
        }
        // The lines the ring dropped, from the top, and the room they took.
        let text = storage.string as NSString
        var dropped = NSRange(location: 0, length: 0)
        var keep = text.components(separatedBy: "\n").count
        while keep > lines.count {
            dropped.length =
                text.range(
                    of: "\n",
                    range: NSRange(
                        location: dropped.length, length: text.length - dropped.length)
                ).upperBound
            keep -= 1
        }
        var removed: CGFloat = 0
        if dropped.length > 0, let layout = textView.layoutManager,
            let container = textView.textContainer
        {
            layout.ensureLayout(forCharacterRange: dropped)
            removed =
                layout.boundingRect(
                    forGlyphRange: layout.glyphRange(
                        forCharacterRange: dropped, actualCharacterRange: nil), in: container
                ).height
            storage.deleteCharacters(in: dropped)
        }
        let start = max(selection.location - dropped.length, 0)
        let end = max(selection.location + selection.length - dropped.length, 0)
        textView.setSelectedRange(NSRange(location: start, length: end - start))
        if wasAtEnd {
            textView.scrollToEndOfDocument(nil)
        } else {
            contentView.scroll(to: NSPoint(x: origin.x, y: max(origin.y - removed, 0)))
            reflectScrolledClipView(contentView)
        }
    }
}
