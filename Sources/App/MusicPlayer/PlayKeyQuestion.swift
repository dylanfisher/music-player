import AppKit
import LaunchdService
import Log
import SettingsWindow

private let logger = moduleLogger()

extension AppDelegate {
    /// Asks once, over the main window, whether to turn off the macOS service that opens Apple
    /// Music from the Play key. Not asked while it's off already; either answer is final, and
    /// Settings changes it after (ADR 0229).
    func askAboutPlayKey(_ service: LaunchdService = .remoteControl) {
        guard let state, !state[\.askedAboutPlayKey], let window = window?.window else { return }
        do {
            guard try !service.isDisabled() else { return }
        } catch {
            logger.error("didn't ask about the Play key; its service couldn't be read: \(error)")
            return
        }
        let alert = NSAlert()
        alert.messageText = "Stop the Play key from opening Apple Music?"
        alert.informativeText =
            PlayKeySetting.summary
            + " You can change this later in Settings, under Playback."
        alert.addButton(withTitle: "Stop Opening Apple Music")
        alert.addButton(withTitle: "No Thanks")
        alert.beginSheetModal(for: window) { [weak self] response in
            do {
                try state.set(\.askedAboutPlayKey, to: true)
            } catch {
                logger.error("couldn't record the Play key question: \(error)")
            }
            guard response == .alertFirstButtonReturn else { return }
            do {
                try service.setDisabled(true)
            } catch {
                self?.fail("The Play key couldn't be stopped from opening Apple Music", error)
            }
        }
    }
}
