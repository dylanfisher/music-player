import AppKit

/// What `--snapshot-of` draws: the main window, the main window showing Library Health or
/// Listening Stats, Year in Review, its palette opened on ⌘K, the smart playlist editor opened
/// on a new playlist, the tag editor opened on every track, the Settings window's General,
/// Playback, Appearance, Toolbar, Library, Watched Folders, Tagging or Shortcuts pane, the
/// status bar's or the toolbar status's builder, the toolbar's customization sheet, or the
/// visualizer with a still of its flock.
enum SnapshotTarget: String, CaseIterable {
    case main, health, stats, review, palette, playlist, tags, settings, playback, appearance,
        toolbar, library, folders, tagging, shortcuts
    case statusBar, headerStatus, toolbarSheet, downloads, visualizer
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

struct SnapshotError: Error, CustomStringConvertible {
    var path: String
    var description: String { "couldn't draw the window into \(path)" }
}
