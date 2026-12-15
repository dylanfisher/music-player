import AppKit

/// The box a snapshot asks for its note in (ADR 0377), with the frame kept beside it, Save and
/// Cancel: a sheet on the visualizer's window, or a box of its own without one.
@MainActor
enum SnapshotNote {
    /// Asks for the note to save with the frame `png`, over `window`; `done` hears it, or nil
    /// for Cancel.
    static func ask(over window: NSWindow?, png: Data, then done: @escaping (String?) -> Void) {
        let alert = NSAlert()
        alert.messageText = "Snapshot"
        alert.informativeText =
            "The song is paused. Say what works or doesn't in this frame, for an agent to read."
        if let image = NSImage(data: png) { alert.icon = image }
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 380, height: 88))
        field.placeholderString = "Note"
        field.usesSingleLineMode = false
        field.cell?.wraps = true
        field.cell?.isScrollable = false
        alert.accessoryView = field
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = field
        let answer = { (response: NSApplication.ModalResponse) in
            done(response == .alertFirstButtonReturn ? field.stringValue : nil)
        }
        if let window {
            alert.beginSheetModal(for: window, completionHandler: answer)
        } else {
            answer(alert.runModal())
        }
    }

    /// Shows why a snapshot wasn't taken or saved.
    static func showProblem(over window: NSWindow?, _ text: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "The snapshot wasn't saved"
        alert.informativeText = text
        if let window {
            alert.beginSheetModal(for: window)
        } else {
            alert.runModal()
        }
    }
}
