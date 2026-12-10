import AppKit
import Testing

@testable import Choreography
@testable import Visualizer

/// The log view appends new lines and keeps the owner's scroll position and selection when
/// they have scrolled up (ADR 0247).
@MainActor @Suite struct DirectorLogViewTests {
    private func view() -> DirectorLogView {
        let made = DirectorLogView()
        made.frame = NSRect(x: 0, y: 0, width: 400, height: 150)
        made.layoutSubtreeIfNeeded()
        return made
    }

    private func write(_ log: inout DirectorLog, _ range: Range<Int>) {
        for index in range { log.add("line \(index)", seconds: Float(index), beat: index) }
    }

    @Test func aScrolledUpViewKeepsItsPositionAndSelection() {
        let log = view()
        var lines = DirectorLog()
        write(&lines, 0..<100)
        log.show(lines)
        log.textView.scrollToBeginningOfDocument(nil)
        let selected = (log.textView.string as NSString).range(of: "line 20")
        log.textView.setSelectedRange(selected)
        write(&lines, 100..<105)
        log.show(lines)
        #expect(log.contentView.bounds.origin.y == 0)
        #expect(
            (log.textView.string as NSString).substring(with: log.textView.selectedRange())
                == "line 20")
        #expect(log.textView.string.hasSuffix("line 104"))
        #expect(log.textView.string == lines.lines.joined(separator: "\n"))
    }

    @Test func aViewAtTheEndFollowsIt() {
        let log = view()
        var lines = DirectorLog()
        write(&lines, 0..<100)
        log.show(lines)
        write(&lines, 100..<110)
        log.show(lines)
        #expect(log.contentView.bounds.maxY >= log.textView.frame.height - 4)
    }

    @Test func linesTheRingDroppedLeaveTheTopAndTheSelectionKeepsItsText() {
        let log = view()
        var lines = DirectorLog()
        write(&lines, 0..<DirectorLog.capacity)
        log.show(lines)
        log.textView.scrollToBeginningOfDocument(nil)
        log.textView.setSelectedRange((log.textView.string as NSString).range(of: "line 150"))
        write(&lines, DirectorLog.capacity..<(DirectorLog.capacity + 3))
        log.show(lines)
        #expect(log.textView.string == lines.lines.joined(separator: "\n"))
        #expect(log.textView.string.hasPrefix("0:03.0  beat 3  line 3"))
        #expect(
            (log.textView.string as NSString).substring(with: log.textView.selectedRange())
                == "line 150")
    }

    @Test func aLogTheViewHasntSeenFromTheStartIsShownWhole() {
        let log = view()
        var lines = DirectorLog()
        write(&lines, 0..<10)
        log.show(lines)
        var other = DirectorLog()
        write(&other, 0..<1000)
        log.show(other)
        #expect(log.textView.string == other.lines.joined(separator: "\n"))
    }
}
