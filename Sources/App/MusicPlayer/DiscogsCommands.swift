import AppKit
import Commands
import Discogs
import DiscogsTagger
import Library
import Log
import Metadata
import Settings
import TagEditor

private let logger = moduleLogger()

/// The Discogs tagger (phase 51): opened from the File menu, as Year in Review is. It writes
/// through the tag editor's queue, so its batches show their progress, rescan what changed and
/// undo with Undo Tag Edit (ADR 0133).
extension AppDelegate {
    func registerDiscogsCommands(_ dispatcher: CommandDispatcher) {
        dispatcher.handle(
            .showDiscogsTagger, enabled: { [weak self] in self?.window != nil },
            run: { [weak self] in self?.discogsTaggerController()?.show() })
        // The Recommendations window's selected album while that window is key, else the
        // selected track's master or release, as the Open on Discogs setting chooses.
        dispatcher.handle(
            .openDiscogsRelease,
            enabled: { [weak self] in
                guard let self else { return false }
                if recommendations.isOwnWindow(NSApp.keyWindow) {
                    return recommendations.hasSelection
                }
                return hasSelectedTracks()
            },
            run: { [weak self] in
                guard let self else { return }
                if recommendations.isOwnWindow(NSApp.keyWindow) {
                    return recommendations.openSelectedOnDiscogs()
                }
                let choice = discogsPageChoice
                browser?.openSelectedRelease {
                    NSWorkspace.shared.open(discogsPage(release: $0, master: $1, choosing: choice))
                }
            })
        dispatcher.handle(
            .getDiscogsArtwork, enabled: hasSelectedTracks,
            run: { [weak self] in
                guard let self, let window = self.window?.window, let browser = self.browser
                else { return }
                let ids: [Int64]
                do {
                    ids = try browser.selectedTrackIDs()
                } catch {
                    return browser.reportCommand("couldn't get the artwork", error)
                }
                // The fetch shows where the save does, which then counts the write.
                self.discogsTaggerController()?.getArtwork(forTracks: ids, over: window) {
                    [weak browser] in browser?.showSaving($0)
                }
            })
        dispatcher.handle(
            .combineForTagging, enabled: hasSelectedTracks,
            run: { [weak self] in self?.discogsTaggerController()?.combineSelection() })
    }

    /// The tagger's layouts as last chosen: those of a tagger made already, which hears every
    /// change, else the state file's (ADR 0176).
    func taggerLayouts() -> TaggerSheetLayouts {
        (discogsTagger ?? stagedTagger)?.sheetLayouts ?? state?[\.taggerSheets]
            ?? TaggerSheetLayouts()
    }

    /// Saves the layouts one tagger chose and gives them to the other, so neither saves over
    /// the other's with an older copy.
    func taggerLayoutsChosen(_ layouts: TaggerSheetLayouts) {
        discogsTagger?.sheetLayouts = layouts
        stagedTagger?.sheetLayouts = layouts
        saver?.set(\.taggerSheets, layouts)
    }

    /// The tagger, made on first use; nil, after saying why, when the library can't be read.
    func discogsTaggerController() -> DiscogsTagger? {
        if let discogsTagger { return discogsTagger }
        guard let settings, let browser else { return nil }
        let reader: LibraryReader
        do {
            reader = try LibraryReader(databaseURL: libraryFileURL(in: paths.dataDirectory))
        } catch {
            fail("The Discogs tagger couldn't read the library", error)
            return nil
        }
        let catalog = paths.discogsCatalogFile(settings[\.discogsCatalogPath])
        let apis = DiscogsAPIs(
            cache: .index(reader), covers: CoverStore(directory: paths.discogsCoverDirectory))
        let tagger = DiscogsTagger(
            reader: reader, catalog: catalog, mapping: settings[\.discogsMapping],
            savedMappings: settings[\.discogsSavedMappings], choices: taggerChoices(settings),
            source: state?[\.taggerSource],
            api: { apis.api(token: settings.fileValue(\.discogsToken) ?? nil) },
            importing: { [weak self] folder, startingOver, progress in
                let configured = await MainActor.run { self?.settings?[\.watchedFolders] ?? [] }
                return try await importCatalog(
                    from: folder, to: catalog, outsideOf: try locatedFolders(configured),
                    startingOver: startingOver, progress: progress)
            })
        tagger.selectedTracks = { [weak browser] in try browser?.selectedTrackIDs() ?? [] }
        tagger.sheetLayouts = taggerLayouts()
        tagger.sheetLayoutsChosen = { [weak self] in self?.taggerLayoutsChosen($0) }
        tagger.sourceChosen = { [weak self] in self?.saver?.set(\.taggerSource, $0) }
        tagger.write = { [weak self] files, window, progress, organizing, completion in
            self?.tagEditing.write(
                files, over: window, progress: progress, organizing: organizing,
                completion: completion)
        }
        tagger.mappingChosen = { [weak self] mapping, saved in
            do {
                try settings.set(\.discogsSavedMappings, to: saved)
                try settings.set(\.discogsMapping, to: mapping)
            } catch {
                self?.fail("Couldn't save the Discogs field mapping", error)
            }
        }
        tagger.choicesChosen = { [weak self] choices in
            do {
                try settings.set(\.discogsKeepExistingValues, to: choices.keepExistingValues)
                try settings.set(\.discogsSkipVideo, to: choices.skipVideo)
                try settings.set(\.discogsFillSortArtist, to: choices.fillSortArtist)
                try settings.set(\.discogsArtwork, to: choices.artwork)
            } catch {
                self?.fail("Couldn't save the Discogs tagger's choices", error)
            }
        }
        tagger.dumpsFolder = {
            guard let folder = settings[\.discogsDumpsFolder] else { return nil }
            do {
                let shares = folder.share == nil ? [] : try SystemShareMounts().mountedShares()
                return try locate(folder, among: shares)
            } catch {
                // Only where the folder panel starts: it opens where it last was instead.
                logger.notice("the Discogs dumps folder isn't where it was: \(error)")
                return nil
            }
        }
        tagger.dumpsFolderChosen = { [weak self] url in
            Task {
                let found = await blockingFileWork { Result { try folderToWatch(at: url) } }
                do {
                    let folder = try found.get()
                    try settings.set(
                        \.discogsDumpsFolder,
                        to: DumpsFolder(path: folder.path, share: folder.share))
                } catch {
                    self?.fail("Couldn't keep \(url.path) as the Discogs dumps folder", error)
                }
            }
        }
        discogsTagger = tagger
        return tagger
    }
}

/// The Discogs API for the token the config file has now (ADR 0137): made again only when the
/// token changes, so its pacing carries from one Analyze to the next. The one place the app
/// builds the internet transport.
@MainActor
private final class DiscogsAPIs {
    private let cache: DiscogsCache
    private let covers: CoverStore
    private let transport = DiscogsAPI.internet()
    private var made: (token: DiscogsToken?, api: DiscogsAPI)?

    init(cache: DiscogsCache, covers: CoverStore) {
        self.cache = cache
        self.covers = covers
    }

    func api(token: DiscogsToken?) -> DiscogsAPI {
        if let made, made.token == token { return made.api }
        // A build run outside its bundle, as `swift run` does, has no version to send.
        let version =
            Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
            ?? "dev"
        let api = DiscogsAPI(
            token: token, userAgent: DiscogsAPI.userAgent(version: version),
            transport: transport, cache: cache, covers: covers)
        made = (token, api)
        return api
    }
}

extension AppDelegate {
    /// The page Open on Discogs opens, as set now; the setting's default before the settings
    /// are read.
    var discogsPageChoice: DiscogsPage {
        settings?[\.discogsPage] ?? AppSettings().discogsPage.defaultValue
    }

    /// Gives Get Info's Discogs tab the catalog and the page Open on Discogs opens.
    func wireDiscogsTab(_ editing: TagEditing) {
        // The local catalog only: the tab is what an import of the dumps holds.
        editing.release = { [weak self] id in
            guard let self, let settings else { throw NoSettings() }
            return try await releaseDetail(
                id, catalogAt: paths.discogsCatalogFile(settings[\.discogsCatalogPath]))
        }
        editing.discogsPageChoice = { [weak self] in
            self?.discogsPageChoice ?? AppSettings().discogsPage.defaultValue
        }
    }
}

/// Get Info's Discogs tab asked for the catalog before the settings that name it were read,
/// or as the app quits.
private struct NoSettings: Error, CustomStringConvertible {
    var description: String { "the settings that name the catalog aren't read" }
}

/// The tagger window's choices as the settings hold them.
@MainActor func taggerChoices(_ settings: ConfigStore<AppSettings>) -> TaggerChoices {
    TaggerChoices(
        keepExistingValues: settings[\.discogsKeepExistingValues],
        skipVideo: settings[\.discogsSkipVideo], fillSortArtist: settings[\.discogsFillSortArtist],
        artwork: settings[\.discogsArtwork])
}

/// The watched folders' paths where they are now; one on a share that isn't mounted holds
/// nothing, so no catalog can be inside it.
private func locatedFolders(_ folders: [WatchedFolder]) throws -> [String] {
    let shares =
        folders.contains { $0.share != nil } ? try SystemShareMounts().mountedShares() : []
    return folders.compactMap { folder in
        guard folder.share != nil else { return folder.path }
        if case .found(let path) = Library.locate(
            SyncFolder(path: folder.path, share: folder.share), among: shares)
        {
            return path
        }
        return nil
    }
}
