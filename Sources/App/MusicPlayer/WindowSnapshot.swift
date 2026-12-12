import AppKit
import Log
import Settings

private let logger = moduleLogger()

/// What `--snapshot-of` draws: the main window, the main window showing Library Health or
/// Listening Stats, Year in Review, its palette opened on ⌘K, the smart playlist editor opened
/// on a new playlist, the tag editor opened on every track, the Settings window's General,
/// Playback, Appearance, Toolbar, Library, Watched Folders, Tagging or Shortcuts pane, the
/// status bar's or the toolbar status's builder, the toolbar's customization sheet, the
/// visualizer with a still of its flock, or its tuning panel.
enum SnapshotTarget: String, CaseIterable {
    case main, health, stats, review, palette, playlist, tags, settings, playback, appearance,
        toolbar, library, folders, tagging, shortcuts
    case statusBar, headerStatus, toolbarSheet, downloads, visualizer, tuning
}

/// `--snapshot <file>`: draws the window, toolbar included, into a PNG, for checking the
/// layout on a Mac where screen recording isn't allowed. The app draws its own views, so it
/// needs no permission.
@MainActor
func writeSnapshot(of window: NSWindow, to url: URL) throws {
    guard let view = window.contentView?.superview ?? window.contentView,
        let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)
    else { throw SnapshotError(path: url.path) }
    view.cacheDisplay(in: view.bounds, to: bitmap)
    guard let png = bitmap.representation(using: .png, properties: [:]) else {
        throw SnapshotError(path: url.path)
    }
    try png.write(to: url)
}

extension AppDelegate {
    /// Draws `snapshotOf` into a PNG; the palette gets a second to list its items first.
    func snapshot(to url: URL) {
        let target: () async throws -> NSWindow? =
            switch snapshotOf {
            case .main, .health, .stats: { [weak self] in self?.window?.window }
            case .review: { [weak self] in self?.browser?.yearReviewWindow }
            case .palette: { [weak self] in self?.palette?.window }
            case .playlist: { [weak self] in self?.ruleEditor?.window }
            case .tags: { [weak self] in self?.tagEditing.editors.last?.window }
            case .settings, .playback, .appearance, .toolbar, .library, .folders, .tagging,
                .shortcuts:
                { [weak self] in self?.settingsWindow?.window }
            case .statusBar:
                { [weak self] in
                    self?.settingsWindow?.barBuilderWindow(AppSettings().statusBarLayout.key)
                }
            case .headerStatus:
                { [weak self] in
                    self?.settingsWindow?.barBuilderWindow(AppSettings().headerStatusLayout.key)
                }
            case .toolbarSheet: { [weak self] in self?.window?.window.attachedSheet }
            case .downloads: { [weak self] in self?.downloads.window }
            case .visualizer: { [weak self] in try await self?.visualizer.snapshotWindow() }
            case .tuning: { [weak self] in try await self?.visualizer.tuningSnapshotWindow() }
            }
        // The palette lists its items, and the tag editor reads its files, first.
        // The downloads wait for their first poll too.
        let wait =
            snapshotOf == .main ? 0 : snapshotOf == .tags || snapshotOf == .downloads ? 3.0 : 1.0
        switch snapshotOf {
        case .main: break
        case .health: dispatcher?.run(.checkHealth)
        case .stats: dispatcher?.run(.showStats)
        case .review: dispatcher?.run(.showYearInReview)
        case .palette: dispatcher?.run(.showPalette)
        case .playlist: dispatcher?.run(.newSmartPlaylist)
        case .tags:
            browser?.selectAllTracks()
            dispatcher?.run(.editTags)
        case .settings: settingsWindowController()?.show(.general)
        case .playback: settingsWindowController()?.show(.playback)
        case .appearance: settingsWindowController()?.show(.appearance)
        case .toolbar: settingsWindowController()?.show(.toolbar)
        case .library: settingsWindowController()?.show(.library)
        case .folders: settingsWindowController()?.show(.folders)
        case .tagging: settingsWindowController()?.show(.tagging)
        case .shortcuts: settingsWindowController()?.show(.shortcuts)
        case .statusBar:
            settingsWindowController()?.showBarBuilder(AppSettings().statusBarLayout.key)
        case .headerStatus:
            settingsWindowController()?.showBarBuilder(AppSettings().headerStatusLayout.key)
        case .toolbarSheet: toolbar?.toolbar.runCustomizationPalette(nil)
        case .downloads: dispatcher?.run(.showDownloads)
        case .visualizer: dispatcher?.run(.showVisualizer)
        case .tuning: dispatcher?.run(.visualizerTuning)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) {
            // The visualizer's targets wait for its flock to attach (ADR 0284).
            Task { @MainActor in
                do {
                    guard let window = try await target() else {
                        throw SnapshotError(path: url.path)
                    }
                    try writeSnapshot(of: window, to: url)
                } catch {
                    logger.error("\(error)")
                    printError(error)
                }
            }
        }
    }
}

struct SnapshotError: Error, CustomStringConvertible {
    var path: String
    var description: String { "couldn't draw the window into \(path)" }
}
