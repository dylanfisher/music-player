import AppKit
import Settings
import Testing

@testable import Library
@testable import LibraryBrowser

// Rename Column… in the track table's header menu (ADR 0239).

@MainActor
private func browser() throws -> LibraryBrowser {
    let databaseURL = try writableBrowserDatabase()
    let index = try LibraryIndex(at: databaseURL)
    return LibraryBrowser(
        reader: try LibraryReader(databaseURL: databaseURL), index: index,
        layout: AppState().trackTable.defaultValue, browserHeight: 100, groupByAlbumArtist: false,
        thumbnails: nil)
}

@MainActor
private func headerTitle(_ table: NSTableView, _ column: TrackColumn) throws -> String {
    try #require(table.tableColumn(withIdentifier: .init(column.rawValue))).title
}

@MainActor @Test func aTitleOfTheUsersOwnShowsInTheHeadersUntilItsTakenAway() throws {
    let browser = try browser()
    #expect(try headerTitle(browser.table.table, .communityRating) == "Discogs Rating")

    browser.setColumnTitles(ColumnTitles([.communityRating: "Rating"]))
    #expect(try headerTitle(browser.table.table, .communityRating) == "Rating")
    #expect(try headerTitle(browser.timeline.table, .communityRating) == "Rating")
    // The tooltip keeps the column's own title.
    let tableColumn = try #require(
        browser.table.table.tableColumn(withIdentifier: .init("communityRating")))
    #expect(tableColumn.headerToolTip == "Discogs Rating")

    browser.setColumnTitles(ColumnTitles())
    #expect(try headerTitle(browser.table.table, .communityRating) == "Discogs Rating")
    #expect(try headerTitle(browser.timeline.table, .communityRating) == "Discogs Rating")
}

@MainActor @Test func theHeaderMenuRenamesTheClickedColumnFirstAndPutsItsTitleBack() throws {
    let browser = try browser()
    let table = browser.table
    var chosen: [ColumnTitles] = []
    browser.columnTitlesChosen = { chosen.append($0) }

    let menu = NSMenu()
    table.addTitleItems(to: menu, for: .communityRating)
    #expect(menu.items.map(\.title) == ["Rename “Discogs Rating”…", ""])
    #expect(menu.items.last?.isSeparatorItem == true)
    // A click off every column adds nothing.
    let off = NSMenu()
    table.addTitleItems(to: off, for: nil)
    #expect(off.items.isEmpty)

    // A rename to the column's own title takes the user's away.
    #expect(
        table.titles(renaming: .communityRating, to: "Rating").titles
            == [.communityRating: "Rating"])
    browser.setColumnTitles(ColumnTitles([.communityRating: "Rating"]))
    #expect(table.titles(renaming: .communityRating, to: "Discogs Rating").titles.isEmpty)

    let renamed = NSMenu()
    table.addTitleItems(to: renamed, for: .communityRating)
    #expect(
        renamed.items.map(\.title)
            == ["Rename “Rating”…", "Use Default Title (“Discogs Rating”)", ""])
    // The column list names both titles, so it reads apart from the star Rating column.
    #expect(table.menuTitle(.communityRating) == "Discogs Rating (Rating)")
    #expect(table.menuTitle(.rating) == "Rating")

    let restore = renamed.items[1]
    _ = (restore.target as AnyObject).perform(restore.action, with: restore)
    #expect(chosen == [ColumnTitles()])
}
