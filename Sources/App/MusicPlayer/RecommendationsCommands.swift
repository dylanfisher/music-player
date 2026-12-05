import AppKit
import Commands
import Foundation
import Library
import LibraryBrowser
import LocalNetwork
import Recommendations
import Recommender
import Settings

/// music-recommender's lists (ADR 0205), and the profile, sent by Send Library Profile to
/// Service and unasked at launch and after a scan that changed the library (ADR 0206), while
/// the service's address and token are set.
extension AppDelegate {
    func registerRecommendationsCommands(_ dispatcher: CommandDispatcher) {
        let serviceIsSet = { [weak self] in
            guard let self, window != nil, let settings else { return false }
            return downloadsAreSet(settings)
        }
        dispatcher.handle(.showRecommendations, enabled: hasWindow) { [weak self] in
            self?.recommendations.show()
        }
        let canSeed = { [weak self] in self?.hasSelectedTracks() == true && serviceIsSet() }
        for (command, kind) in [
            (CommandID.recommendationsForAlbum, SeedKind.album),
            (.recommendationsForArtist, .artist),
        ] {
            dispatcher.handle(command, enabled: canSeed) { [weak self] in
                self?.showRecommendations(kind)
            }
        }
        dispatcher.handle(.showDiscography, enabled: hasWindow) { [weak self] in
            guard let self else { return }
            recommendations.showDiscographyOfSelection { try self.browser?.releaseOfSelection() }
        }
        dispatcher.handle(.sendLibraryProfile, enabled: serviceIsSet) { [weak self] in
            self?.recommendations.sendProfile()
        }
        dispatcher.handle(.showRediscover, enabled: hasWindow) { [weak self] in
            self?.browser?.showRediscover()
        }
        let canShowThreads = { [weak self] in self?.browser?.canShowThreads == true }
        dispatcher.handle(.showThreads, enabled: canShowThreads) { [weak self] in
            self?.browser?.showThreadsOfSelection()
        }
        let canNotNow = { [weak self] in self?.browser?.canNotNow == true }
        dispatcher.handle(.notNow, enabled: canNotNow) { [weak self] in
            self?.browser?.notNowSelection()
        }
    }

    /// Rediscover, Threads and the Community Rating column in `browser` (ADR 0206, 0208, 0227):
    /// the service's calls as set now, the profile sent through Recommendations' sender, and
    /// their rows in the sidebar and Threads' filters as the settings say.
    func wireRediscover(_ browser: LibraryBrowser, _ settings: ConfigStore<AppSettings>) {
        browser.rediscoverService = { [weak self] in self?.rediscoverService() }
        browser.threadsService = { [weak self] in
            guard let (address, port, token) = self?.serviceAddress() else { return nil }
            return ThreadsService { () throws(RecommenderError) in
                try RecommenderClient(address: address, port: port, token: token)
            }
        }
        browser.communityService = { [weak self] in
            guard let (address, port, token) = self?.serviceAddress() else { return nil }
            return CommunityService { () throws(RecommenderError) in
                try RecommenderClient(address: address, port: port, token: token)
            }
        }
        browser.sendProfile = { [weak self] force in
            guard let self else { return .notSet }
            return await recommendations.sendProfile(force: force)
        }
        browser.showsRediscoverInSidebar = settings[\.showRediscover]
        browser.showsThreadsInSidebar = settings[\.showThreads]
        browser.threadsFilter = ThreadsFilter(settings)
        browser.threadsFilterChosen = { [weak self] filter in
            do {
                try filter.save(to: settings)
            } catch {
                self?.fail("Couldn't save Threads' filters", error)
            }
        }
    }

    /// `events`, the Library Analysis standing shown again, the profile sent, if it changed,
    /// and the community ratings fetched again, after each scan that changed the library.
    func standingAndProfileFollowing(
        _ events: @escaping @Sendable (WatcherEvent) -> Void
    ) -> @Sendable (WatcherEvent) -> Void {
        profileSentFollowing(analysisStandingFollowing(events))
    }

    private func profileSentFollowing(
        _ events: @escaping @Sendable (WatcherEvent) -> Void
    ) -> @Sendable (WatcherEvent) -> Void {
        { [weak self] event in
            events(event)
            let changed: Bool =
                switch event {
                case .scanned(_, let summary): summary.read > 0 || summary.removed > 0
                case .removed: true
                default: false
                }
            guard changed else { return }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    _ = self?.recommendations.sendProfileIfChanged()
                    self?.browser?.refreshCommunityRatings()
                }
            }
        }
    }

    /// Show Discography for a track anywhere (ADR 0217): the track table's and timeline's
    /// first selected track, the queue's clicked row, and Now Playing's track, from its menu;
    /// and a Downloads job's release.
    func wireDiscographyItems(_ trackMenu: NSMenu) {
        recommendations.showDiscography(in: trackMenu) { [weak self] in
            try self?.browser?.firstSelectedRelease()
        }
        if let queue = window?.queue.listMenu {
            recommendations.showDiscography(in: queue) { [weak self] in
                try self?.release(ofTrackAt: self?.window?.queue.clickedURL?.path)
            }
        }
        if let status = nowPlaying?.status {
            let menu = NSMenu()
            status.menu = menu
            recommendations.showDiscography(in: menu) { [weak self] in
                try self?.release(ofTrackAt: self?.currentTrackPath)
            }
        }
        downloads.discographyItem = { [weak self] in
            self?.recommendations.discographyItem(release: $0)
        }
    }

    /// The Discogs release of the library's track at `path`; nil for none.
    private func release(ofTrackAt path: String?) throws -> Int? {
        guard let path, let row = try trackLookup?(path) else { return nil }
        return row.discogsReleaseID.flatMap { Int($0) }
    }

    private func showRecommendations(_ kind: SeedKind) {
        guard let browser else { return }
        do {
            recommendations.show(kind, forTracks: try browser.selectedTrackIDs())
        } catch {
            browser.reportCommand("couldn't read the selection for its recommendations", error)
        }
    }

    func makeRecommendations() -> Recommendations {
        let recommendations = Recommendations(
            databaseURL: libraryFileURL(in: paths.dataDirectory))
        recommendations.service = { [weak self] in self?.recommendationsService() }
        recommendations.statusPage = { [weak self] in
            guard let settings = self?.settings,
                let address = settings[\.recommenderAddress]?.address
            else { return nil }
            return serviceStatusPage(address: address, port: UInt16(settings[\.recommenderPort]))
        }
        recommendations.discogsPageChoice = { [weak self] in
            self?.discogsPageChoice ?? AppSettings().discogsPage.defaultValue
        }
        recommendations.say = { [weak self] in self?.browser?.show(failure: $0) }
        recommendations.report = { [weak self] in self?.browser?.report($0) }
        recommendations.download = { [weak self] in self?.downloads.queue(recommended: $0) }
        recommendations.showInAllMusic = { [weak self] in self?.showInAllMusic(album: $0) }
        recommendations.catalog = { [weak self] in
            guard let self, let settings else { return nil }
            return paths.discogsCatalogFile(settings[\.discogsCatalogPath])
        }
        if let state { recommendations.columnWidths = state[\.recommendationsColumns] }
        recommendations.columnWidthsChanged = { [weak self] in
            self?.saver?.set(\.recommendationsColumns, $0)
        }
        return recommendations
    }

    /// The calls to the service at its address, port and token as set now, or nil while the
    /// address or token isn't set.
    private func recommendationsService() -> RecommendationsService? {
        guard let (address, port, token) = serviceAddress() else { return nil }
        return RecommendationsService { () throws(RecommenderError) in
            try RecommenderClient(address: address, port: port, token: token)
        }
    }

    /// Rediscover's calls, as `recommendationsService` makes the window's.
    private func rediscoverService() -> RediscoverService? {
        guard let (address, port, token) = serviceAddress() else { return nil }
        return RediscoverService { () throws(RecommenderError) in
            try RecommenderClient(address: address, port: port, token: token)
        }
    }

    /// The service's address, port and token as set now, or nil while the address or token
    /// isn't set.
    private func serviceAddress() -> (IPAddress, UInt16, ServiceToken)? {
        guard let settings, let address = settings[\.recommenderAddress]?.address,
            let token = settings[\.recommenderToken]
        else { return nil }
        return (address, UInt16(settings[\.recommenderPort]), token)
    }
}
