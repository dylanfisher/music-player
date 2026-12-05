import AppKit
import Library
import Settings

/// Rename Column… in the track table's header menu (ADR 0239): a column's title of the user's
/// own, kept in the config file's `browser.columnTitles`.
extension TrackTableController {
    /// Shows `titles` in the headers; a column they don't list shows its own title.
    func setColumnTitles(_ titles: ColumnTitles) {
        columnTitles = titles
        for column in TrackColumn.allCases {
            table.tableColumn(withIdentifier: NSUserInterfaceItemIdentifier(column.rawValue))?
                .title = header(column)
        }
    }

    /// The column's header: the user's title, else its own. Now Playing is too narrow for its
    /// name, which the menu and the tooltip give.
    func header(_ column: TrackColumn) -> String {
        columnTitles.titles[column] ?? (column == .nowPlaying ? "" : column.headerTitle)
    }

    /// The column's item in the header's menu: its own title, and the user's after it, so two
    /// columns titled alike still read apart.
    func menuTitle(_ column: TrackColumn) -> String {
        columnTitles.titles[column].map { "\(column.title) (\($0))" } ?? column.title
    }

    /// The header column under the right-click that opened the menu, if it was on one.
    func clickedHeaderColumn() -> TrackColumn? {
        guard let headerView = table.headerView, let event = NSApp.currentEvent,
            event.window === headerView.window
        else { return nil }
        let index = headerView.column(at: headerView.convert(event.locationInWindow, from: nil))
        guard table.tableColumns.indices.contains(index) else { return nil }
        return TrackColumn(rawValue: table.tableColumns[index].identifier.rawValue)
    }

    /// Rename Column… for `column`, and Use Default Title once it has one of the user's, then a
    /// separator; nothing when the click wasn't on a column.
    func addTitleItems(to menu: NSMenu, for column: TrackColumn?) {
        guard let column else { return }
        let rename = NSMenuItem(
            title: "Rename “\(header(column).isEmpty ? column.title : header(column))”…",
            action: #selector(renameColumn(_:)), keyEquivalent: "")
        rename.target = self
        rename.representedObject = column.rawValue
        menu.addItem(rename)
        if columnTitles.titles[column] != nil {
            let restore = NSMenuItem(
                title: "Use Default Title (“\(column.headerTitle)”)",
                action: #selector(useDefaultTitle(_:)), keyEquivalent: "")
            restore.target = self
            restore.representedObject = column.rawValue
            menu.addItem(restore)
        }
        menu.addItem(.separator())
    }

    /// The titles with `column`'s set to `title`, or back to its own when `title` is its own.
    func titles(renaming column: TrackColumn, to title: String) -> ColumnTitles {
        var titles = columnTitles
        titles.titles[column] = title == column.headerTitle ? nil : title
        return titles
    }

    @objc private func renameColumn(_ item: NSMenuItem) {
        guard let raw = item.representedObject as? String,
            let column = TrackColumn(rawValue: raw), let window = table.window
        else { return }
        let initial = columnTitles.titles[column] ?? column.headerTitle
        askForName("Rename Column", button: "Rename", initial: initial, over: window) {
            [weak self] title in
            guard let self else { return }
            titlesChosen(titles(renaming: column, to: title))
        }
    }

    @objc private func useDefaultTitle(_ item: NSMenuItem) {
        guard let raw = item.representedObject as? String,
            let column = TrackColumn(rawValue: raw)
        else { return }
        titlesChosen(titles(renaming: column, to: column.headerTitle))
    }
}

extension LibraryBrowser {
    /// Called with the titles a rename in the track table's header menu asks for.
    public var columnTitlesChosen: (ColumnTitles) -> Void {
        get { table.titlesChosen }
        set { table.titlesChosen = newValue }
    }

    /// Follows `browser.columnTitles`: the track table's headers, and the timeline's, which
    /// shows the same columns.
    public func setColumnTitles(_ titles: ColumnTitles) {
        table.setColumnTitles(titles)
        for column in TrackColumn.allCases {
            let identifier = NSUserInterfaceItemIdentifier(column.rawValue)
            timeline.table.tableColumn(withIdentifier: identifier)?.title =
                titles.titles[column] ?? column.title
        }
    }
}
