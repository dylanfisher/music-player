import AppKit
import Commands
import DisplayText
import Fixtures
import Foundation
import Testing
import WindowPlacement

@testable import Settings
@testable import SettingsWindow

/// A schema with one setting of each kind the General pane draws, none of which has UI code.
private struct Schema: SettingsSchema {
    let flag = Setting("a.flag", title: "Flag", default: false, "A bool.")
    let count = Setting("a.count", title: "Count", default: 5, range: 1...10, "An integer.")
    let limit = Setting<Int?>("a.limit", title: "Limit", default: nil, range: 1...9, "Or null.")
    let gain = Setting("a.gain", title: "Gain", default: 0.5, range: 0...1, "A number.")
    let name = Setting("a.name", title: "Name", default: "x", "A string.")
    let look = Setting("a.look", title: "Look", default: Appearance.auto, "A choice.")
    let folders = Setting<[WatchedFolder]>("a.folders", title: "Folders", default: [], "Folders.")
}

/// A model over a dictionary standing in for the config file, and the dictionary.
@MainActor
private func model() -> (GeneralModel, () -> [String: Any]) {
    nonisolated(unsafe) var values: [String: Any] = [
        "a.flag": false, "a.count": 5, "a.limit": NSNull(), "a.gain": 0.5, "a.name": "x",
        "a.look": "auto", "a.folders": [Any](),
    ]
    let model = GeneralModel(
        settings: Schema().settings, searcherInstalled: true, value: { values[$0] },
        set: { key, json in values[key] = json }, isBlocked: { false })
    return (model, { values })
}

@MainActor
private func actions(
    openConfigFile: @escaping () -> Void = {}, chooseSyncFolder: @escaping () -> Void = {},
    openSyncFolder: @escaping () -> Void = {}, chooseStagingFolder: @escaping () -> Void = {},
    addFolder: @escaping () -> Void = {}, removeFolder: @escaping (Int) -> Void = { _ in },
    rescanNow: @escaping () -> Void = {}, rescanFolders: @escaping ([Int]) -> Void = { _ in },
    outputs: @escaping () -> [OutputOption] = { [] },
    searchingOutputs: @escaping () -> Bool = { false },
    chooseOutput: @escaping (OutputChoice) -> Void = { _ in },
    showHealth: @escaping () -> Void = {},
    libraryDatabase: @escaping () async throws -> LibraryDatabase = {
        LibraryDatabase(
            indexPath: "/tmp/library.sqlite", indexBytes: 0, snapshots: [], lastProblem: nil)
    },
    revealIndex: @escaping () -> Void = {}, backUpNow: @escaping () async -> Void = {},
    restoreSnapshot: @escaping (LibraryDatabase.Snapshot) -> Void = { _ in }
) -> SettingsActions {
    SettingsActions(
        openConfigFile: openConfigFile, revealConfigFile: {}, copyDefaultConfig: {},
        chooseSyncFolder: chooseSyncFolder, openSyncFolder: openSyncFolder,
        chooseStagingFolder: chooseStagingFolder, addFolder: addFolder,
        removeFolder: removeFolder, rescanNow: rescanNow,
        rescanFolders: rescanFolders, outputs: outputs,
        searchOutputs: {}, searchingOutputs: searchingOutputs, chooseOutput: chooseOutput,
        showHealth: showHealth,
        libraryDatabase: libraryDatabase, revealIndex: revealIndex, backUpNow: backUpNow,
        restoreSnapshot: restoreSnapshot)
}

private var appearanceChoices: [SettingKind.Choice] {
    guard case .choice(let choices) = Appearance.kind else { preconditionFailure() }
    return choices
}

@MainActor @Test func theRowsComeFromTheSchemaInOrder() {
    let (model, _) = model()
    #expect(model.rows.map(\.key) == Schema().settings.map(\.key))
    #expect(
        model.rows.map(\.control) == [
            .checkbox,
            .number(whole: true, optional: false),
            .number(whole: true, optional: true),
            .number(whole: false, optional: false),
            .text(optional: false),
            .popUp(appearanceChoices),
            .folders,
        ])
    #expect(model.rows[0].title == "Flag")
    #expect(model.rows[0].summary == "A bool.")
}

@MainActor @Test func everyAppSettingButTheConfigFileOnesHasARow() {
    let schema = AppSettings()
    let model = GeneralModel(
        settings: schema.settings, searcherInstalled: true, value: { _ in nil }, set: { _, _ in },
        isBlocked: { false })
    let inTheFileOnly: Set<String> = [
        schema.networkScanReaders.key, schema.resume.key, schema.browserGroupings.key,
        schema.columnTitles.key,
        schema.discogsDumpsFolder.key, schema.discogsCatalogPath.key, schema.discogsToken.key,
        schema.discogsMapping.key, schema.discogsSavedMappings.key,
        schema.discogsKeepExistingValues.key, schema.discogsSkipVideo.key,
        schema.discogsFillSortArtist.key, schema.discogsArtwork.key, schema.recommenderToken.key,
        schema.threadsOtherArtistsOnly.key, schema.threadsHiddenKinds.key,
        schema.threadsPlayed.key, schema.threadsYears.key, schema.visualizerTuning.key,
        schema.visualizerTuningPresets.key,
    ]
    #expect(
        model.rows.map(\.key) == schema.settings.map(\.key).filter { !inTheFileOnly.contains($0) })
    #expect(!model.rows.contains { $0.control == .readOnly })
    let appearance = model.rows.first { $0.key == AppSettings().appearance.key }
    #expect(appearance?.control == .popUp(appearanceChoices))
}

@MainActor @Test func valuesReadAndWriteAsJSONHoldsThem() throws {
    let (model, values) = model()
    #expect(!model.isOn("a.flag"))
    try model.setOn("a.flag", true)
    #expect(model.isOn("a.flag"))
    try model.setChoice("a.look", "dark")
    #expect(model.choice("a.look") == "dark")
    #expect(model.text("a.count") == "5")
    #expect(model.text("a.limit") == "")
    try model.setText("a.count", " 7 ")
    #expect(values()["a.count"] as? Int == 7)
    try model.setText("a.limit", "")
    #expect(values()["a.limit"] is NSNull)
    try model.setText("a.gain", "0.25")
    #expect(values()["a.gain"] as? Double == 0.25)
    try model.setText("a.name", "y")
    #expect(model.text("a.name") == "y")
}

@MainActor @Test func textThatIsntANumberThrowsNamingTheSetting() {
    let (model, values) = model()
    #expect(throws: ConfigProblem(line: nil, message: #"Count needs a whole number, not "2.5""#)) {
        try model.setText("a.count", "2.5")
    }
    #expect(throws: ConfigProblem(line: nil, message: #"Gain needs a number, not "half""#)) {
        try model.setText("a.gain", "half")
    }
    #expect(values()["a.count"] as? Int == 5)
}

/// A model whose watched folders are a local folder, a folder on a share and a whole share,
/// and the folders as the config file has them after any change.
@MainActor
private func modelWithFoldersAndValues() -> (GeneralModel, () -> [[String: Any]]) {
    nonisolated(unsafe) var folders: [[String: Any]] = [
        ["path": "/Music", "kind": "local", "pollIntervalMinutes": 60],
        [
            "path": "library", "share": "smb://nas/music", "kind": "network",
            "pollIntervalMinutes": 30,
        ],
        [
            "path": "", "share": "smb://nas/other", "kind": "network",
            "pollIntervalMinutes": 5,
        ],
    ]
    let model = GeneralModel(
        settings: Schema().settings, searcherInstalled: true,
        value: { $0 == "a.folders" ? folders : nil },
        set: { key, json in
            if key == "a.folders", let json = json as? [[String: Any]] { folders = json }
        }, isBlocked: { false })
    return (model, { folders })
}

@MainActor
private func modelWithFolders() -> GeneralModel { modelWithFoldersAndValues().0 }

@MainActor @Test func theWatchedFoldersAreListedWithTheirKindAndRescans() {
    let (model, _) = model()
    #expect(model.folders("a.folders").isEmpty)
    #expect(
        modelWithFolders().folders("a.folders") == [
            .init(location: "/Music", kind: "Local", rescans: "On change"),
            .init(
                location: "library on smb://nas/music", kind: "Network", rescans: "Every 30 min",
                interval: .every(minutes: 30)),
            .init(
                location: "smb://nas/other", kind: "Network", rescans: "Every 5 min",
                interval: .every(minutes: 5)),
        ])
}

@MainActor @Test func theRescanIntervalsStayInTheSchemasRange() {
    let range = WatchedFolder.pollIntervalRangeMinutes
    #expect(GeneralModel.rescanIntervalsMinutes.first == range.lowerBound)
    #expect(GeneralModel.rescanIntervalsMinutes.last == range.upperBound)
    #expect(GeneralModel.rescanIntervalsMinutes == GeneralModel.rescanIntervalsMinutes.sorted())
    #expect(GeneralModel.rescansText(.every(minutes: 60)) == "Every hour")
    #expect(GeneralModel.rescansText(.every(minutes: 1440)) == "Every 24 hours")
    #expect(GeneralModel.rescansText(.every(minutes: 90)) == "Every 90 min")
    #expect(GeneralModel.rescansText(.never) == "Never")
    let odd = GeneralModel.Folder(
        location: "x", kind: "Network", rescans: "", interval: .every(minutes: 45))
    #expect(GeneralModel.rescanChoices(odd).contains(.every(minutes: 45)))
    #expect(GeneralModel.rescanChoices(odd).last == .never)
}

@MainActor @Test func theRescansColumnSetsANetworkFoldersInterval() throws {
    let (model, folders) = modelWithFoldersAndValues()
    let pane = FoldersPane(model: model, actions: actions())
    _ = pane.view
    let column = try #require(pane.table.tableColumns.firstIndex { $0.title == "Rescans" })
    let local = pane.table.delegate?.tableView?(
        pane.table, viewFor: pane.table.tableColumns[column], row: 0)
    #expect((local as? NSTextField)?.stringValue == "On change")
    let popUp = try #require(
        pane.table.delegate?.tableView?(
            pane.table, viewFor: pane.table.tableColumns[column], row: 1) as? NSPopUpButton)
    #expect(popUp.titleOfSelectedItem == "Every 30 min")
    #expect(popUp.itemTitles.contains("Every 6 hours"))
    popUp.selectItem(withTitle: "Every 6 hours")
    _ = popUp.sendAction(popUp.action, to: popUp.target)
    #expect(folders()[1]["pollIntervalMinutes"] as? Int == 360)
    #expect(folders()[1]["share"] as? String == "smb://nas/music")
    #expect(folders()[2]["pollIntervalMinutes"] as? Int == 5)
    #expect(model.folders("a.folders")[1].rescans == "Every 6 hours")
    popUp.selectItem(withTitle: "Never")
    _ = popUp.sendAction(popUp.action, to: popUp.target)
    #expect(folders()[1]["pollIntervalMinutes"] is NSNull)
    #expect(model.folders("a.folders")[1].interval == .never)
    pane.reload()
    let never = try #require(
        pane.table.delegate?.tableView?(
            pane.table, viewFor: pane.table.tableColumns[column], row: 1) as? NSPopUpButton)
    #expect(never.titleOfSelectedItem == "Never")
}

@MainActor @Test func theWatchedFoldersHaveAPaneOfTheirOwn() throws {
    var removed: [Int] = []
    var added = 0
    let pane = FoldersPane(
        model: modelWithFolders(),
        actions: actions(addFolder: { added += 1 }, removeFolder: { removed.append($0) }))
    _ = pane.view
    #expect(pane.table.numberOfRows == 3)
    #expect(!pane.removeButton.isEnabled)
    pane.table.selectRowIndexes([1], byExtendingSelection: false)
    #expect(pane.removeButton.isEnabled)
    click(pane.removeButton)
    #expect(removed == [1])
    func button(_ title: String, in view: NSView) -> NSButton? {
        if let button = view as? NSButton, button.title == title { return button }
        return view.subviews.lazy.compactMap { button(title, in: $0) }.first
    }
    try click(#require(button("Add…", in: pane.view)))
    #expect(added == 1)
}

@MainActor @Test func theSelectedFoldersAreRescannedFromAButtonOrTheContextMenu() throws {
    var rescanned: [[Int]] = []
    var all = 0
    let pane = FoldersPane(
        model: modelWithFolders(),
        actions: actions(rescanNow: { all += 1 }, rescanFolders: { rescanned.append($0) }))
    _ = pane.view
    #expect(!pane.rescanButton.isEnabled)
    pane.table.selectRowIndexes([0, 2], byExtendingSelection: false)
    #expect(pane.rescanButton.isEnabled)
    #expect(!pane.removeButton.isEnabled, "Remove takes one folder")
    click(pane.rescanButton)
    #expect(rescanned == [[0, 2]])

    let menu = try #require(pane.table.menu)
    #expect(menu.items.map(\.title) == ["Rescan", "Rescan All"])
    for item in menu.items {
        #expect(pane.validateMenuItem(item))
        let action = try #require(item.action)
        NSApp.sendAction(action, to: item.target, from: item)
    }
    #expect(rescanned == [[0, 2], [0, 2]])
    #expect(all == 1)
    pane.table.deselectAll(nil)
    #expect(!pane.validateMenuItem(menu.items[0]))
}

@MainActor @Test func withoutSearcherTheFileViewerIsLeftToTheConfigFile() {
    let schema = AppSettings()
    let model = GeneralModel(
        settings: schema.settings, searcherInstalled: false, value: { _ in nil },
        set: { _, _ in }, isBlocked: { false })
    let keys = model.rows.map(\.key)
    #expect(!keys.contains(schema.fileViewer.key))
    #expect(!keys.contains(schema.networkScanReaders.key))
    #expect(!keys.contains(schema.discogsDumpsFolder.key))
    #expect(!keys.contains(schema.discogsCatalogPath.key))
    #expect(!keys.contains(schema.discogsToken.key))
    #expect(!keys.contains(schema.discogsMapping.key))
    #expect(!keys.contains(schema.discogsSavedMappings.key))
    #expect(!keys.contains(schema.discogsKeepExistingValues.key))
    #expect(!keys.contains(schema.discogsSkipVideo.key))
    #expect(!keys.contains(schema.discogsFillSortArtist.key))
    #expect(!keys.contains(schema.discogsArtwork.key))
    for key in [
        schema.threadsOtherArtistsOnly.key, schema.threadsHiddenKinds.key,
        schema.threadsPlayed.key, schema.threadsYears.key, schema.visualizerTuning.key,
        schema.visualizerTuningPresets.key,
    ] {
        #expect(!keys.contains(key), "\(key) is set from the Threads panel")
    }
    #expect(keys.contains(schema.groupByAlbumArtist.key))
}

@MainActor @Test func theAppSettingsSitInNamedSectionsWithoutTheWatchedFolders() {
    let schema = AppSettings()
    let model = GeneralModel(
        settings: schema.settings, searcherInstalled: true, value: { _ in nil }, set: { _, _ in },
        isBlocked: { false })
    let sections = model.sections
    #expect(
        sections.map(\.section) == [
            .output, .playCounts, .sync, .receiver, .downloads, .remote, .folderChanges,
            .networkFolders,
            .libraryFolder, .browsing, .database, .theme, .trackTable, .visualizer,
            .lights, .titles, .toolbarStatus, .statusBar,
        ])
    #expect(
        sections.first { $0.section == .networkFolders }?.rows.map(\.key) == [
            schema.pausePollingDuringPlayback.key, schema.rescanNetworkFoldersAtLaunch.key,
        ])
    #expect(
        sections.first { $0.section == .libraryFolder }?.rows.map(\.key) == [
            schema.copyAddedFiles.key, schema.keepFilesOrganized.key, schema.libraryFolder.key,
        ])
    #expect(
        sections.first { $0.section == .folderChanges }?.rows.map(\.key) == [
            schema.removeMissingTracks.key, schema.rescanModifiedFiles.key,
        ])
    #expect(
        sections.first { $0.section == .playCounts }?.rows.map(\.key) == [schema.playedPercent.key])
    #expect(
        sections.first { $0.section == .browsing }?.rows.map(\.key) == [
            schema.groupByAlbumArtist.key, schema.separateReleases.key,
            schema.showRediscover.key, schema.showThreads.key, schema.fileViewer.key,
            schema.discogsPage.key,
        ])
    #expect(
        sections.first { $0.section == .database }?.rows.map(\.key) == [
            schema.snapshotFolder.key
        ])
    func keys(_ section: GeneralModel.Section) -> [String] {
        sections.first { $0.section == section }?.rows.map(\.key) ?? []
    }
    #expect(keys(.theme) == [schema.appearance.key, schema.glass.key])
    #expect(
        keys(.trackTable) == [
            schema.columnLines.key, schema.rowLines.key, schema.albumLines.key,
            schema.rowLineColor.key, schema.albumLineColor.key, schema.playingRowColor.key,
            schema.alternatingRows.key, schema.rowHeight.key, schema.artSize.key,
        ])
    #expect(keys(.titles) == [schema.windowTitle.key, schema.headerTitleFormat.key])
    #expect(
        keys(.toolbarStatus)
            == [schema.headerStatusLayout.key] + schema.customStatusLayouts.map(\.key))
    #expect(
        keys(.statusBar)
            == [
                schema.statusBarStyle.key, schema.statusBarLayout.key,
                schema.totalsFormat.key, schema.totalsListAndSelectionFormat.key,
                schema.totalsListFormat.key, schema.totalsSelectionFormat.key,
                schema.downloadsStatusStyle.key,
            ])
    let titleFormat = model.rows.first { $0.key == schema.headerTitleFormat.key }
    // It's a template like the window's title, with the same tokens.
    let windowTitle = model.rows.first { $0.key == schema.windowTitle.key }
    #expect(titleFormat?.control != nil && titleFormat?.control == windowTitle?.control)
    let listed = sections.flatMap(\.rows).map(\.key)
    #expect(listed.count == AppSettings().settings.count - 22)
    #expect(!listed.contains(AppSettings().resume.key))
    #expect(!listed.contains(AppSettings().browserGroupings.key))
    #expect(!listed.contains(AppSettings().watchedFolders.key))
    // The output device's row picks the renderer too.
    #expect(!listed.contains(AppSettings().outputRenderer.key))
    #expect(model.foldersRow?.key == AppSettings().watchedFolders.key)
}

@MainActor @Test func aRefusedValueIsPutBackInItsField() throws {
    let (model, values) = model()
    let pane = GeneralPane(
        model: model, configPath: "/tmp/config.json",
        actions: actions())
    let window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 700, height: 700), styleMask: [.titled],
        backing: .buffered, defer: false)
    window.contentView = pane.view
    func find(_ view: NSView) -> NSTextField? {
        if let field = view as? NSTextField, field.identifier?.rawValue == "a.count" {
            return field
        }
        return view.subviews.lazy.compactMap(find).first
    }
    let field = try #require(find(pane.view))
    #expect(window.makeFirstResponder(field))
    let editor = try #require(field.currentEditor() as? NSTextView)
    editor.string = "2.5"
    // Return ends the edit but leaves the field being edited.
    pane.controlTextDidEndEditing(
        Notification(name: NSControl.textDidEndEditingNotification, object: field))
    #expect(field.stringValue == "5")
    #expect(values()["a.count"] as? Int == 5)
}

@MainActor @Test func theOutputDeviceIsPickedFromTheOutputsFound() throws {
    let schema = AppSettings()
    var stored: [String: Any] = [schema.outputDeviceUID.key: "USB-9"]
    var options = outputOptions(
        devices: [FoundOutput(id: "Speakers", name: "Speakers")],
        renderers: [FoundOutput(id: "uuid:denon", name: "Denon")], current: .device(uid: "USB-9"))
    var chosen: [OutputChoice] = []
    let model = GeneralModel(
        settings: schema.settings, searcherInstalled: true, value: { stored[$0] },
        set: { key, json in stored[key] = json }, isBlocked: { false })
    #expect(model.rows.first { $0.key == schema.outputDeviceUID.key }?.control == .output)
    let pane = GeneralPane(
        model: model, configPath: "/tmp/config.json",
        actions: actions(outputs: { options }, chooseOutput: { chosen.append($0) }))
    func find(_ view: NSView) -> NSPopUpButton? {
        if let popUp = view as? NSPopUpButton,
            popUp.identifier?.rawValue == schema.outputDeviceUID.key
        {
            return popUp
        }
        return view.subviews.lazy.compactMap(find).first
    }
    let popUp = try #require(find(pane.view))
    #expect(popUp.itemTitles == ["System Default", "Speakers", "USB-9 (not connected)", "Denon"])
    #expect(popUp.titleOfSelectedItem == "USB-9 (not connected)")
    popUp.selectItem(at: 3)
    _ = popUp.target?.perform(popUp.action, with: popUp)
    #expect(chosen == [.renderer(udn: "uuid:denon")])
    // A device that comes and a renderer that's chosen show on reload.
    stored[schema.outputRenderer.key] = "uuid:denon"
    options.insert(OutputOption(choice: .device(uid: "Speakers"), title: "Speakers"), at: 1)
    pane.reload()
    #expect(
        popUp.itemTitles == [
            "System Default", "Speakers", "Speakers", "USB-9 (not connected)", "Denon",
        ])
    #expect(popUp.titleOfSelectedItem == "Denon")
}

@MainActor @Test func theOutputPopUpSaysWhileRenderersAreSearchedFor() throws {
    let schema = AppSettings()
    var searching = true
    let model = GeneralModel(
        settings: schema.settings, searcherInstalled: true, value: { _ in nil },
        set: { _, _ in }, isBlocked: { false })
    let pane = GeneralPane(
        model: model, configPath: "/tmp/config.json",
        actions: actions(
            outputs: { outputOptions(devices: [], renderers: [], current: .systemDefault) },
            searchingOutputs: { searching }))
    func find(_ view: NSView) -> NSPopUpButton? {
        if let popUp = view as? NSPopUpButton,
            popUp.identifier?.rawValue == schema.outputDeviceUID.key
        {
            return popUp
        }
        return view.subviews.lazy.compactMap(find).first
    }
    let popUp = try #require(find(pane.view))
    #expect(popUp.itemTitles == ["System Default", searchingForRenderers])
    #expect(popUp.itemArray.map(\.isEnabled) == [true, false])
    #expect(popUp.titleOfSelectedItem == "System Default")
    searching = false
    pane.reload()
    #expect(popUp.itemTitles == ["System Default"])
    // Opening the popup starts a search, which the popup shows without a reload.
    let menu = try #require(popUp.menu)
    searching = true
    pane.menuWillOpen(menu)
    #expect(popUp.itemTitles == ["System Default", searchingForRenderers])
}

@MainActor @Test func theReceiversRowsFollowItsSwitch() throws {
    let schema = AppSettings()
    var stored: [String: Any] = [schema.receiverEnabled.key: false]
    let model = GeneralModel(
        settings: schema.settings, searcherInstalled: true, value: { stored[$0] },
        set: { key, json in stored[key] = json }, isBlocked: { false })
    #expect(model.isEnabled(schema.receiverEnabled.key))
    #expect(!model.isEnabled(schema.receiverAddress.key))
    #expect(model.isEnabled(schema.hogMode.key))
    let receiverRows = model.sections.first { $0.section == .receiver }?.rows.map(\.key)
    #expect(receiverRows == [schema.receiverEnabled.key, schema.receiverAddress.key])

    let pane = GeneralPane(
        model: model, configPath: nil, actions: actions(), sections: [.receiver])
    _ = pane.view
    try click(#require(pane.disclosures[schema.receiverAddress.key]))
    let address = try #require(view(schema.receiverAddress.key, in: pane.view) as? NSTextField)
    #expect(!address.isEnabled)
    let toggle = try #require(view(schema.receiverEnabled.key, in: pane.view) as? NSButton)
    click(toggle)
    #expect(stored[schema.receiverEnabled.key] as? Bool == true)
    #expect(address.isEnabled)
}

@MainActor @Test func theReceiverAddressWaitsUnderItsDisclosureUntilItHasAValue() throws {
    let schema = AppSettings()
    let key = schema.receiverAddress.key
    var stored: [String: Any] = [schema.receiverEnabled.key: true, key: NSNull()]
    let model = GeneralModel(
        settings: schema.settings, searcherInstalled: true, value: { stored[$0] },
        set: { key, json in stored[key] = json }, isBlocked: { false })
    let pane = GeneralPane(
        model: model, configPath: nil, actions: actions(), sections: [.receiver])
    _ = pane.view
    let row = try #require(pane.fallbackRows[key])
    let triangle = try #require(pane.disclosures[key])
    #expect(row.isHidden)
    click(triangle)
    #expect(!row.isHidden)
    click(triangle)
    #expect(row.isHidden)
    // An address in the config file shows the row open.
    stored[key] = "192.0.2.45"
    pane.reload()
    #expect(!row.isHidden && triangle.state == .on)
    let opened = GeneralPane(
        model: model, configPath: nil, actions: actions(), sections: [.receiver])
    _ = opened.view
    #expect(opened.fallbackRows[key]?.isHidden == false)
}

@MainActor @Test func aColorRowIsAWellWithADefaultButton() async throws {
    let schema = AppSettings()
    let key = schema.rowLineColor.key
    var stored: [String: Any] = [key: NSNull()]
    let model = GeneralModel(
        settings: schema.settings, searcherInstalled: true, value: { stored[$0] },
        set: { key, json in stored[key] = json }, isBlocked: { false })
    #expect(model.rows.first { $0.key == key }?.control == .color(optional: true))
    #expect(model.color(key) == nil)
    let pane = GeneralPane(
        model: model, configPath: nil, actions: actions(), sections: [.trackTable])
    pane.reload()
    let well = try #require(view(key, in: pane.view) as? NSColorWell)
    let reset = try #require(button("Default", in: pane.view))
    #expect(!reset.isEnabled)
    well.color = NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 0.5)
    _ = well.sendAction(well.action, to: well.target)
    try await waitFor { stored[key] is String }
    #expect(stored[key] as? String == "#FF000080")
    pane.reload()
    #expect(reset.isEnabled)
    #expect(abs((well.color.usingColorSpace(.sRGB)?.alphaComponent ?? 0) - 0.5) < 0.01)
    click(reset)
    #expect(stored[key] is NSNull)
}

/// Waits for `condition`, such as a color well's color saved after its pause, for up to 30 s.
/// The suite's other tests share the main actor, so with all of them running the save can
/// wait behind several seconds of their work.
@MainActor
private func waitFor(_ condition: () -> Bool) async throws {
    let deadline = Date().addingTimeInterval(30)
    while !condition() {
        guard Date() < deadline else {
            Issue.record("timed out")
            return
        }
        try await Task.sleep(nanoseconds: 20_000_000)
    }
}

/// A color picked in the color panel reaches the setting, once the panel stops changing, and
/// Default then clears it.
@MainActor @Test func aColorPickedInThePanelIsSavedAndDefaultClearsIt() async throws {
    let schema = AppSettings()
    let key = schema.rowLineColor.key
    nonisolated(unsafe) var stored: [String: Any] = [key: NSNull()]
    nonisolated(unsafe) var saves = 0
    nonisolated(unsafe) var pane: GeneralPane?
    let model = GeneralModel(
        settings: schema.settings, searcherInstalled: true, value: { stored[$0] },
        set: { key, json in
            stored[key] = json
            saves += 1
            // The app reloads the pane on every change of the config file.
            pane?.reload()
        }, isBlocked: { false })
    pane = GeneralPane(
        model: model, configPath: nil, actions: actions(), sections: [.trackTable])
    let shown = try #require(pane)
    let window = NSWindow(contentViewController: shown)
    window.makeKeyAndOrderFront(nil)
    defer {
        NSColorPanel.shared.close()
        window.close()
    }
    let well = try #require(view(key, in: shown.view) as? NSColorWell)
    let reset = try #require(button("Default", in: shown.view))
    well.activate(true)
    NSColorPanel.shared.color = NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 0.75)
    NSColorPanel.shared.color = NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 0.5)
    try await waitFor { stored[key] is String }
    // Long enough for a second save, if the first step had one of its own.
    try await Task.sleep(nanoseconds: UInt64(GeneralPane.colorPauseSeconds * 1_000_000_000))
    #expect(stored[key] as? String == "#FF000080")
    #expect(saves == 1, "one save for the steps of one change")
    #expect(reset.isEnabled)
    click(reset)
    #expect(stored[key] is NSNull)
    #expect(well.color == .gridColor)
    #expect(!reset.isEnabled)
}

@MainActor @Test func aCheckboxCarriesItsTitleAndAFieldItsLabel() throws {
    let (model, _) = model()
    let pane = GeneralPane(
        model: model, configPath: nil, actions: actions())
    let flag = try #require(view("a.flag", in: pane.view) as? NSButton)
    #expect(flag.title == "Flag")
    #expect(labels(in: pane.view).contains("Count:"))
    #expect(!labels(in: pane.view).contains("Flag:"))
}

@MainActor @Test func everyLabelFitsItsColumn() {
    let model = GeneralModel(
        settings: AppSettings().settings, searcherInstalled: true, value: { _ in nil },
        set: { _, _ in }, isBlocked: { false })
    let pane = GeneralPane(
        model: model, configPath: "/tmp/config.json", actions: actions(),
        sections: GeneralModel.Section.allCases)
    let window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 700, height: 700), styleMask: [.titled],
        backing: .buffered, defer: false)
    window.contentView = pane.view
    pane.view.layoutSubtreeIfNeeded()
    func fields(_ view: NSView) -> [NSTextField] {
        (view as? NSTextField).map { [$0] } ?? view.subviews.flatMap(fields)
    }
    for field in fields(pane.view) where !field.isEditable && !field.stringValue.isEmpty {
        let needed =
            field.cell?.cellSize(
                forBounds: NSRect(
                    x: 0, y: 0, width: field.frame.width, height: .greatestFiniteMagnitude)
            ).height ?? 0
        #expect(field.frame.width > 0, "\(field.stringValue)")
        #expect(field.frame.height + 1 >= needed, "\(field.stringValue) is cut off")
        if field.stringValue.hasSuffix(":") {
            #expect(
                field.frame.width + 1 >= field.fittingSize.width,
                "\(field.stringValue) is cut off")
        }
    }
    func buttons(_ view: NSView) -> [NSButton] {
        (view as? NSButton).map { [$0] } ?? view.subviews.flatMap(buttons)
    }
    for button in buttons(pane.view) {
        #expect(
            button.frame.width + 1 >= button.fittingSize.width, "\(button.title) is cut off")
        #expect(
            pane.view.convert(button.bounds, from: button).maxX <= GeneralPane.width,
            "\(button.title) is past the pane's edge")
    }
}

@MainActor @Test func theSyncFolderRowNamesTheFolderWithChangeOpenAndClear() throws {
    let schema = AppSettings()
    var stored: Any? = ["path": "machines/sync", "share": "smb://nas._smb._tcp.local/music"]
    var chosen = 0
    var opened = 0
    let model = GeneralModel(
        settings: schema.settings, searcherInstalled: true,
        value: { $0 == schema.syncFolder.key ? stored : nil },
        set: { _, json in stored = json }, isBlocked: { false })
    #expect(model.syncFolderName(schema.syncFolder.key) == "sync")
    let pane = GeneralPane(
        model: model, configPath: nil,
        actions: actions(chooseSyncFolder: { chosen += 1 }, openSyncFolder: { opened += 1 }),
        sections: [.sync])
    _ = pane.view
    #expect(labels(in: pane.view).contains("sync"))
    try click(#require(button("Change…", in: pane.view)))
    try click(#require(button("Open", in: pane.view)))
    #expect((chosen, opened) == (1, 1))
    try click(#require(button("Clear", in: pane.view)))
    #expect(stored is NSNull)
    pane.reload()
    #expect(labels(in: pane.view).contains(noValueText))
    #expect(button("Choose…", in: pane.view) != nil)
    #expect(button("Open", in: pane.view)?.isEnabled == false)

    stored = ["path": "", "share": "smb://nas._smb._tcp.local/music"]
    #expect(model.syncFolderName(schema.syncFolder.key) == "music")
}

@MainActor @Test func thePlayedShareIsAPercentField() throws {
    let schema = AppSettings()
    var stored: [String: Any] = [schema.playedPercent.key: 75]
    let model = GeneralModel(
        settings: schema.settings, searcherInstalled: true, value: { stored[$0] },
        set: { key, json in stored[key] = json }, isBlocked: { false })
    #expect(model.rows.first { $0.key == schema.playedPercent.key }?.unit == "%")
    let pane = GeneralPane(
        model: model, configPath: nil, actions: actions(), sections: [.playCounts])
    let field = try #require(view(schema.playedPercent.key, in: pane.view) as? NSTextField)
    #expect(field.stringValue == "75")
    #expect(labels(in: pane.view).contains("%"))
    try model.setText(schema.playedPercent.key, "90")
    #expect(stored[schema.playedPercent.key] as? Int == 90)
}

@MainActor @Test func theSyncFolderShowsWhereItIsAndClears() throws {
    var stored: Any? = ["path": "sync", "share": "smb://nas/music"]
    let model = GeneralModel(
        settings: AppSettings().settings, searcherInstalled: true,
        value: { $0 == "sync.folder" ? stored : nil },
        set: { key, json in
            #expect(key == "sync.folder")
            stored = json
        }, isBlocked: { false })
    #expect(model.rows.first { $0.key == "sync.folder" }?.control == .syncFolder)
    #expect(model.syncFolder("sync.folder") == "sync on smb://nas/music")
    try model.clear("sync.folder")
    #expect(stored is NSNull)
    #expect(model.syncFolder("sync.folder") == nil)
}
@MainActor @Test func theLibraryFolderShowsItsPathAndWaitsForCopyAddedFiles() throws {
    let schema = AppSettings()
    var stored: [String: Any] = [:]
    let model = GeneralModel(
        settings: schema.settings, searcherInstalled: true, value: { stored[$0] },
        set: { key, json in stored[key] = json }, isBlocked: { false })
    let row = model.rows.first { $0.key == schema.libraryFolder.key }
    guard case .folder(noValueText, _) = row?.control else {
        Issue.record("\(String(describing: row))")
        return
    }
    let pane = GeneralPane(
        model: model, configPath: nil, actions: actions(), sections: [.libraryFolder])
    #expect(labels(in: pane.view).contains(noValueText))
    #expect(button("Choose…", in: pane.view)?.isEnabled == false)

    try model.setOn(schema.copyAddedFiles.key, true)
    try model.setText(schema.libraryFolder.key, "/Volumes/music/Library")
    pane.reload()
    #expect(labels(in: pane.view).contains("/Volumes/music/Library"))
    #expect(button("Change…", in: pane.view)?.isEnabled == true)
    #expect(button("Clear", in: pane.view)?.isEnabled == true)
    try model.clear(schema.libraryFolder.key)
    #expect(stored[schema.libraryFolder.key] is NSNull)
}

@MainActor @Test func keepFilesOrganizedAloneTurnsTheLibraryFolderOn() throws {
    let schema = AppSettings()
    var stored: [String: Any] = [:]
    let model = GeneralModel(
        settings: schema.settings, searcherInstalled: true, value: { stored[$0] },
        set: { key, json in stored[key] = json }, isBlocked: { false })
    #expect(!model.isEnabled(schema.libraryFolder.key))
    #expect(model.isEnabled(schema.keepFilesOrganized.key))
    try model.setOn(schema.keepFilesOrganized.key, true)
    #expect(model.isEnabled(schema.libraryFolder.key))
    #expect(model.isEnabled(schema.copyAddedFiles.key))
}

@Test func everySettingSaysWhatItDoesInOneShortSentence() {
    for setting in AppSettings().settings {
        let words = setting.summary.split(separator: " ")
        #expect(words.count <= 12, "\(setting.key): \(setting.summary)")
        #expect(setting.summary.hasSuffix("."), "\(setting.key)")
        #expect(!setting.summary.dropLast().contains(". "), "\(setting.key): one sentence")
    }
}

@MainActor @Test func theAppearanceSettingsHaveAPaneOfTheirOwn() throws {
    let schema = AppSettings()
    let model = GeneralModel(
        settings: schema.settings, searcherInstalled: true, value: { _ in nil }, set: { _, _ in },
        isBlocked: { false })
    let bindings = try KeyBindings(
        AppCommands.all(), overrides: [:], rules: AppMenus.rules(appName: "App"))
    let controller = SettingsWindowController(
        general: model, shortcuts: ShortcutsModel(bindings: bindings, appName: "App") { _ in },
        configPath: "/tmp/config.json", actions: actions(), remote: remoteControls(),
        value: { _ in nil },
        set: { _, _ in })
    func keys(_ view: NSView) -> Set<String> {
        view.subviews.reduce(into: Set(view.identifier.map { [$0.rawValue] } ?? [])) {
            $0.formUnion(keys($1))
        }
    }
    let appearanceKeys = Set(
        schema.settings.map(\.key).filter {
            SettingsWindowController.Pane.appearance.sections.contains(
                GeneralModel.Section(key: $0))
        })
    #expect(appearanceKeys.contains(schema.rowHeight.key))
    #expect(appearanceKeys.contains(schema.appearance.key))
    #expect(appearanceKeys.contains(schema.artSize.key))

    controller.show(setting: schema.rowHeight.key)
    #expect(controller.window.title == "Appearance")
    let appearance = try #require(controller.window.contentViewController?.view)
    #expect(keys(appearance).isSuperset(of: appearanceKeys))
    #expect(!keys(appearance).contains(schema.hogMode.key))
    #expect(!keys(appearance).contains(schema.windowTitle.key))

    // The toolbar's and the status bar's settings have a pane of their own after it.
    controller.show(setting: schema.customStatus2Layout.key)
    #expect(controller.window.title == "Toolbar")
    let toolbar = try #require(controller.window.contentViewController?.view)
    #expect(
        keys(toolbar).isSuperset(
            of: [
                schema.windowTitle.key, schema.headerTitleFormat.key, schema.headerStatusLayout.key,
                schema.statusBarStyle.key, schema.statusBarLayout.key,
            ] + schema.customStatusLayouts.map(\.key)))
    #expect(keys(toolbar).isDisjoint(with: appearanceKeys))

    controller.show(.general)
    let general = try #require(controller.window.contentViewController?.view)
    #expect(keys(general).contains(schema.receiverEnabled.key))
    #expect(keys(general).isDisjoint(with: appearanceKeys))
    #expect(!keys(general).contains(schema.pausePollingDuringPlayback.key))
    #expect(!keys(general).contains(schema.hogMode.key))

    controller.show(setting: schema.playedPercent.key)
    #expect(controller.window.title == "Playback")
    let playback = try #require(controller.window.contentViewController?.view)
    #expect(keys(playback).isSuperset(of: [schema.hogMode.key, schema.playedPercent.key]))
    controller.window.close()
}

/// A pane taller than its screen scrolls: the window is no taller than the screen's visible
/// height, and the pane's last rows are reached by scrolling.
@MainActor @Test func aPaneTallerThanTheScreenScrolls() throws {
    let model = GeneralModel(
        settings: AppSettings().settings, searcherInstalled: true, value: { _ in nil },
        set: { _, _ in }, isBlocked: { false })
    let bindings = try KeyBindings(
        AppCommands.all(), overrides: [:], rules: AppMenus.rules(appName: "App"))
    let controller = SettingsWindowController(
        general: model, shortcuts: ShortcutsModel(bindings: bindings, appName: "App") { _ in },
        configPath: "/tmp/config.json", actions: actions(), remote: remoteControls(),
        value: { _ in nil },
        set: { _, _ in })
    controller.show(.general)
    defer { controller.window.close() }
    // A short screen below where the window opened: it moves down onto it, top and bottom.
    let short = NSRect(x: 0, y: 0, width: 1280, height: 420)
    let general = try #require(controller.window.contentViewController as? PaneScroller)
    general.visibleFrame = { _ in short }
    general.fit()
    let scroll = try #require(general.view as? NSScrollView)
    let pane = try #require(scroll.documentView)
    #expect(controller.window.frame.height <= short.height)
    #expect(pane.fittingSize.height > scroll.frame.height)
    #expect(controller.window.frame.minY >= short.minY)
    #expect(controller.window.frame.maxY <= short.maxY)
    // A pane that fits shows whole, unscrolled.
    controller.show(.playback)
    let playback = try #require(controller.window.contentViewController as? PaneScroller)
    playback.visibleFrame = { _ in NSRect(x: 0, y: 0, width: 1280, height: 4000) }
    playback.fit()
    let rows = try #require((playback.view as? NSScrollView)?.documentView)
    #expect(abs(playback.view.frame.height - rows.fittingSize.height) <= 1)
}

/// Settings opens with its top left where it was left at the last launch, at the height of the
/// pane it shows (ADR 0158), and keeps the place it's moved to.
@MainActor @Test func theSettingsWindowOpensWhereItWasLeft() throws {
    let screen = try #require(NSScreen.main?.visibleFrame)
    let saved = CGRect(x: screen.minX + 40, y: screen.maxY - 540, width: 640, height: 500)
    PlacedWindows.shared.frames[SettingsWindowController.frameName] = saved
    let model = GeneralModel(
        settings: AppSettings().settings, searcherInstalled: true, value: { _ in nil },
        set: { _, _ in }, isBlocked: { false })
    let bindings = try KeyBindings(
        AppCommands.all(), overrides: [:], rules: AppMenus.rules(appName: "App"))
    let controller = SettingsWindowController(
        general: model, shortcuts: ShortcutsModel(bindings: bindings, appName: "App") { _ in },
        configPath: "/tmp/config.json", actions: actions(), remote: remoteControls(),
        value: { _ in nil },
        set: { _, _ in })
    controller.show(.shortcuts)
    defer { controller.window.close() }
    #expect(controller.window.frame.minX == saved.minX)
    #expect(controller.window.frame.maxY == saved.maxY)
    controller.window.setFrameTopLeftPoint(NSPoint(x: saved.minX + 30, y: saved.maxY - 20))
    let kept = try #require(PlacedWindows.shared.frames[SettingsWindowController.frameName])
    #expect(kept.minX == saved.minX + 30 && kept.maxY == saved.maxY - 20)
}

/// Closed, the window reads no setting on a change, as the resume state's on each track start,
/// and shows the change as it opens again; open, it shows a change at once.
@MainActor @Test func aClosedSettingsWindowReloadsAsItOpens() throws {
    let key = AppSettings().receiverEnabled.key
    nonisolated(unsafe) var stored: [String: Any] = [key: false]
    nonisolated(unsafe) var reads = 0
    let model = GeneralModel(
        settings: AppSettings().settings, searcherInstalled: true,
        value: {
            reads += 1
            return stored[$0]
        }, set: { _, _ in }, isBlocked: { false })
    let bindings = try KeyBindings(
        AppCommands.all(), overrides: [:], rules: AppMenus.rules(appName: "App"))
    let controller = SettingsWindowController(
        general: model, shortcuts: ShortcutsModel(bindings: bindings, appName: "App") { _ in },
        configPath: "/tmp/config.json", actions: actions(), remote: remoteControls(),
        value: { _ in nil },
        set: { _, _ in })
    controller.show(.general)
    defer { controller.window.close() }
    let pane = try #require(controller.window.contentViewController?.view)
    let box = try #require(view(key, in: pane) as? NSButton)
    #expect(box.state == .off)
    controller.window.close()
    stored[key] = true
    reads = 0
    for _ in 0..<3 { controller.reload(bindings: bindings) }
    #expect(reads == 0)
    #expect(box.state == .off)
    controller.show(.general)
    #expect(box.state == .on)
    stored[key] = false
    controller.reload(bindings: bindings)
    #expect(box.state == .off)
}

@MainActor @Test func thePaletteOpensTheFoldersOrLibraryPaneOrTheConfigFile() throws {
    let schema = AppSettings()
    var opened = 0
    let model = GeneralModel(
        settings: schema.settings, searcherInstalled: false, value: { _ in nil },
        set: { _, _ in }, isBlocked: { false })
    let bindings = try KeyBindings(
        AppCommands.all(), overrides: [:], rules: AppMenus.rules(appName: "App"))
    let controller = SettingsWindowController(
        general: model, shortcuts: ShortcutsModel(bindings: bindings, appName: "App") { _ in },
        configPath: "/tmp/config.json", actions: actions(openConfigFile: { opened += 1 }),
        remote: remoteControls(), value: { _ in nil }, set: { _, _ in })
    controller.show(setting: schema.rescanNetworkFoldersAtLaunch.key)
    #expect(controller.window.title == schema.watchedFolders.title)
    let folders = try #require(controller.window.contentViewController?.view)
    #expect(view(schema.rescanNetworkFoldersAtLaunch.key, in: folders) != nil)
    // Swinsian's two options for what changes in the folders do, as checkboxes.
    for key in [schema.removeMissingTracks.key, schema.rescanModifiedFiles.key] {
        #expect(view(key, in: folders) is NSButton, "\(key)")
    }
    for (key, title) in [
        (schema.watchedFolders.key, schema.watchedFolders.title),
        (schema.rescanModifiedFiles.key, schema.watchedFolders.title),
        (schema.libraryFolder.key, "Library"), (schema.groupByAlbumArtist.key, "Library"),
        (schema.snapshotFolder.key, "Library"),
    ] {
        controller.show(.general)
        controller.show(setting: key)
        #expect(controller.window.title == title, "\(key)")
    }
    controller.show(setting: schema.networkScanReaders.key)
    controller.show(setting: schema.fileViewer.key)
    #expect(opened == 2)
    controller.window.close()
}

/// Settings ▸ Watched Folders has the watched folders and their boxes; Library, beside it,
/// has Library Folder, Browsing with Show Library Health, and Database with its snapshots;
/// General has none of them (phase 70).
@MainActor @Test func theFoldersAndLibraryPanesHoldTheLibrarySettings() async throws {
    let schema = AppSettings()
    let model = GeneralModel(
        settings: schema.settings, searcherInstalled: true, value: { _ in nil },
        set: { _, _ in }, isBlocked: { false })
    let bindings = try KeyBindings(
        AppCommands.all(), overrides: [:], rules: AppMenus.rules(appName: "App"))
    let controller = SettingsWindowController(
        general: model, shortcuts: ShortcutsModel(bindings: bindings, appName: "App") { _ in },
        configPath: "/tmp/config.json", actions: actions(), remote: remoteControls(),
        value: { _ in nil },
        set: { _, _ in })
    defer { controller.window.close() }
    let folderKeys = [
        schema.removeMissingTracks.key, schema.rescanModifiedFiles.key,
        schema.pausePollingDuringPlayback.key, schema.rescanNetworkFoldersAtLaunch.key,
    ]
    let libraryKeys = [
        schema.copyAddedFiles.key, schema.keepFilesOrganized.key, schema.libraryFolder.key,
        schema.groupByAlbumArtist.key, schema.separateReleases.key, schema.fileViewer.key,
        schema.snapshotFolder.key,
    ]
    let extras = [AppCommands.title(of: .checkHealth), "Back Up Now", "Restore…"]
    func tables(_ view: NSView) -> [NSTableView] {
        ((view as? NSTableView).map { [$0] } ?? []) + view.subviews.flatMap(tables)
    }
    func titles(_ view: NSView) -> [String] {
        labels(in: view)
            + (((view as? NSButton)?.title).map { [$0] } ?? []) + view.subviews.flatMap(titles)
    }

    #expect(
        controller.window.toolbar?.items.map(\.label).drop { $0 != "Library" }.prefix(2)
            == ["Library", schema.watchedFolders.title])
    controller.show(.folders)
    #expect(controller.window.title == schema.watchedFolders.title)
    #expect(controller.window.toolbar?.selectedItemIdentifier?.rawValue == "folders")
    let folders = try #require(controller.window.contentViewController?.view)
    for key in folderKeys { #expect(view(key, in: folders) != nil, "\(key)") }
    for key in libraryKeys { #expect(view(key, in: folders) == nil, "\(key)") }
    #expect(
        tables(folders).contains { $0.accessibilityLabel() == schema.watchedFolders.title })
    for title in extras { #expect(!titles(folders).contains(title), "\(title)") }

    controller.show(.library)
    #expect(controller.window.title == "Library")
    #expect(controller.window.toolbar?.selectedItemIdentifier?.rawValue == "library")
    let library = try #require(controller.window.contentViewController?.view)
    for key in libraryKeys { #expect(view(key, in: library) != nil, "\(key)") }
    for key in folderKeys { #expect(view(key, in: library) == nil, "\(key)") }
    #expect(
        !tables(library).contains { $0.accessibilityLabel() == schema.watchedFolders.title })
    for title in extras { #expect(titles(library).contains(title), "\(title)") }
    for pane in [SettingsWindowController.Pane.library, .folders] {
        let boxes = GeneralModel.Section.allCases.filter(pane.sections.contains)
        let shown = pane == .library ? library : folders
        #expect(
            labels(in: shown).filter { label in boxes.contains { $0.title == label } }
                == boxes.map(\.title), "\(pane)")
    }
    // The database is read as the pane shows, though its rows are in a pane within it. The
    // other tests' windows can keep the main actor busy for seconds first.
    let deadline = Date().addingTimeInterval(30)
    while !labels(in: library).contains("None yet"), Date() < deadline {
        try await Task.sleep(nanoseconds: 20_000_000)
    }
    #expect(labels(in: library).contains("None yet"))

    controller.show(.general)
    let general = try #require(controller.window.contentViewController?.view)
    for key in folderKeys + libraryKeys { #expect(view(key, in: general) == nil, "\(key)") }
    #expect(tables(general).isEmpty)
    for title in extras { #expect(!titles(general).contains(title), "\(title)") }
}

/// The view with `key` as its identifier, under `view`.
@MainActor
private func view(_ key: String, in view: NSView) -> NSView? {
    if view.identifier?.rawValue == key { return view }
    return view.subviews.lazy.compactMap { SettingsWindowTests.view(key, in: $0) }.first
}

/// The text of every label under `view`.
@MainActor
private func labels(in view: NSView) -> [String] {
    ((view as? NSTextField).map { [$0.stringValue] } ?? []) + view.subviews.flatMap(labels)
}

@MainActor
private func button(_ title: String, in view: NSView) -> NSButton? {
    if let button = view as? NSButton, button.title == title { return button }
    return view.subviews.lazy.compactMap { button(title, in: $0) }.first
}

@MainActor
private func helpButton(in view: NSView) -> NSButton? {
    if let button = view as? NSButton, button.bezelStyle == .helpButton { return button }
    return view.subviews.lazy.compactMap { helpButton(in: $0) }.first
}

/// The window title's row is a text field with a help button, whose tooltip and popover list
/// every token with what it stands for; what's typed is saved as the template.
@MainActor @Test func theWindowTitleRowListsItsTokens() throws {
    let schema = AppSettings()
    let key = schema.windowTitle.key
    nonisolated(unsafe) var saved: [String: Any] = [:]
    let model = GeneralModel(
        settings: schema.settings, searcherInstalled: true, value: { saved[$0] },
        set: { saved[$0] = $1 }, isBlocked: { false })
    let row = try #require(model.rows.first { $0.key == key })
    guard case .template(let tokens) = row.control else {
        Issue.record("\(row.control)")
        return
    }
    let help = GeneralModel.help(tokens)
    for token in TitleToken.allCases {
        #expect(help.contains("\(token.placeholder)  \(token.help)"))
    }
    try model.setText(key, " {album} — {title} ")
    #expect(saved[key] as? String == "{album} — {title}")

    let pane = GeneralPane(
        model: model, configPath: nil, actions: actions(), sections: [.titles])
    let window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 700, height: 700), styleMask: [.titled],
        backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    defer { window.close() }
    window.contentView = pane.view
    window.orderFront(nil)
    pane.reload()
    let field = try #require(view(key, in: pane.view) as? NSTextField)
    #expect(field.stringValue == "{album} — {title}")
    let button = try #require(helpButton(in: pane.view))
    #expect(button.toolTip == help)
    click(button)
    let popover = try #require(pane.tokensPopover)
    #expect(popover.isShown)
    let content = try #require(popover.contentViewController?.view)
    #expect(labels(in: content) == [help])
    // As much space above and below the tokens as beside them.
    content.layoutSubtreeIfNeeded()
    let list = try #require(content.subviews.first).frame
    let margins = [
        list.minX, content.bounds.maxX - list.maxX, list.minY, content.bounds.maxY - list.maxY,
    ]
    #expect(margins.allSatisfy { abs($0 - margins[0]) <= 2 && $0 >= 8 }, "\(margins)")
    popover.close()
}

/// A template row saves as it's typed, while the field is still being edited, each time the
/// text parses and differs from what's saved. Text that doesn't parse saves nothing, and the
/// row says why.
@MainActor @Test(arguments: [AppSettings().windowTitle.key, AppSettings().headerTitleFormat.key])
func aTemplateRowSavesAsItsTyped(key: String) throws {
    let schema = AppSettings()
    nonisolated(unsafe) var saved: [String: Any] = [key: "{title}"]
    nonisolated(unsafe) var saves = 0
    let model = GeneralModel(
        settings: schema.settings, searcherInstalled: true, value: { saved[$0] },
        set: {
            // The config file refuses a template that doesn't parse.
            if let problem = ($1 as? String).flatMap({ TitleTemplate($0).problem() }) {
                throw ConfigProblem(line: nil, message: problem)
            }
            saved[$0] = $1
            saves += 1
        }, isBlocked: { false })
    let pane = GeneralPane(
        model: model, configPath: nil, actions: actions(), sections: [.titles])
    let window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 700, height: 700), styleMask: [.titled],
        backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    defer { window.close() }
    window.contentView = pane.view
    window.makeKeyAndOrderFront(nil)
    pane.reload()
    let field = try #require(view(key, in: pane.view) as? NSTextField)
    #expect(window.makeFirstResponder(field))
    let editor = try #require(field.currentEditor() as? NSTextView)
    editor.moveToEndOfDocument(nil)
    // The row's own line under the field, not the pane's error line at the bottom.
    let row = try #require(field.superview?.superview)
    let problem = "a { with no } after it"
    func problemShown() -> Bool {
        visibleLabels(in: row).contains { $0.contains(problem) }
    }

    editor.insertText(" ", replacementRange: editor.selectedRange())
    #expect(saves == 0, "the same template once trimmed")
    editor.insertText("— {", replacementRange: editor.selectedRange())
    #expect(saves == 0)
    #expect(problemShown())
    editor.insertText("artist}", replacementRange: editor.selectedRange())
    #expect(saved[key] as? String == "{title} — {artist}")
    #expect(saves == 1)
    #expect(!problemShown())
    #expect(field.currentEditor() != nil, "still being edited")
    // Leaving with text that doesn't parse puts back the saved template, and the pane's error
    // line says why instead of the row's.
    editor.insertText(" {", replacementRange: editor.selectedRange())
    #expect(problemShown())
    #expect(window.makeFirstResponder(nil))
    #expect(field.stringValue == "{title} — {artist}")
    #expect(!problemShown())
    #expect(saves == 1)
}

/// Each template row checks what's typed against its own setting's tokens: a total isn't a
/// title's token, nor a title's field a total.
@MainActor @Test func eachTemplateRowChecksItsOwnTokens() {
    let schema = AppSettings()
    let model = GeneralModel(
        settings: schema.settings, searcherInstalled: true, value: { _ in nil },
        set: { _, _ in }, isBlocked: { false })
    #expect(model.templateProblem(schema.totalsFormat.key, "{tracks} · {albums}") == nil)
    #expect(
        model.templateProblem(schema.totalsFormat.key, "{title}")?.hasPrefix("no token {title}")
            == true)
    #expect(model.templateProblem(schema.windowTitle.key, "{title}") == nil)
    #expect(
        model.templateProblem(schema.windowTitle.key, "{tracks}")?.hasPrefix(
            "no token {tracks}") == true)
}

/// Reset to Default puts back a template row's default, the bar's text as it was for the
/// totals, and is off while the template is the default.
@MainActor
@Test(arguments: [
    (
        AppSettings().totalsListAndSelectionFormat.key,
        AppSettings().totalsListAndSelectionFormat.defaultValue.template
    ),
    (AppSettings().windowTitle.key, AppSettings().windowTitle.defaultValue.template),
])
func aTemplateRowResetsToItsDefault(key: String, defaultText: String) throws {
    let schema = AppSettings()
    nonisolated(unsafe) var saved: [String: Any] = [key: "{tracks}"]
    let model = GeneralModel(
        settings: schema.settings, searcherInstalled: true, value: { saved[$0] },
        set: { saved[$0] = $1 }, isBlocked: { false })
    let pane = GeneralPane(
        model: model, configPath: nil, actions: actions(), sections: [.titles, .statusBar])
    _ = pane.view
    pane.reload()
    let reset = try #require(pane.templateResets[key])
    #expect(reset.isEnabled)
    click(reset)
    #expect(saved[key] as? String == defaultText)
    #expect((view(key, in: pane.view) as? NSTextField)?.stringValue == defaultText)
    #expect(!reset.isEnabled)
}

/// The text of every label under `view` that shows.
@MainActor
private func visibleLabels(in view: NSView) -> [String] {
    guard !view.isHidden else { return [] }
    return ((view as? NSTextField).map { [$0.stringValue] } ?? [])
        + view.subviews.flatMap(visibleLabels)
}

/// The three Custom Status layouts share one row: one label and summary, and a button each
/// that opens its own setting's builder.
@MainActor @Test func theCustomStatusLayoutsShareARow() throws {
    let schema = AppSettings()
    let layout = try JSONSerialization.jsonObject(
        with: JSONEncoder().encode(BarLayout.defaultCustomStatus))
    let model = GeneralModel(
        settings: schema.settings, searcherInstalled: true, value: { _ in layout },
        set: { _, _ in }, isBlocked: { false })
    let pane = GeneralPane(
        model: model, configPath: nil, actions: actions(), sections: [.toolbarStatus])
    _ = pane.view
    let shown = labels(in: pane.view)
    #expect(shown.contains("Custom Status Layouts:"))
    #expect(shown.contains("What each Custom Status item shows."))
    #expect(!shown.contains { $0.hasPrefix(ToolbarItem.customStatusTitle(1)) })
    defer { for builder in pane.barBuilders.values { builder.window.close() } }
    for (position, setting) in schema.customStatusLayouts.enumerated() {
        let edit = try #require(view(setting.key, in: pane.view) as? NSButton)
        #expect(edit.title == "Edit \(position + 1)…")
        #expect(edit.accessibilityLabel() == setting.title)
        click(edit)
        #expect(pane.barBuilders[setting.key]?.window.title.contains(setting.title) == true)
    }
    // All three on the line the first one starts.
    let buttons = schema.customStatusLayouts.compactMap { view($0.key, in: pane.view) }
    #expect(Set(buttons.map { $0.superview.map(ObjectIdentifier.init) }).count == 1)
}

@MainActor @Test func theBrowsingSectionHasShowLibraryHealth() throws {
    let schema = AppSettings()
    var stored: [String: Any] = [:]
    let model = GeneralModel(
        settings: schema.settings, searcherInstalled: true, value: { stored[$0] },
        set: { key, json in stored[key] = json }, isBlocked: { false })
    var shown = 0
    let pane = GeneralPane(
        model: model, configPath: "/tmp/config.json", actions: actions(showHealth: { shown += 1 }))
    _ = pane.view
    let button = try #require(pane.healthButton)
    #expect(button.title == AppCommands.title(of: .checkHealth))
    _ = button.target?.perform(button.action, with: button)
    #expect(shown == 1)
    // Only the pane with the Browsing section has it.
    let playback = GeneralPane(
        model: model, configPath: nil, actions: actions(),
        sections: SettingsWindowController.Pane.playback.sections)
    _ = playback.view
    #expect(playback.healthButton == nil)
}

@MainActor @Test func closingTheReceiverDisclosureReturnsTheWindowToItsHeight() throws {
    let schema = AppSettings()
    let key = schema.receiverAddress.key
    let stored: [String: Any] = [schema.receiverEnabled.key: true, key: NSNull()]
    let model = GeneralModel(
        settings: schema.settings, searcherInstalled: true, value: { stored[$0] },
        set: { _, _ in }, isBlocked: { false })
    let pane = GeneralPane(
        model: model, configPath: nil, actions: actions(), sections: [.receiver])
    let window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 600, height: 400), styleMask: [.titled],
        backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    defer { window.close() }
    let scroller = PaneScroller(pane)
    scroller.visibleFrame = { _ in nil }
    window.contentViewController = scroller
    window.layoutIfNeeded()
    let triangle = try #require(pane.disclosures[key])
    let closed = pane.view.frame.height
    let top = window.frame.maxY
    #expect(closed == pane.view.fittingSize.height)
    click(triangle)
    window.layoutIfNeeded()
    #expect(pane.view.frame.height > closed)
    click(triangle)
    window.layoutIfNeeded()
    #expect(pane.view.frame.height == closed)
    #expect(window.frame.maxY == top)
}

@MainActor @Test func theServiceSettingsSitInDownloadsWithoutTheToken() throws {
    let schema = AppSettings()
    nonisolated(unsafe) var values: [String: Any] = [:]
    let model = GeneralModel(
        settings: schema.settings, searcherInstalled: true, value: { values[$0] },
        set: { key, json in values[key] = json }, isBlocked: { false })
    #expect(
        model.sections.first { $0.section == .downloads }?.rows.map(\.key) == [
            schema.recommenderAddress.key, schema.recommenderPort.key, schema.stagingFolder.key,
            schema.autoApproveSafeMatches.key, schema.autoUpgrade.key,
            schema.autoUpgradesInFlight.key,
        ])
    #expect(!model.rows.contains { $0.key == schema.recommenderToken.key })
    #expect(model.rows.first { $0.key == schema.stagingFolder.key }?.control == .stagingFolder)

    var chosen = 0
    let pane = GeneralPane(
        model: model, configPath: "/tmp/config.json",
        actions: actions(chooseStagingFolder: { chosen += 1 }), sections: [.downloads])
    #expect(labels(in: pane.view).contains(noValueText))
    try click(#require(button("Choose…", in: pane.view)))
    #expect(chosen == 1)
    values[schema.stagingFolder.key] = ["share": "smb://nas/music", "path": "staging"]
    pane.reload()
    #expect(labels(in: pane.view).contains("staging"))
    #expect(button("Change…", in: pane.view) != nil)
    try click(#require(button("Clear", in: pane.view)))
    #expect(values[schema.stagingFolder.key] is NSNull)
}

/// The service address has a Save button and its form as a placeholder, and an address the
/// config refuses says why under the field, keeping what was typed to correct.
@MainActor @Test func theServiceAddressSavesFromAButtonAndSaysWhyItsRefused() throws {
    let schema = AppSettings()
    let key = schema.recommenderAddress.key
    nonisolated(unsafe) var values: [String: Any] = [:]
    let model = GeneralModel(
        settings: schema.settings, searcherInstalled: true, value: { values[$0] },
        set: { key, json in
            let text = json as? String ?? ""
            if let problem = IPAddressSetting(text).problem() {
                throw SettingsError.invalid(
                    path: "/tmp/config.json",
                    problems: [SettingProblem(key: key, reason: .invalid(problem))])
            }
            values[key] = json
        }, isBlocked: { false })
    let pane = GeneralPane(
        model: model, configPath: nil, actions: actions(), sections: [.downloads])
    let field = try #require(view(key, in: pane.view) as? NSTextField)
    #expect(field.placeholderString == "192.168.1.10")
    let save = try #require(pane.saveButtons[key])
    let problem = try #require(pane.addressProblems[key])
    #expect(problem.isHidden)

    field.stringValue = "http://192.168.1.156"
    click(save)
    #expect(values[key] == nil)
    #expect(!problem.isHidden)
    #expect(
        problem.stringValue
            == "\"http://192.168.1.156\" isn't an IPv4 or IPv6 address; host names aren't taken")
    #expect(field.stringValue == "http://192.168.1.156")

    // A reload, as after the config file changes, shows the saved value, and not the reason.
    pane.reload()
    #expect(field.stringValue.isEmpty && problem.isHidden)

    field.stringValue = "192.168.1.156"
    click(save)
    #expect(values[key] as? String == "192.168.1.156")
    #expect(problem.isHidden)
}

/// The particle count is the tuning panel's, so its row reads and writes it there and never in the
/// config file's settings.
@MainActor @Test func aChoiceKeptElsewhereIsReadAndSetThere() throws {
    let schema = AppSettings()
    var particles = "tier"
    let model = GeneralModel(
        settings: schema.settings, searcherInstalled: true, value: { _ in nil },
        set: { key, _ in Issue.record("set \(key)") }, isBlocked: { false },
        outside: [
            OutsideChoice(
                key: "visualizer.tuning.particles", title: "Particles", summary: "How many.",
                choices: ["tier", "2000000"].map { .init(rawValue: $0, title: $0) },
                value: { particles }, set: { particles = $0 })
        ])
    #expect(
        model.sections.first { $0.section == .visualizer }?.rows.map(\.key) == [
            schema.visualizerDisplays.key, schema.visualizerFrameRate.key,
            "visualizer.tuning.particles",
        ])
    let pane = GeneralPane(
        model: model, configPath: nil, actions: actions(), sections: [.visualizer])
    let popUp = try #require(
        view("visualizer.tuning.particles", in: pane.view) as? NSPopUpButton)
    #expect(popUp.titleOfSelectedItem == "tier")
    try model.setChoice("visualizer.tuning.particles", "2000000")
    #expect(particles == "2000000")
    pane.reload()
    #expect(popUp.titleOfSelectedItem == "2000000")
}

/// Settings ▸ Visualizer has the room's lights: the address can change only while they're on, and
/// one that doesn't pass says why under the field.
@MainActor @Test func theVisualizerPaneHasTheRoomsLights() throws {
    let schema = AppSettings()
    let (lights, key) = (schema.visualizerLights.key, schema.visualizerLightsAddress.key)
    nonisolated(unsafe) var values: [String: Any] = [lights: false]
    let model = GeneralModel(
        settings: schema.settings, searcherInstalled: true, value: { values[$0] },
        set: { key, json in
            if let text = json as? String, let problem = LightsAddress(text).problem() {
                throw SettingsError.invalid(
                    path: nil, problems: [SettingProblem(key: key, reason: .invalid(problem))])
            }
            values[key] = json
        }, isBlocked: { false })
    let bindings = try KeyBindings(
        AppCommands.all(), overrides: [:], rules: AppMenus.rules(appName: "App"))
    let controller = SettingsWindowController(
        general: model, shortcuts: ShortcutsModel(bindings: bindings, appName: "App") { _ in },
        configPath: "/tmp/config.json", actions: actions(), remote: remoteControls(),
        value: { _ in nil }, set: { _, _ in })
    defer { controller.window.close() }
    controller.show(setting: key)
    #expect(controller.window.title == "Visualizer")
    let scroller = try #require(controller.window.contentViewController as? PaneScroller)
    let pane = try #require(scroller.pane as? GeneralPane)
    let field = try #require(view(key, in: pane.view) as? NSTextField)
    #expect(field.placeholderString == LightsAddress.example && !field.isEnabled)
    try click(#require(view(lights, in: pane.view) as? NSButton))
    #expect(values[lights] as? Bool == true && field.isEnabled)

    field.stringValue = "http://nas.local:8123" + LightsAddress.path
    try click(#require(pane.saveButtons[key]))
    let problem = try #require(pane.addressProblems[key])
    #expect(values[key] == nil && !problem.isHidden)
    #expect(problem.stringValue.contains("host names aren't taken"))
    field.stringValue = LightsAddress.example
    try click(#require(pane.saveButtons[key]))
    #expect(values[key] as? String == LightsAddress.example && problem.isHidden)
}

/// The section under `view` whose heading is `title`: a stack of the heading and its box.
@MainActor
private func section(titled title: String, in view: NSView) -> NSStackView? {
    if let stack = view as? NSStackView, stack.arrangedSubviews.count == 2,
        (stack.arrangedSubviews.first as? NSTextField)?.stringValue == title
    {
        return stack
    }
    return view.subviews.lazy.compactMap { section(titled: title, in: $0) }.first
}

/// The config file's place and its three buttons sit in a box titled Config, as the sections'
/// rows do.
@MainActor @Test func theConfigFileRowsAreInAConfigBox() throws {
    let (model, _) = model()
    let pane = GeneralPane(model: model, configPath: "/tmp/config.json", actions: actions())
    let config = try #require(section(titled: GeneralPane.configTitle, in: pane.view))
    for title in [
        AppCommands.title(of: .openConfigFile), "Reveal in Finder",
        AppCommands.title(of: .copyDefaultConfig),
    ] {
        #expect(button(title, in: config) != nil, "\(title)")
    }
    #expect(labels(in: config).contains("/tmp/config.json"))
}
