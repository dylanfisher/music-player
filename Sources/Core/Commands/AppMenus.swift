import KeyChord
import Receiver
import Settings

/// A standard AppKit item: its action goes up the responder chain by selector name, and its
/// chord can't be given to a command. An item that `runs` a command (Select All) has that
/// command's fixed primary as its chord.
public struct StandardItem: Sendable {
    public var title: String
    /// An Objective-C selector name, such as "terminate:".
    public var action: String
    public var chord: KeyChord?
    public var runs: CommandID?

    init(_ title: String, _ action: String, _ chord: KeyChord? = nil, runs: CommandID? = nil) {
        self.title = title
        self.action = action
        self.chord = chord
        self.runs = runs
    }
}

public indirect enum MenuEntry: Sendable {
    case command(CommandID)
    case standard(StandardItem)
    /// `showsChords` false keeps every item keyless, as the row movement keys are: text fields
    /// move by them too, and each repeat of a held key would otherwise search the menu bar.
    case submenu(String, [MenuEntry], showsChords: Bool)
    /// The commands made from the setting with this key: one item, or a submenu of choices.
    case setting(String)
    /// A submenu with this title that the app fills each time it opens, from what it found.
    case live(String)
    case separator
}

public struct MenuSection: Sendable {
    public enum Role: Sendable {
        case app, plain, window, help
    }

    public var title: String
    public var role: Role
    public var entries: [MenuEntry]
}

/// The main menu bar as data, so the App tier builds it, the Shortcuts pane lists commands in
/// its order, and the chord rules come from its standard items.
public enum AppMenus {
    /// The Controls menu's submenu of the outputs found.
    public static let outputMenuTitle = "Output"
    /// The track menu's submenus: every manual playlist, and those listing the first selected
    /// track.
    public static let addToPlaylistMenuTitle = "Add to Playlist"
    public static let showInPlaylistMenuTitle = "Show in Playlist"
    /// The track menu's item for the first selected track's Discogs artists: one opens its
    /// discography, several are a submenu (ADR 0217).
    public static let showDiscographyMenuTitle = "Show Discography"
    private static let ratingMenuTitle = "Rating"
    /// The Controls menu's submenu of repeat modes, and the toolbar's repeat button.
    public static let repeatMenuTitle = "Repeat"
    /// The repeat modes' commands, in the order the submenu lists them and the toolbar's repeat
    /// button steps through them.
    public static let repeatCommands: [CommandID] = [.repeatOff, .repeatAll, .repeatOne]
    /// Where the Shortcuts pane and the palette list the setting commands no menu has: those
    /// the Settings window or the tagger shows, which would make the File menu too long
    /// (ADR 0159).
    static let settingsSectionTitle = "Settings"

    /// The context menu of the track table and the timeline, grouped as Swinsian groups it.
    /// Its items act on the selection, which a right-click sets.
    public static let trackMenu: [MenuEntry] = [
        .command(.playNext), .command(.addToQueue), .command(.playSelection), .separator,
        .command(.showAlbum), .command(.showArtist), .command(.showInAllMusic),
        .command(.openDiscogsRelease), .command(.getDiscogsArtwork),
        .command(.combineForTagging), .command(.toggleNeverUpgrade), .separator,
        .command(.recommendationsForAlbum), .command(.recommendationsForArtist),
        .live(showDiscographyMenuTitle), .command(.showThreads), .command(.notNow), .separator,
        .command(.toggleLoved),
        .command(.toggleDisliked),
        .separator,
        .submenu(ratingMenuTitle, CommandID.rate.map(MenuEntry.command), showsChords: true),
        .separator, .command(.editTags), .command(.showSpectrum), .command(.revealInFinder),
        .command(.rescanSelected), .separator,
        .command(.removeTracks), .separator, .command(.newPlaylistFromSelection),
        .live(addToPlaylistMenuTitle),
        .live(showInPlaylistMenuTitle),
    ]

    public static func sections(appName: String) -> [MenuSection] {
        let cmd: KeyChord.Modifiers = .command
        let settings = AppSettings()
        return [
            MenuSection(
                title: appName, role: .app,
                entries: [
                    .standard(StandardItem("About \(appName)", "orderFrontStandardAboutPanel:")),
                    .separator,
                    .command(.showSettings), .command(.openConfigFile),
                    .command(.copyDefaultConfig), .separator,
                    .standard(StandardItem("Hide \(appName)", "hide:", KeyChord("h", cmd))),
                    .standard(
                        StandardItem(
                            "Hide Others", "hideOtherApplications:", KeyChord("h", [.option, cmd]))),
                    .standard(StandardItem("Show All", "unhideAllApplications:")), .separator,
                    .standard(StandardItem("Quit \(appName)", "terminate:", KeyChord("q", cmd))),
                ]),
            MenuSection(
                title: "File", role: .plain,
                entries: [
                    .command(.newPlaylist), .command(.newPlaylistFromSelection),
                    .command(.newSmartPlaylist), .command(.editSmartPlaylist),
                    .command(.renamePlaylist), .command(.duplicatePlaylist),
                    .command(.deletePlaylist), .separator,
                    .command(.importPlaylist), .command(.exportPlaylist),
                    .submenu(
                        "Import from Other Players",
                        [.command(.importSwinsian), .command(.importITunes)], showsChords: true),
                    .command(.exportLibraryProfile), .command(.sendLibraryProfile),
                    .separator,
                    .command(.addFolder), .command(.showWatchedFolders), .command(.checkHealth),
                    .command(.analyzeLibrary), .command(.pauseLibraryAnalysis),
                    .command(.pauseScan), .command(.resumeScan),
                    .command(.showStats), .command(.showYearInReview), .command(.showRediscover),
                    .command(.showThreads),
                    .command(.notNow),
                    .command(.showDiscogsTagger), .command(.showDownloads),
                    .command(.showRecommendations), .command(.recommendationsForAlbum),
                    .command(.recommendationsForArtist), .command(.showDiscography),
                    .command(.rescanNow), .command(.rescanSelected),
                    .submenu(
                        "Moved and Removed Files",
                        [
                            .command(.resolveLostStats), .command(.restoreRemoved),
                            .command(.importMoves), .command(.organizeFiles),
                        ], showsChords: true),
                    .separator, .command(.revealInFinder), .command(.copyPath),
                    .command(.addToPlaylist), .command(.removeTracks),
                    .command(.showInPlaylist), .command(.showAlbum), .command(.showArtist),
                    .separator, .command(.editTags), .command(.showSpectrum),
                    .command(.replaceArtwork), .command(.removeArtwork),
                    .command(.getDiscogsArtwork), .command(.combineForTagging),
                    .command(.toggleNeverUpgrade),
                    .submenu(
                        ratingMenuTitle, CommandID.rate.map(MenuEntry.command), showsChords: true),
                    .command(.toggleLoved), .command(.toggleDisliked), .separator,
                    .standard(StandardItem("Close Window", "performClose:", KeyChord("w", cmd))),
                ]),
            MenuSection(
                title: "Edit", role: .plain,
                entries: [
                    .standard(StandardItem("Undo", "undo:", KeyChord("z", cmd))),
                    .standard(StandardItem("Redo", "redo:", KeyChord("z", [cmd, .shift]))),
                    .command(.undoTagEdit), .separator,
                    .standard(StandardItem("Cut", "cut:", KeyChord("x", cmd))),
                    .standard(StandardItem("Copy", "copy:", KeyChord("c", cmd))),
                    .standard(StandardItem("Paste", "paste:", KeyChord("v", cmd))),
                    // No chord: ⌫ is Remove… in the lists, and a field deletes by it itself.
                    .standard(StandardItem("Delete", "delete:")),
                    .standard(
                        StandardItem(
                            AppCommands.title(of: .selectAll), "selectAll:", KeyChord("a", cmd),
                            runs: .selectAll)
                    ),
                    .submenu(
                        "Selection",
                        [
                            .command(.selectNext), .command(.selectPrevious),
                            .command(.extendDown), .command(.extendUp), .command(.tenRowsDown),
                            .command(.tenRowsUp), .command(.extendTenRowsDown),
                            .command(.extendTenRowsUp), .command(.nextAlbum),
                            .command(.previousAlbum), .command(.extendToNextAlbum),
                            .command(.extendToPreviousAlbum), .command(.selectFirst),
                            .command(.selectLast),
                            .command(.pageDown), .command(.pageUp),
                        ], showsChords: false),
                    .separator, .command(.find), .separator, .command(.removeFromQueue),
                ]),
            MenuSection(
                title: "View", role: .plain,
                entries: [
                    .command(.showPalette), .command(.goToItem), .separator,
                    .command(.toggleToolbar), .command(.toggleSidebar), .command(.toggleBrowser),
                    .command(.toggleStatusBar), .command(.toggleQueue), .command(.toggleSignalPath),
                    .command(.distractionFree), .command(.showVisualizer),
                    .command(.visualizerEveryDisplay), .command(.visualizerAcrossDisplays),
                    .command(.visualizerTuning),
                    .separator, .command(.focusSidebar), .command(.focusNextPane),
                    .command(.focusPreviousPane), .command(.focusNextArea),
                    .command(.focusPreviousArea), .separator,
                    .submenu(
                        "Sort By",
                        [
                            .command(.sortByTitle), .command(.sortByArtist),
                            .command(.sortByAlbum), .command(.sortByDateAdded), .separator,
                            .command(.reverseSort),
                        ], showsChords: true),
                    .separator, .command(.back), .command(.forward), .command(.undoSelection),
                    .command(.redoSelection), .command(.showCurrentTrack),
                    .command(.showSelectedTrack),
                    .command(.showAllTracks), .command(.showInAllMusic),
                    .command(.openDiscogsRelease),
                    .command(.scrollUp), .command(.scrollDown),
                    .separator, .setting(settings.appearance.key),
                    .submenu(
                        AppState().trackTable.title,
                        [
                            .setting(settings.columnLines.key), .setting(settings.rowLines.key),
                            .setting(settings.albumLines.key),
                            .setting(settings.alternatingRows.key),
                            .setting(settings.rowHeight.key), .setting(settings.artSize.key),
                        ], showsChords: true),
                    .setting(settings.statusBarStyle.key), .setting(settings.glass.key),

                    .standard(
                        StandardItem("Customize Toolbar…", "runToolbarCustomizationPalette:")),
                ]),
            MenuSection(
                title: "Controls", role: .plain,
                entries: [
                    .command(.playPause), .command(.play), .command(.pause),
                    .command(.playSelection), .command(.playNext), .command(.addToQueue),
                    .command(.stop), .separator, .command(.nextTrack), .command(.previousTrack),
                    .command(.seekForward), .command(.seekBack), .command(.seekForwardPercent),
                    .command(.seekBackPercent), .separator, .command(.shuffle),
                    .submenu(
                        repeatMenuTitle,
                        repeatCommands.map { .command($0) },
                        showsChords: true),
                    .separator, .command(.volumeUp), .command(.volumeDown), .separator,
                    .live(outputMenuTitle), .setting(settings.hogMode.key),
                    .setting(settings.digitalVolume.key), .separator,
                    .submenu(
                        "Receiver",
                        [
                            .setting(settings.receiverEnabled.key), .separator,
                            .command(.receiverVolumeUp), .command(.receiverVolumeDown),
                            .command(.receiverMute), .separator,
                        ] + ReceiverSoundMode.allCases.map { .command(.receiverSoundMode($0)) }
                            + [
                                .separator,
                                .submenu(
                                    "Input",
                                    ReceiverInput.allCases.map { .command(.receiverInput($0)) },
                                    showsChords: true),
                                .separator, .command(.receiverPowerOn), .command(.receiverStandby),
                            ], showsChords: true),
                ]),
            MenuSection(
                title: "Window", role: .window,
                entries: [
                    .standard(StandardItem("Minimize", "performMiniaturize:", KeyChord("m", cmd))),
                    .standard(StandardItem("Zoom", "performZoom:")), .separator,
                    .standard(StandardItem("Bring All to Front", "arrangeInFront:")),
                ]),
            // AppKit puts its menu search field in the help menu.
            MenuSection(title: "Help", role: .help, entries: []),
        ]
    }

    /// The reserved and fixed chords, from the standard items.
    public static func rules(appName: String) -> ChordRules {
        var rules = ChordRules()
        func visit(_ entries: [MenuEntry]) {
            for entry in entries {
                switch entry {
                case .standard(let item):
                    guard let chord = item.chord else { continue }
                    if let command = item.runs {
                        rules.fixed[command] = chord
                    } else {
                        rules.reserved[chord] = item.title
                    }
                case .submenu(_, let entries, _): visit(entries)
                case .command, .setting, .live, .separator: continue
                }
            }
        }
        for section in sections(appName: appName) { visit(section.entries) }
        return rules
    }

    /// Each menu's commands in menu order, submenus included, with the commands a standard item
    /// runs, then the setting commands no menu has, under `settingsSectionTitle`: the order the
    /// Shortcuts pane lists them in.
    public static func commandsByMenu(appName: String, settings: AppSettings = AppSettings())
        -> [(title: String, commands: [CommandID])]
    {
        let menus = menuCommands(appName: appName, settings: settings)
        let unlisted = settingCommandsOffMenus(menus, settings)
        return (menus + [(settingsSectionTitle, unlisted)]).filter { !$0.commands.isEmpty }
    }

    /// The setting commands no menu lists, in schema order (ADR 0159). The menu bar gives them
    /// hidden items, so their shortcuts still work.
    public static func settingCommandsOffMenus(
        appName: String, settings: AppSettings = AppSettings()
    ) -> [CommandID] {
        settingCommandsOffMenus(menuCommands(appName: appName, settings: settings), settings)
    }

    private static func settingCommandsOffMenus(
        _ menus: [(title: String, commands: [CommandID])], _ settings: AppSettings
    ) -> [CommandID] {
        let listed = Set(menus.flatMap(\.commands))
        return SettingCommand.all(settings).map(\.command.id).filter { !listed.contains($0) }
    }

    private static func menuCommands(appName: String, settings: AppSettings)
        -> [(title: String, commands: [CommandID])]
    {
        let generated = SettingCommand.all(settings)
        func ids(_ entries: [MenuEntry]) -> [CommandID] {
            entries.flatMap { entry -> [CommandID] in
                switch entry {
                case .command(let id): [id]
                case .standard(let item): item.runs.map { [$0] } ?? []
                case .submenu(_, let entries, _): ids(entries)
                case .setting(let key): generated.filter { $0.key == key }.map(\.command.id)
                case .live, .separator: []
                }
            }
        }
        return sections(appName: appName).map { ($0.title, ids($0.entries)) }
    }
}
