import AppKit
import Settings
import Testing

@testable import Choreography
@testable import Visualizer

/// The tuning panel's collapse to its title bar, the layout it keeps, and its search.
@MainActor @Suite struct TuningPanelTests {
    private func panel(
        _ model: TuningPanelModel = TuningPanelModel(overriding: TuningValues()),
        layout: TuningPanelLayout = TuningPanelLayout()
    ) throws -> (TuningPanel, NSWindow) {
        let made = TuningPanel(model: model, layout: layout) { nil }
        return (made, try #require(made.window))
    }

    /// A panel made from a collapsed layout opens collapsed, and opens to the kept height.
    /// Collapsing keeps the top left and leaves the title bar; opening again restores the
    /// height it had, and each change reports the layout to keep.
    @Test func collapsingKeepsTheTopLeftAndOpeningRestoresTheHeight() throws {
        let (panel, window) = try panel(
            layout: TuningPanelLayout(collapsed: true, expandedHeight: 450))
        #expect(panel.isCollapsed)
        #expect(window.contentLayoutRect.height == 0)
        window.setFrameTopLeftPoint(NSPoint(x: 50, y: 700))
        panel.setCollapsed(false, animate: false)
        #expect(window.frame.height == 450 && window.frame.maxY == 700)
        var kept: [TuningPanelLayout] = []
        panel.layoutChanged = { kept.append($0) }
        window.setFrame(NSRect(x: 100, y: 100, width: 330, height: 500), display: false)
        let titleHeight = window.frame.height - window.contentLayoutRect.height
        panel.setCollapsed(true, animate: false)
        #expect(panel.isCollapsed)
        #expect(
            window.frame == NSRect(x: 100, y: 600 - titleHeight, width: 330, height: titleHeight))
        #expect(kept.last == TuningPanelLayout(collapsed: true, expandedHeight: 500))
        panel.toggleCollapsed()
        #expect(!panel.isCollapsed)
        #expect(window.frame.maxY == 600 && window.frame.minX == 100)
        #expect(window.frame.height == 500)
        #expect(kept.last == TuningPanelLayout(collapsed: false))
        #expect(window.contentView?.subviews.isEmpty == false)
    }

    /// Opened no taller than the room under its top, and never under the least height.
    @Test func openingFitsTheRoomUnderItsTop() {
        let frame = NSRect(x: 0, y: 500, width: 330, height: 22)
        let room = NSRect(x: 0, y: 100, width: 1000, height: 800)
        #expect(
            TuningPanel.expandedFrame(frame, height: 900, room: room)
                == NSRect(x: 0, y: 100, width: 330, height: 422))
        #expect(
            TuningPanel.expandedFrame(frame, height: 300, room: room).height
                == TuningPanel.minSize.height)
        #expect(
            TuningPanel.collapsedFrame(room, titleHeight: 20)
                == NSRect(x: 0, y: 880, width: 1000, height: 20))
    }

    /// The search hides the rows that don't match and opens their sections; clearing it shows
    /// the sections open as they were; Changed Only shows only the rows off their defaults, and
    /// a reset hides the row again; Collapse All keeps none open. One panel, as each is slow to
    /// build.
    @Test func theSearchAndChangedOnlyPickTheRows() throws {
        let model = TuningPanelModel(overriding: TuningValues())
        let (panel, _) = try panel(model)
        model.changed = { [weak panel] in panel?.showValues() }
        #expect(panel.openTitles == TuningPanel.openSections)
        panel.search.stringValue = "trail length"
        panel.applyFilter()
        let shown = Set(panel.rows.filter { !$0.value.isHidden }.map(\.key))
        let matches = model.shown(matching: "trail length", changedOnly: false).flatMap(\.tunes)
        #expect(shown == Set(matches))
        #expect(shown.contains(.trailSeconds) && shown.count < 5)
        panel.search.stringValue = ""
        panel.applyFilter()
        #expect(panel.rows.values.allSatisfy { !$0.isHidden })
        #expect(panel.openTitles == TuningPanel.openSections)
        model.set(.trailSeconds, 0.5)
        panel.changedOnly.state = .on
        panel.applyFilter()
        #expect(panel.rows.filter { !$0.value.isHidden }.map(\.key) == [.trailSeconds])
        model.reset(.trailSeconds)
        #expect(panel.rows.values.allSatisfy { $0.isHidden })
        panel.changedOnly.state = .off
        panel.applyFilter()
        panel.openAll(false)
        #expect(panel.openTitles.isEmpty)
    }
}
